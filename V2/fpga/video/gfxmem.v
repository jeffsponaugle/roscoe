// gfxmem.v - graphics memory: shares the DDR3 between the 68030, the screen and the blitter
//
// Revision 2, 18 Dec 2026. Checked in simulation by tb_gfxmem.sv, tb_videocard.sv, tb_blit.sv, tb_ddr3.sv and
// tb_blit_ddr3.sv; not yet run on hardware.
//   Revision 2: a third user, blitter.v, and a new way to the controller for writes (docs/VideoAccel.md 2.5).
//   Revision 1, 17 Dec 2026: the 68030 and the screen.
//
// It stands between them and AMD's DDR3 controller, whose native port moves 16 bytes at a time. Those 16 bytes are
// called a block here: four longwords, with the one at the lowest address in bits 31-0. Graphics memory is the first
// 16 MB of the DDR3, of which the 68030 sees 14.
//
// A write's data go to the controller as soon as they can, and its command follows from a list of up to 8 that
// wait. The commands for writes go before any read, so writes can go at one a clock.
//
// What goes to the controller next:
//   commands: 1. a write's command, if one waits
//             2. a block of the screen's line, if the line was asked for more than URGENT clocks (10 us) ago
//             3. the 68030's read, once every write taken before it has had its command sent. So it always sees its
//                own earlier writes, and the blitter's.
//             4. a block of the screen's line, on the same terms
//             5. a block the blitter reads, on the same terms, and when the screen's line has been asked for in full
//   data:     1. the oldest of the 68030's writes, unless the screen's line is urgent
//             2. a block the blitter writes, if the 68030 has nothing queued or waiting and the screen's line has
//                been asked for in full
//
// The 68030's side:
//   Writes go into a queue of 16 longwords. While room is high, it takes one.
//   Reads fetch a block into the read buffer, and the next reads from the same block come from there. A write to
//   that block drops it, the 68030's or the blitter's.
//   Until the controller is ready, reads give 0 and writes are dropped.
//
// The blitter's side: reads and writes of whole blocks, each taken when its take is high. The answers to its reads
// come in order, with the tag each was asked with.
//
// The screen's side:
//   There are two line buffers of 2,048 bytes. gfxmode.v shows one line from the first while the next line goes
//   into the second. It asks for a line by turning line_req over. If the line before isn't complete by then, that
//   one has come late: the rest of it is dropped, so that the new one can be in time.

`timescale 1ns / 1ps

module gfxmem #(
    parameter integer URGENT = 1000             // in clocks of 10 ns
) (
    input  wire         clk,                    // the controller's clock, 100 MHz
    input  wire         rst,
    input  wire         ready,                  // the controller has finished starting up

    // the 68030's side
    input  wire         rd,                     // high for one clock to read. One at a time: nothing else before valid.
    input  wire         wr,                     // high for one clock to write, and only while room is high
    input  wire [23:2]  addr,
    input  wire [3:0]   be,                     // for a write, one per byte; 3 is bits 31-24, the lowest address
    input  wire [31:0]  wdata,
    output wire         room,
    output reg          valid      = 1'b0,      // high for one clock, when rdata has the answer
    output reg  [31:0]  rdata      = 32'd0,     // it stays until the next one
    output wire         writes_done,            // every write has gone to the controller, the blitter's too
    output reg  [15:0]  wait_time  = 16'd0,     // clocks since rd, until valid; 0 in between

    // the blitter's side (blitter.v)
    input  wire         b_rd_req,
    input  wire [23:4]  b_rd_addr,
    input  wire [9:0]   b_rd_tag,
    output wire         b_rd_take,
    output wire         b_rd_valid,             // app_rd_data has one of its blocks
    output wire [9:0]   b_rd_vtag,
    input  wire         b_wr_req,
    input  wire [23:4]  b_wr_addr,
    input  wire [127:0] b_wr_data,              // in the controller's order
    input  wire [15:0]  b_wr_mask,              // the controller's: a 1 keeps its byte as it was
    output wire         b_wr_take,

    // the screen's side. line_req and the three after it are on clk_pix, and stand still from one line to the next.
    input  wire         clk_pix,
    input  wire         line_req,
    input  wire [23:4]  line_addr,              // the line's first block
    input  wire [7:0]   line_len,               // how many blocks, up to 128
    input  wire         line_buf,               // which buffer it goes into
    input  wire [7:0]   buf_addr,               // on clk_pix: {buffer, block}
    output reg  [127:0] buf_data   = 128'd0,    // a clock after that
    output reg          line_late  = 1'b0,      // on clk, high for one clock
    output reg  [15:0]  fetch_time = 16'd0,     // clocks since a line was asked for, until it's complete; then 0

    // the controller's native port
    output reg          app_en       = 1'b0,
    output reg  [2:0]   app_cmd      = 3'd0,
    output reg  [27:0]  app_addr     = 28'd0,
    input  wire         app_rdy,
    output reg          app_wdf_wren = 1'b0,
    output reg  [127:0] app_wdf_data = 128'd0,
    output reg  [15:0]  app_wdf_mask = 16'd0,
    input  wire         app_wdf_rdy,
    input  wire         app_rd_data_valid,
    input  wire [127:0] app_rd_data
);

    localparam [2:0] WRITE = 3'b000, READ = 3'b001;
    localparam [1:0] FOR_LINE = 2'd0, FOR_68030 = 2'd1, FOR_BLIT = 2'd2;

    // Where a block is in the DDR3. One of its rows holds 2 KB, so a line of the picture stays in one row if it
    // starts on a multiple of 2,048. The next 2 KB are in the next bank. So moving on to them costs little.
    function [27:0] place(input [23:4] a);      // rank, bank, row, column
        place = {1'b0, a[13:11], 4'd0, a[23:14], a[10:4], 3'd0};
    endfunction

    // ---- The 68030's write queue ---------------------------------------------------------------------------------
    (* ram_style = "distributed" *) reg [57:0] queue [0:15];
    reg  [4:0]  q_in = 5'd0, q_out = 5'd0;      // the top bit tells full from empty
    wire        q_empty = q_in == q_out;
    wire        push    = wr && ready && room;
    wire [23:2] q_addr;
    wire [3:0]  q_be;
    wire [31:0] q_data;
    assign room = q_in != {~q_out[4], q_out[3:0]};
    assign {q_addr, q_be, q_data} = queue[q_out[3:0]];
    always @(posedge clk) if (push) queue[q_in[3:0]] <= {addr, be, wdata};

    // ---- Writes whose data the controller has taken, and whose commands are still to go ------------------------------
    // The controller wants a write's data no later than two clocks after its command, and takes them early.
    (* ram_style = "distributed" *) reg [23:4] pend [0:7];
    reg  [3:0]  p_in = 4'd0, p_out = 4'd0;
    wire [3:0]  p_count = p_in - p_out;
    wire        p_any   = p_in != p_out;
    wire        p_room  = p_count <= 4'd4;      // so that what's on its way fits as well
    reg  [23:4] wd_block = 20'd0;               // the block of the data that app_wdf_data has now
    wire        taken    = app_wdf_wren && app_wdf_rdy;
    always @(posedge clk) if (taken) pend[p_in[2:0]] <= wd_block;

    // ---- The reads that are on their way -------------------------------------------------------------------------
    // The controller answers them in order. Each has a tag here: what it's for, and 10 bits that go with it.
    (* ram_style = "distributed" *) reg [11:0] tags [0:63];
    reg  [6:0]  t_in = 7'd0, t_out = 7'd0;
    wire [6:0]  t_count  = t_in - t_out;
    wire        tag_room = !t_count[6];
    wire [11:0] tag      = tags[t_out[5:0]];    // of the next answer
    wire        got_line = app_rd_data_valid && tag[11:10] == FOR_LINE;
    wire        got_word = app_rd_data_valid && tag[11:10] == FOR_68030;
    assign b_rd_valid = app_rd_data_valid && tag[11:10] == FOR_BLIT;
    assign b_rd_vtag  = tag[9:0];

    // ---- What's next ------------------------------------------------------------------------------------------------
    reg         r_ask   = 1'b0;                 // the 68030 waits for a read that hasn't gone to the controller
    reg         r_out   = 1'b0;                 // it has gone
    reg  [23:4] b_block = 20'd0;                // the read buffer: which block,
    reg         b_full  = 1'b0;                 // whether it's there,
    reg         b_keep  = 1'b0;                 // whether the answer on its way may stay there,
    reg [127:0] b_data  = 128'd0;               // and what it holds
    reg  [3:2]  r_word  = 2'd0;

    reg  [23:4] f_block = 20'd0;                // the line fetch: the next block to ask for,
    reg  [6:0]  f_index = 7'd0;                 // its place in the buffer,
    (* extract_enable = "yes" *)                // (it comes from clk_pix: a clock enable, and no logic before it)
    reg         f_buf   = 1'b0;
    reg  [7:0]  f_left  = 8'd0;                 // how many are still to be asked for,
    reg  [6:0]  f_out   = 7'd0;                 // and how many are on their way
    wire        f_busy  = f_left != 8'd0 || f_out != 7'd0;
    reg         urgent  = 1'b0;

    wire cmd_free  = !app_en || app_rdy;
    wire data_free = !app_wdf_wren || app_wdf_rdy;
    wire screen    = urgent && f_left != 8'd0;  // the screen goes first
    wire settled   = !p_any && !app_wdf_wren;   // every write taken so far has had its command sent
    wire may_read  = cmd_free && !p_any && tag_room;

    wire send_w    = cmd_free && p_any;
    wire take_line = may_read && f_left != 8'd0 && (screen || (settled && q_empty && !r_ask));
    wire take_word = may_read && settled && !screen && q_empty && r_ask;
    wire take_blit = may_read && settled && !screen && q_empty && !r_ask && f_left == 8'd0 && b_rd_req;
    wire take_w    = data_free && p_room && !screen && !q_empty;
    wire take_b    = data_free && p_room && !screen && q_empty && !r_ask && f_left == 8'd0 && b_wr_req;
    assign b_rd_take = take_blit;
    assign b_wr_take = take_b;

    assign writes_done = q_empty && settled && !(app_en && app_cmd == WRITE);

    integer i;
    always @(posedge clk) begin
        if (app_rdy)     app_en       <= 1'b0;
        if (app_wdf_rdy) app_wdf_wren <= 1'b0;

        // the data
        if (take_w) begin
            app_wdf_wren <= 1'b1;
            app_wdf_data <= {4{q_data}};
            for (i = 0; i < 4; i = i + 1)       // a mask bit keeps its byte as it was
                app_wdf_mask[4*i +: 4] <= (q_addr[3:2] == i[1:0]) ? ~q_be : 4'b1111;
            wd_block     <= q_addr[23:4];
            q_out        <= q_out + 5'd1;
        end else if (take_b) begin
            app_wdf_wren <= 1'b1;
            app_wdf_data <= b_wr_data;
            app_wdf_mask <= b_wr_mask;
            wd_block     <= b_wr_addr;
        end
        if (taken) p_in <= p_in + 4'd1;

        // the commands
        if (send_w) begin
            app_en   <= 1'b1;
            app_cmd  <= WRITE;
            app_addr <= place(pend[p_out[2:0]]);
            p_out    <= p_out + 4'd1;
        end else if (take_line || take_word || take_blit) begin
            app_en   <= 1'b1;
            app_cmd  <= READ;
            app_addr <= place(take_line ? f_block : take_blit ? b_rd_addr : b_block);
            t_in     <= t_in + 7'd1;
        end
        if (app_rd_data_valid) t_out <= t_out + 7'd1;
        if (push)              q_in  <= q_in + 5'd1;

        if (rst) begin
            app_en <= 1'b0;  app_wdf_wren <= 1'b0;
            q_in   <= 5'd0;  q_out <= 5'd0;
            p_in   <= 4'd0;  p_out <= 4'd0;
            t_in   <= 7'd0;  t_out <= 7'd0;
        end
    end
    always @(posedge clk)
        if (take_line || take_word || take_blit)
            tags[t_in[5:0]] <= take_line ? {FOR_LINE, 2'b00, f_buf, f_index} :
                               take_word ? {FOR_68030, 10'd0} : {FOR_BLIT, b_rd_tag};

    // ---- The 68030's reads ----------------------------------------------------------------------------------------------
    wire hit = b_full && b_block == addr[23:4];
    always @(posedge clk) begin
        valid <= 1'b0;
        if (rd) begin
            if (!ready || hit) begin
                valid   <= 1'b1;
                rdata   <= ready ? b_data[{addr[3:2], 5'd0} +: 32] : 32'd0;
            end else begin
                r_ask   <= 1'b1;
                b_full  <= 1'b0;
                b_keep  <= 1'b1;
                b_block <= addr[23:4];
                r_word  <= addr[3:2];
            end
        end
        if (take_word) begin
            r_ask <= 1'b0;
            r_out <= 1'b1;
        end
        if (got_word) begin
            r_out  <= 1'b0;
            b_full <= b_keep;
            b_data <= app_rd_data;
            valid  <= 1'b1;
            rdata  <= app_rd_data[{r_word, 5'd0} +: 32];
        end
        if (push && addr[23:4] == b_block) b_full <= 1'b0;
        // The blitter writes the block: what the buffer has is old. So is an answer on its way, if the read went
        // before this write. (While the 68030's read waits, no write of the blitter's is taken.)
        if (take_b && b_wr_addr == b_block) begin
            b_full <= 1'b0;
            if (r_out) b_keep <= 1'b0;
        end

        if (rd)                    wait_time <= 16'd1;
        else if (!r_ask && !r_out) wait_time <= 16'd0;
        else if (!(&wait_time))    wait_time <= wait_time + 16'd1;

        if (rst) begin
            r_ask  <= 1'b0;
            r_out  <= 1'b0;
            b_full <= 1'b0;
            valid  <= 1'b0;
        end
    end

    // ---- The screen's lines ----------------------------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) reg [1:0] req_s = 2'b00;
    reg  req_was = 1'b0;
    wire asked   = req_s[1] != req_was && ready;
    always @(posedge clk) begin
        req_s     <= {req_s[0], line_req};
        req_was   <= req_s[1];
        line_late <= asked && f_busy;
        urgent    <= fetch_time >= URGENT;

        if (take_line) begin
            f_block <= f_block + 20'd1;
            f_index <= f_index + 7'd1;
            f_left  <= f_left - 8'd1;
        end
        if (take_line && !got_line) f_out <= f_out + 7'd1;
        if (!take_line && got_line) f_out <= f_out - 7'd1;

        if (asked) begin
            f_block <= line_addr;
            f_index <= 7'd0;
            f_buf   <= line_buf;
            f_left  <= line_len;
            fetch_time <= 16'd1;
        end else if (!f_busy) begin
            fetch_time <= 16'd0;
        end else if (!(&fetch_time)) begin
            fetch_time <= fetch_time + 16'd1;
        end

        if (rst) begin
            f_left <= 8'd0;
            f_out  <= 7'd0;
        end
    end

    // ---- The line buffers ---------------------------------------------------------------------------------------------
    (* ram_style = "block" *) reg [127:0] lines [0:255];
    reg         l_we   = 1'b0;
    reg [7:0]   l_addr = 8'd0;
    reg [127:0] l_data = 128'd0;
    integer k;
    initial for (k = 0; k < 256; k = k + 1) lines[k] = 128'd0;
    always @(posedge clk) begin
        l_we   <= got_line;
        l_addr <= tag[7:0];
        l_data <= app_rd_data;
        if (l_we) lines[l_addr] <= l_data;
    end
    always @(posedge clk_pix) buf_data <= lines[buf_addr];

endmodule
