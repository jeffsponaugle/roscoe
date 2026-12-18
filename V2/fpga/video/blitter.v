// blitter.v - fills and copies rectangles in the video card's graphics memory, without the 68030
//
// Revision 1, 18 Dec 2026. Checked in simulation by tb_blit.sv (with ddr3_standin.sv), tb_blit_ddr3.sv (with AMD's
// controller) and tb_slot.sv; not yet run on hardware. docs/VideoAccel.md has the design.
//
// It shares the DDR3 with the 68030 and the screen through gfxmem.v's third port: it reads and writes whole blocks
// of 16 bytes, and comes last of the three.
//
// Registers, 32 bits wide, at 0x50E5_0000 in the card's memory window. By offset:
//   00 SRC     23-0: the source's first byte. 26-24: for EXPAND, the first pixel's bit in that byte, 0 for bit 7.
//   04 SPITCH  23-0: bytes from one source row to the next, signed
//   08 DST     23-0: the destination's first byte
//   0C DPITCH  23-0: the same for the destination
//   10 SIZE    31-16: rows. 12-0: pixels across.
//   14 FG      15-0: FILL's colour, and EXPAND's for 1 bits. At 8 bits per pixel, bits 7-0.
//   18 BG      15-0: EXPAND's colour for 0 bits
//   1C KEY     15-0: the colour COPY leaves out, if GO's bit 9 says so
//   20 GO      Writing its last byte, at 0x23, queues a blit made of the registers as they are now. So a longword
//              write does it, and so does a word write at 0x22, or bytes written one at a time.
//                1-0   0 FILL, 1 COPY, 2 EXPAND (1 bit per pixel, to two colours); 3 is refused
//                7-4   the raster operation, in X11's codes: 3 puts the source down, 6 XORs it, 10 inverts
//                8     16 bits per pixel, not 8
//                9     COPY: leave out the source's pixels of colour KEY
//                10    EXPAND: leave the pixels of 0 bits as they are
//                11    interrupt when it's done
//              Reading it gives the last one written.
//   24 STATUS  4-0: places free in the queue, 0-16. 8: busy. 9: a GO found the queue full, and was lost.
//              10: a blit was refused. Writing 1 to bit 9 or 10 clears it.
//   28 DONE    blits finished or refused since the last reset
//   The rest, up to 0xFF, reads 0 and ignores writes.
//
// What it does with a blit:
//   * Rows go top to bottom, unless it's a COPY whose destination starts higher in memory than its source: then
//     bottom to top (the other way round when the pitch is negative). Each row is read whole before it's written.
//     So two areas with the same pitch can overlap in any way, and the result is as if the source had been copied
//     somewhere else first.
//   * It works in batches: as many whole rows as its two buffers hold (512 blocks of 16 bytes each, one for the
//     source and one for the destination), all read, then all written. The destination is read only when the
//     raster operation needs it.
//   * Before a blit starts, the 68030's earlier writes have all gone to the DDR3, and so have the blitter's own. So a
//     blit sees whatever was drawn before it.
//   * A row may be up to 4,096 bytes across: 4,096 pixels at 8 bits, 2,048 at 16. At 16 bits per pixel the
//     addresses and pitches have to be even (EXPAND's source excepted). A blit that breaks a rule is refused.
//
// rst, the controller's, stops everything at once. soft_rst, V4's reset, puts the registers back as after power-up,
// empties the queue, and stops a blit under way once what it has asked for has come.

`timescale 1ns / 1ps

module blitter (
    input  wire         clk,                    // 100 MHz, the DDR3 controller's
    input  wire         rst,
    input  wire         soft_rst,
    // the 68030's side
    input  wire         reg_we,                 // high for one clock
    input  wire [7:2]   reg_addr,
    input  wire [3:0]   reg_be,                 // [3] is bits 31-24, the lowest address
    input  wire [31:0]  reg_wdata,
    output reg  [31:0]  reg_rdata = 32'd0,      // a clock after reg_addr
    output reg          done_irq  = 1'b0,       // high for one clock when a blit that asked for it is over
    output wire         busy,
    input  wire         writes_done,            // gfxmem.v: no write waits to go to the controller
    // reads of the DDR3, through gfxmem.v. The answers come in the order they were asked for.
    output wire         rd_req,
    output wire [23:4]  rd_addr,
    output wire [9:0]   rd_tag,                 // {destination's buffer, place}
    input  wire         rd_take,
    input  wire         rd_valid,
    input  wire [9:0]   rd_vtag,
    input  wire [127:0] rd_data,                // the controller's order: the longword at the lowest address in 31-0
    // writes
    output wire         wr_req,
    output wire [23:4]  wr_addr,
    output wire [127:0] wr_data,
    output wire [15:0]  wr_mask,                // the controller's: a 1 leaves its byte as it was
    input  wire         wr_take
);

    localparam [1:0] FILL = 2'd0, COPY = 2'd1, EXPAND = 2'd2;

    // Inside, a block's 16 bytes are in address order, the lowest in bits 127-120. The controller has the longword at
    // the lowest address in bits 31-0, and big-endian bytes within it. So going between the two turns the longwords
    // round.
    function [127:0] turn(input [127:0] v);
        turn = {v[31:0], v[63:32], v[95:64], v[127:96]};
    endfunction
    function [15:0] mig_mask(input [15:0] keep);    // keep: 1 for each byte to write, the lowest address in bit 15
        integer m;
        begin
            for (m = 0; m < 16; m = m + 1) mig_mask[m] = !keep[12 - 4 * (m / 4) + (m % 4)];
        end
    endfunction
    function [31:0] merge(input [31:0] was, input [31:0] nv, input [3:0] be);
        merge = {be[3] ? nv[31:24] : was[31:24], be[2] ? nv[23:16] : was[23:16],
                 be[1] ? nv[15:8]  : was[15:8],  be[0] ? nv[7:0]   : was[7:0]};
    endfunction
    function [9:0] blocks(input [3:0] off, input [13:0] n);    // blocks that n bytes from off touch
        reg [13:0] t;
        begin
            t = {10'd0, off} + n + 14'd15;
            blocks = t[13:4];
        end
    endfunction

    // ---- The registers and the queue --------------------------------------------------------------------------
    reg  [31:0] r_src = 32'd0, r_spitch = 32'd0, r_dst = 32'd0, r_dpitch = 32'd0, r_size = 32'd0;
    reg  [31:0] r_fg  = 32'd0, r_bg     = 32'd0, r_key = 32'd0;
    reg  [11:0] r_go  = 12'd0;
    reg         lost  = 1'b0, refused = 1'b0;
    reg  [31:0] done_count = 32'd0;

    localparam integer QW = 186;                // GO without its bits 3-2, which mean nothing
    (* ram_style = "distributed" *) reg [QW-1:0] queue [0:15];
    reg  [4:0]  q_in = 5'd0, q_out = 5'd0;      // the top bit tells full from empty
    wire [4:0]  q_count = q_in - q_out;
    wire        q_empty = q_in == q_out;
    wire        q_full  = q_count[4];
    wire        go      = reg_we && reg_addr == 6'd8 && reg_be[0];
    wire [11:0] go_now  = {reg_be[1] ? reg_wdata[11:8] : r_go[11:8], reg_wdata[7:0]};
    always @(posedge clk)
        if (go && !q_full)
            queue[q_in[3:0]] <= {go_now[11:4], go_now[1:0], r_key[15:0], r_bg[15:0], r_fg[15:0], r_size[31:16],
                                 r_size[12:0], r_dpitch[23:0], r_dst[23:0], r_spitch[23:0], r_src[26:0]};

    localparam [3:0] IDLE = 4'd0, SET1 = 4'd1, SET2 = 4'd2, SET3 = 4'd3,
                     R_ROW = 4'd4, R_FIT = 4'd5, R_ASK = 4'd6, R_WAIT = 4'd7,
                     W_ROW = 4'd8, W_PRE = 4'd9, W_BLK = 4'd10, W_DRAIN = 4'd11,
                     FINISH = 4'd12, ABORT = 4'd13;
    reg  [3:0]  state = IDLE;
    reg         fin = 1'b0, bad = 1'b0;         // from the engine: a blit is over; it was refused
    reg  [9:0]  c_g  = 10'd0;                   // GO, as queued
    wire [11:0] c_go = {c_g[9:2], 2'b00, c_g[1:0]};
    assign busy = !q_empty || state != IDLE;

    always @(posedge clk) begin
        done_irq <= 1'b0;
        if (reg_we) case (reg_addr)
            6'd0: r_src    <= merge(r_src,    reg_wdata, reg_be);
            6'd1: r_spitch <= merge(r_spitch, reg_wdata, reg_be);
            6'd2: r_dst    <= merge(r_dst,    reg_wdata, reg_be);
            6'd3: r_dpitch <= merge(r_dpitch, reg_wdata, reg_be);
            6'd4: r_size   <= merge(r_size,   reg_wdata, reg_be);
            6'd5: r_fg     <= merge(r_fg,     reg_wdata, reg_be);
            6'd6: r_bg     <= merge(r_bg,     reg_wdata, reg_be);
            6'd7: r_key    <= merge(r_key,    reg_wdata, reg_be);
            6'd8: begin
                if (reg_be[1]) r_go[11:8] <= reg_wdata[11:8];
                if (reg_be[0]) r_go[7:0]  <= reg_wdata[7:0];
            end
            6'd9: begin
                if (reg_be[1] && reg_wdata[9])  lost    <= 1'b0;
                if (reg_be[1] && reg_wdata[10]) refused <= 1'b0;
            end
            default: ;
        endcase
        if (go) begin
            if (q_full) lost <= 1'b1;
            else        q_in <= q_in + 5'd1;
        end
        if (bad) refused <= 1'b1;
        if (fin) begin
            done_count <= done_count + 32'd1;
            done_irq   <= c_go[11];
        end

        case (reg_addr)
            6'd0:    reg_rdata <= {5'd0, r_src[26:0]};
            6'd1:    reg_rdata <= {8'd0, r_spitch[23:0]};
            6'd2:    reg_rdata <= {8'd0, r_dst[23:0]};
            6'd3:    reg_rdata <= {8'd0, r_dpitch[23:0]};
            6'd4:    reg_rdata <= {r_size[31:16], 3'd0, r_size[12:0]};
            6'd5:    reg_rdata <= {16'd0, r_fg[15:0]};
            6'd6:    reg_rdata <= {16'd0, r_bg[15:0]};
            6'd7:    reg_rdata <= {16'd0, r_key[15:0]};
            6'd8:    reg_rdata <= {20'd0, r_go};
            6'd9:    reg_rdata <= {21'd0, refused, lost, busy, 3'd0, 5'd16 - q_count};
            6'd10:   reg_rdata <= done_count;
            default: reg_rdata <= 32'd0;
        endcase

        if (soft_rst || rst) begin
            r_src <= 32'd0;  r_spitch <= 32'd0;  r_dst <= 32'd0;  r_dpitch <= 32'd0;  r_size <= 32'd0;
            r_fg  <= 32'd0;  r_bg     <= 32'd0;  r_key <= 32'd0;  r_go     <= 12'd0;
            lost  <= 1'b0;   refused  <= 1'b0;   done_irq <= 1'b0;  done_count <= 32'd0;
        end
        if (rst) q_in <= 5'd0;
    end

    // ---- The blit under way --------------------------------------------------------------------------------------
    wire [QW-1:0] head = queue[q_out[3:0]];
    reg  [26:0] c_src    = 27'd0;
    reg  [23:0] c_spitch = 24'd0, c_dst = 24'd0, c_dpitch = 24'd0;
    reg  [12:0] c_w      = 13'd0;
    reg  [15:0] c_h      = 16'd0, c_fg = 16'd0, c_bg = 16'd0, c_key = 16'd0;

    wire [1:0]  op     = c_go[1:0];
    wire [3:0]  rop    = c_go[7:4];
    wire        deep   = c_go[8];
    wire        keyed  = c_go[9]  && op == COPY;
    wire        clear0 = c_go[10] && op == EXPAND;
    wire        need_s = op == COPY || op == EXPAND;
    wire        need_d = rop[0] != rop[1] || rop[2] != rop[3];
    wire [13:0] wb     = deep ? {c_w, 1'b0} : {1'b0, c_w};      // bytes across
    wire [2:0]  fb     = c_src[26:24];

    reg         ok = 1'b0, back = 1'b0, abort = 1'b0;
    reg  [15:0] hm1 = 16'd0;
    reg  [23:0] ms = 24'd0, md = 24'd0;         // rows - 1 times each pitch, modulo 16 MB: where the last row is
    wire [40:0] ms_all = $signed({1'b0, hm1}) * $signed(c_spitch);
    wire [40:0] md_all = $signed({1'b0, hm1}) * $signed(c_dpitch);
    reg  [23:0] ps = 24'd0, pd = 24'd0;         // the pitches as walked: negated when it goes bottom to top
    reg  [23:0] w_s = 24'd0, w_d = 24'd0;       // the row being worked on
    reg  [23:0] b_s = 24'd0, b_d = 24'd0;       // the batch's first row
    reg  [15:0] rows_left = 16'd0;              // rows still to write
    reg  [15:0] w_n = 16'd0;                    // rows in this batch so far
    reg  [15:0] b_rows = 16'd0;                 // rows of this batch still to write
    reg  [9:0]  sp = 10'd0, dp = 10'd0;         // the next place in each buffer

    // how many blocks this row touches, in the source and in the destination
    wire [13:0] s_bits = {7'd0, w_s[3:0], 3'd0} + {11'd0, fb} + {1'b0, c_w} + 14'd127;
    wire [9:0]  row_ns = !need_s ? 10'd0 : (op == EXPAND) ? {3'd0, s_bits[13:7]} : blocks(w_s[3:0], wb);
    wire [9:0]  row_nd = blocks(w_d[3:0], wb);

    // ---- The read phase: the batch's rows go into the buffers -----------------------------------------------------
    reg  [9:0]  r_ns = 10'd0, r_nd = 10'd0;
    reg  [9:0]  rs_left = 10'd0, rd_left = 10'd0;
    reg  [19:0] rs_at = 20'd0, rd_at = 20'd0;
    reg  [8:0]  rs_slot = 9'd0, rd_slot = 9'd0;
    reg  [10:0] outstanding = 11'd0;
    assign rd_req  = state == R_ASK && (rs_left != 10'd0 || rd_left != 10'd0);
    assign rd_addr = rs_left != 10'd0 ? rs_at : rd_at;
    assign rd_tag  = rs_left != 10'd0 ? {1'b0, rs_slot} : {1'b1, rd_slot};

    (* ram_style = "block" *) reg [127:0] sbuf [0:511];
    (* ram_style = "block" *) reg [127:0] dbuf [0:511];
    integer k;
    initial for (k = 0; k < 512; k = k + 1) begin sbuf[k] = 128'd0; dbuf[k] = 128'd0; end
    reg  [8:0]   s_raddr = 9'd0, d_raddr = 9'd0;
    reg  [127:0] s_q = 128'd0, d_q = 128'd0;
    always @(posedge clk) begin
        if (rd_valid && !rd_vtag[9]) sbuf[rd_vtag[8:0]] <= rd_data;
        if (rd_valid &&  rd_vtag[9]) dbuf[rd_vtag[8:0]] <= rd_data;
        s_q <= sbuf[s_raddr];
        d_q <= dbuf[d_raddr];
    end

    // ---- The write phase: one destination block a clock --------------------------------------------------------
    // For each row, worked out at its start:
    reg  [9:0]  nd = 10'd0, ns = 10'd0;         // its blocks
    reg  [3:0]  first = 4'd0, last = 4'd0;      // its first byte in its first block, and its last in its last
    reg  [3:0]  o = 4'd0;                       // COPY: where in the window its bytes start
    reg  [1:0]  pre = 2'd0;                     // blocks to load into the window before the first
    // and for each block:
    reg  [9:0]  j = 10'd0;                      // which block of the row
    reg  [19:0] blk = 20'd0;                    // its address
    reg  [6:0]  tmod = 7'd0;                    // EXPAND: the first bit it takes from the window
    reg         cross = 1'b0;                   // EXPAND: it moves the window on by a block
    reg  [8:0]  s_next = 9'd0, d_next = 9'd0;   // the next block to read from each buffer

    wire [4:0]  sh     = {1'b0, w_s[3:0]} - {1'b0, w_d[3:0]};                       // COPY: -15 to 15
    wire [7:0]  e0     = {1'b0, w_s[3:0], 3'd0} + {5'd0, fb}
                       - (deep ? {5'd0, w_d[3:1]} : {4'd0, w_d[3:0]});              // EXPAND: -15 to 127
    wire [3:0]  w_last = w_d[3:0] + wb[3:0] - 4'd1;

    // the output queue, and what's on its way to it
    (* ram_style = "distributed" *) reg [163:0] oq [0:15];
    reg  [4:0]  oq_in = 5'd0, oq_out = 5'd0;
    wire [4:0]  oq_count = oq_in - oq_out;
    wire        oq_empty = oq_in == oq_out;
    reg  [3:0]  in_flight = 4'd0;
    assign wr_req = !oq_empty;
    assign {wr_addr, wr_data, wr_mask} = oq[oq_out[3:0]];

    wire        room      = {1'b0, oq_count} + {2'd0, in_flight} < 6'd15;
    wire        step_out  = state == W_BLK && !abort && room;
    wire        step_sld  = state == W_PRE || (step_out && (op == COPY || (op == EXPAND && cross)));
    wire        step_dld  = step_out && need_d;

    // The pipeline's control, a stage at a time: {out, load S, load D, block, first byte, last byte, o, tmod}
    localparam integer CW = 42;
    reg  [CW-1:0] c1 = {CW{1'b0}}, c2 = {CW{1'b0}}, c3 = {CW{1'b0}}, c4 = {CW{1'b0}}, c5 = {CW{1'b0}};
    wire        c2_sld  = c2[40];
    wire [3:0]  c3_o    = c3[10:7];
    wire [6:0]  c3_tmod = c3[6:0];
    wire [6:0]  c4_tmod = c4[6:0];
    wire        c5_out  = c5[41];
    wire [19:0] c5_blk  = c5[38:19];
    wire [3:0]  c5_lo   = c5[18:15];
    wire [3:0]  c5_hi   = c5[14:11];
    wire [15:0] keep5;                          // stage 5: which of the block's bytes are written

    // ---- The engine --------------------------------------------------------------------------------------------------
    always @(posedge clk) begin
        fin <= 1'b0;
        bad <= 1'b0;
        outstanding <= outstanding + (rd_take ? 11'd1 : 11'd0) - (rd_valid ? 11'd1 : 11'd0);
        in_flight   <= in_flight + (step_out ? 4'd1 : 4'd0) - (c5_out ? 4'd1 : 4'd0);
        if (wr_take) oq_out <= oq_out + 5'd1;

        c1 <= {step_out, step_sld, step_dld, blk, (j == 10'd0) ? first : 4'd0, (j == nd - 10'd1) ? last : 4'd15, o, tmod};
        s_raddr <= s_next;
        d_raddr <= d_next;

        case (state)
            IDLE: begin
                if (abort) abort <= 1'b0;
                else if (!q_empty && !soft_rst && oq_empty && in_flight == 4'd0 && writes_done) begin
                    {c_g, c_key, c_bg, c_fg, c_h, c_w, c_dpitch, c_dst, c_spitch, c_src} <= head;
                    q_out <= q_out + 5'd1;
                    state <= SET1;
                end
            end
            SET1: begin
                ok    <= c_w != 13'd0 && c_h != 16'd0 && wb <= 14'd4096 && op != 2'd3 &&
                         !(deep && (c_dst[0] || c_dpitch[0] || (op == COPY && (c_src[0] || c_spitch[0]))));
                // Rows go the way that writes each one over source rows already read: from the top of memory down
                // when it moves things up. With a negative pitch, the last row is the lowest in memory.
                back  <= op == COPY && ((c_dst > c_src[23:0]) ^ c_dpitch[23]);
                hm1   <= c_h - 16'd1;
                state <= SET2;
            end
            SET2: begin
                ms    <= ms_all[23:0];
                md    <= md_all[23:0];
                state <= SET3;
            end
            SET3: begin
                rows_left <= c_h;
                w_s <= c_src[23:0] + (back ? ms : 24'd0);
                w_d <= c_dst       + (back ? md : 24'd0);
                ps  <= back ? -c_spitch : c_spitch;
                pd  <= back ? -c_dpitch : c_dpitch;
                sp  <= 10'd0;
                dp  <= 10'd0;
                w_n <= 16'd0;
                if (!ok) begin
                    bad   <= 1'b1;
                    state <= FINISH;
                end else if (need_s || need_d) begin
                    state <= R_ROW;
                end else begin                  // a plain FILL: no batches
                    b_rows <= c_h;
                    state  <= W_ROW;
                end
            end

            // the read phase
            R_ROW: begin
                if (w_n == 16'd0) begin
                    b_s <= w_s;
                    b_d <= w_d;
                end
                r_ns  <= row_ns;
                r_nd  <= need_d ? row_nd : 10'd0;
                state <= abort ? ABORT : R_FIT;
            end
            R_FIT: begin
                if (w_n != 16'd0 && ({1'b0, sp} + {1'b0, r_ns} > 11'd512 || {1'b0, dp} + {1'b0, r_nd} > 11'd512)) begin
                    state <= R_WAIT;            // the batch is full
                end else begin
                    rs_left <= r_ns;  rs_at <= w_s[23:4];  rs_slot <= sp[8:0];
                    rd_left <= r_nd;  rd_at <= w_d[23:4];  rd_slot <= dp[8:0];
                    state   <= R_ASK;
                end
            end
            R_ASK: begin
                if (rd_take) begin
                    if (rs_left != 10'd0) begin
                        rs_left <= rs_left - 10'd1;  rs_at <= rs_at + 20'd1;  rs_slot <= rs_slot + 9'd1;
                    end else begin
                        rd_left <= rd_left - 10'd1;  rd_at <= rd_at + 20'd1;  rd_slot <= rd_slot + 9'd1;
                    end
                end
                if (rs_left == 10'd0 && rd_left == 10'd0) begin     // the row has been asked for
                    sp  <= sp + r_ns;
                    dp  <= dp + r_nd;
                    w_s <= w_s + ps;
                    w_d <= w_d + pd;
                    w_n <= w_n + 16'd1;
                    state <= abort ? ABORT : (w_n + 16'd1 == rows_left) ? R_WAIT : R_ROW;
                end
            end
            R_WAIT: begin
                if (outstanding == 11'd0) begin
                    if (abort) begin
                        state <= ABORT;
                    end else begin              // all in: now write the same rows
                        w_s    <= b_s;
                        w_d    <= b_d;
                        b_rows <= w_n;
                        sp     <= 10'd0;
                        dp     <= 10'd0;
                        state  <= W_ROW;
                    end
                end
            end

            // the write phase
            W_ROW: begin
                nd     <= row_nd;
                ns     <= row_ns;
                j      <= 10'd0;
                first  <= w_d[3:0];
                last   <= w_last;
                blk    <= w_d[23:4];
                d_next <= dp[8:0];
                cross  <= 1'b0;
                case (op)
                    COPY:    begin o    <= sh[3:0];  s_next <= sp[8:0] - {8'd0, sh[4]};  pre <= 2'd1; end
                    EXPAND:  begin tmod <= e0[6:0];  s_next <= sp[8:0] - {8'd0, e0[7]};  pre <= 2'd2; end
                    default: pre <= 2'd0;
                endcase
                state <= abort ? ABORT : (op == FILL) ? W_BLK : W_PRE;
            end
            W_PRE: begin                        // the window's first block or two
                s_next <= s_next + 9'd1;
                pre    <= pre - 2'd1;
                if (pre == 2'd1) state <= W_BLK;
            end
            W_BLK: begin
                if (abort) begin
                    state <= ABORT;
                end else if (room) begin
                    if (step_sld) s_next <= s_next + 9'd1;
                    if (need_d)   d_next <= d_next + 9'd1;
                    j   <= j + 10'd1;
                    blk <= blk + 20'd1;
                    {cross, tmod} <= {1'b0, tmod} + (deep ? 8'd8 : 8'd16);
                    if (j == nd - 10'd1) begin  // the row's last block
                        sp        <= sp + ns;
                        dp        <= dp + nd;
                        w_s       <= w_s + ps;
                        w_d       <= w_d + pd;
                        rows_left <= rows_left - 16'd1;
                        b_rows    <= b_rows - 16'd1;
                        state     <= (b_rows == 16'd1) ? W_DRAIN : W_ROW;
                    end
                end
            end
            W_DRAIN: begin                      // all of the batch's writes have gone to gfxmem.v
                if (abort) begin
                    state <= ABORT;
                end else if (in_flight == 4'd0 && oq_empty) begin
                    if (rows_left == 16'd0) begin
                        state <= FINISH;
                    end else begin
                        w_n   <= 16'd0;
                        sp    <= 10'd0;
                        dp    <= 10'd0;
                        state <= R_ROW;
                    end
                end
            end
            FINISH: begin
                fin   <= 1'b1;
                state <= IDLE;
            end
            default: begin                      // ABORT: let what's on its way arrive, then drop what's left
                if (outstanding == 11'd0 && in_flight == 4'd0) begin
                    oq_out <= oq_in;
                    state  <= IDLE;
                end
            end
        endcase

        if (soft_rst) begin
            q_out <= q_in;
            if (state != IDLE) abort <= 1'b1;
        end
        if (c5_out && keep5 != 16'd0) oq_in <= oq_in + 5'd1;

        if (rst) begin
            state <= IDLE;  abort <= 1'b0;  q_out <= 5'd0;
            oq_in <= 5'd0;  oq_out <= 5'd0;  in_flight <= 4'd0;  outstanding <= 11'd0;
            c1 <= {CW{1'b0}};
        end
    end

    // ---- The pipeline ------------------------------------------------------------------------------------------------
    // Stage 1: the buffers are read.  2: the window takes the source's block, and the destination's is turned round.
    // 3: the window is shifted.  4: pixels are expanded or compared with the key.  5: the raster operation, and the
    // block goes into the output queue.
    reg  [127:0] win_p = 128'd0, win_c = 128'd0;     // the window: two source blocks, in address order
    reg  [127:0] d3 = 128'd0, d4 = 128'd0, d5 = 128'd0;
    reg  [127:0] f4 = 128'd0, s5 = 128'd0;
    reg  [23:0]  e4 = 24'd0;
    reg  [15:0]  skip5 = 16'd0;
    wire [255:0] win   = {win_p, win_c};
    wire [255:0] win_o = win << {c3_o, 3'b000};              // COPY: the destination block's 16 bytes
    wire [255:0] win_b = win << {c3_tmod[6:3], 3'b000};      // EXPAND: the three bytes that hold its bits

    // stage 4: the 16 bits for EXPAND, its pixels, and COPY's key
    wire [23:0]  e_sh  = e4 << c4_tmod[2:0];
    wire [15:0]  ebits = e_sh[23:8];
    reg  [15:0]  xon, keyhit;
    reg  [127:0] xs;
    integer n;
    always @* begin
        for (n = 0; n < 16; n = n + 1) begin
            xon[15 - n]          = deep ? ebits[15 - n / 2] : ebits[15 - n];
            xs[127 - 8 * n -: 8] = xon[15 - n] ? ((deep && n % 2 == 0) ? c_fg[15:8] : c_fg[7:0])
                                               : ((deep && n % 2 == 0) ? c_bg[15:8] : c_bg[7:0]);
            keyhit[15 - n]       = deep ? f4[127 - 16 * (n / 2) -: 16] == c_key[15:0]
                                        : f4[127 - 8 * n -: 8] == c_key[7:0];
        end
    end
    wire [127:0] fillpat = deep ? {8{c_fg[15:0]}} : {16{c_fg[7:0]}};

    // stage 5: the raster operation (X11's: bit {!s, !d} of the code gives the result) and which bytes to write
    wire [127:0] res = ({128{rop[0]}} &  s5 &  d5) | ({128{rop[1]}} &  s5 & ~d5) |
                       ({128{rop[2]}} & ~s5 &  d5) | ({128{rop[3]}} & ~s5 & ~d5);
    reg  [15:0]  edge5;
    integer e;
    always @* for (e = 0; e < 16; e = e + 1) edge5[15 - e] = e >= c5_lo && e <= c5_hi;
    assign keep5 = edge5 & ~skip5;

    always @(posedge clk) begin
        c2 <= c1;
        c3 <= c2;
        c4 <= c3;
        c5 <= c4;
        if (c2_sld) begin
            win_p <= win_c;
            win_c <= turn(s_q);
        end
        d3 <= need_d ? turn(d_q) : 128'd0;
        f4 <= win_o[255:128];
        e4 <= win_b[255:232];
        d4 <= d3;
        s5    <= (op == FILL) ? fillpat : (op == EXPAND) ? xs : f4;
        skip5 <= keyed ? keyhit : clear0 ? ~xon : 16'd0;
        d5    <= d4;
        if (c5_out && keep5 != 16'd0) oq[oq_in[3:0]] <= {c5_blk, turn(res), mig_mask(keep5)};
        if (rst) begin
            c2 <= {CW{1'b0}};  c3 <= {CW{1'b0}};  c4 <= {CW{1'b0}};  c5 <= {CW{1'b0}};
        end
    end

endmodule
