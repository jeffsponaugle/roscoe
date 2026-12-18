// cardregs.v - the video card's registers for text and graphics, and their way to the screen
//
// Revision 1, 17 Dec 2026. Checked in simulation by tb_videocard.sv and tb_gfx_test.sv; not yet run on hardware.
//
// From phase 3 on it takes the place of vidregs.v, which only has what text needs. By their offset from
// 0x3000_0500 (docs/VideoCard.md 11.2):
//   05     STATUS     bit 0: DDR3 is ready. 1: the pixel clock is stable. 2: in vertical blank. 3: every write has
//                     gone to DDR3. 4: a display is plugged in. 7: a line came late; writing 1 clears it.
//   08     MODE       bits 1-0: 0 text, 1 graphics at 8 bits per pixel, 2 at 16 (3 is text as well). Bits 5-4:
//                     the resolution. Bit 7 blanks the screen.
//   09     BORDER     the colour around the text, RRRGGGBB
//   0C-0F  START      where the picture starts in graphics memory, highest byte first. It's a multiple of 16 below
//                     16 MB, so bits 31-24 and 3-0 are always 0. Writing 0F takes all four bytes.
//   10-11  PITCH      bytes from one line to the next, a multiple of 16, so bits 3-0 are always 0
//   18-21             the text and its cursor, as in vidregs.v
//   30-31  FETCH_MAX  the longest line fetch so far, and
//   32-33  WAIT_MAX   the longest read of DDR3 by the 68030, in 10 ns. Reading the high byte holds the low one.
//                     Writing to either byte clears both.
// The other offsets read 0 and ignore writes, for now.
//
// The resolution goes straight to pixclk.v. All the rest act together, at the next vertical blank, as in
// vidregs.v:
//   1. At the vertical blank, and after a reset of the pixel side, the screen's side asks for them.
//   2. The 68030's side waits until no register has been written for 1 us. Then it takes a copy of them all, and
//      says that it's ready. So the bytes of a longword are never split between two frames.
//   3. The screen's side takes the copy, which doesn't change again before the next request.
// If there's no such pause in 16,384 pixel clocks (0.25 ms or more), the next frame keeps the old values, and the
// one after it tries again. The first line is only fetched long after that.

`timescale 1ns / 1ps

module cardregs (
    // the 68030's side
    input  wire        clk,                     // 100 MHz
    input  wire        rst,                     // puts them all back as after power-up
    input  wire        we,                      // high for one clock to write
    input  wire        re,                      // high for one clock to read
    input  wire [7:0]  addr,
    input  wire [7:0]  wdata,
    output reg  [7:0]  rdata     = 8'd0,        // a clock after addr
    output wire [1:0]  res,                     // the resolution, for pixclk.v
    // what STATUS shows, all on clk
    input  wire        ddr_ready,
    input  wire        pix_stable,
    input  wire        in_vblank,
    input  wire        writes_done,
    input  wire        display,
    input  wire        line_late,               // high for one clock when it happens
    // from gfxmem.v: how long the line fetch and the read that are under way have taken so far
    input  wire [15:0] fetch_time,
    input  wire [15:0] wait_time,
    // the screen's side
    input  wire        clk_pix,
    input  wire        rst_pix,
    input  wire        vblank,                  // from textmode.v: the last pixel of a frame is out
    // All of these only change in the vertical blank. What crosses to them goes into a flip-flop with a clock enable
    // and no logic before it, for the single bits too.
    (* extract_enable = "yes" *)
    output reg         graphics  = 1'b0,
    (* extract_enable = "yes" *)
    output reg         deep      = 1'b0,        // 16 bits per pixel, not 8
    (* extract_enable = "yes" *)
    output reg         blank     = 1'b0,
    output reg  [23:4] start     = 20'd0,
    output reg  [15:4] pitch     = 12'h080,
    output reg  [7:0]  border    = 8'h00,
    output reg  [7:0]  t_cols    = 8'd80,
    output reg  [7:0]  t_rows    = 8'd25,
    output reg  [7:0]  t_left    = 8'd0,
    output reg  [7:0]  t_top     = 8'd20,
    output reg  [7:0]  t_first   = 8'd0,
    output reg  [7:0]  cur_shape = 8'hCE,
    output reg  [7:0]  cur_row   = 8'd0,
    output reg  [7:0]  cur_col   = 8'd0,
    output reg  [7:0]  t_height  = 8'd16,
    output reg  [7:0]  sl_rows   = 8'd0
);

    // ---- The registers ---------------------------------------------------------------------------------
    reg [7:0]  r_mode  = 8'h00, r_border = 8'h00;
    reg [23:8] start_b = 16'd0;                 // the bytes of START that wait for the last one
    reg [23:4] r_start = 20'd0;
    reg [15:4] r_pitch = 12'h080;
    reg [7:0]  r_cols  = 8'd80, r_rows = 8'd25, r_left = 8'd0, r_top = 8'd20;
    reg [7:0]  r_first = 8'd0,  r_shape = 8'hCE, r_crow = 8'd0, r_ccol = 8'd0;
    reg [7:0]  r_height = 8'd16, r_status = 8'd0;
    reg        late = 1'b0;
    reg [15:0] fetch_max = 16'd0, wait_max = 16'd0;
    reg [7:0]  fetch_lo  = 8'd0,  wait_lo  = 8'd0;      // the low bytes, held since the high one was read
    assign res = r_mode[5:4];

    always @(posedge clk) begin
        if (line_late)              late      <= 1'b1;
        if (fetch_time > fetch_max) fetch_max <= fetch_time;
        if (wait_time > wait_max)   wait_max  <= wait_time;
        if (we) case (addr)
            8'h05: if (wdata[7] && !line_late) late <= 1'b0;
            8'h08: r_mode   <= wdata;
            8'h09: r_border <= wdata;
            8'h0D: start_b[23:16] <= wdata;
            8'h0E: start_b[15:8]  <= wdata;
            8'h0F: r_start  <= {start_b, wdata[7:4]};
            8'h10: r_pitch[15:8]  <= wdata;
            8'h11: r_pitch[7:4]   <= wdata[7:4];
            8'h18: r_cols   <= wdata;
            8'h19: r_rows   <= wdata;
            8'h1A: r_left   <= wdata;
            8'h1B: r_top    <= wdata;
            8'h1C: r_first  <= wdata;
            8'h1D: r_shape  <= wdata;
            8'h1E: r_crow   <= wdata;
            8'h1F: r_ccol   <= wdata;
            8'h20: r_height <= wdata;
            8'h21: r_status <= wdata;
            8'h30, 8'h31: fetch_max <= 16'd0;
            8'h32, 8'h33: wait_max  <= 16'd0;
            default: ;
        endcase
        if (rst) begin
            r_mode  <= 8'h00;  r_border <= 8'h00;
            start_b <= 16'd0;  r_start  <= 20'd0;  r_pitch <= 12'h080;
            r_cols  <= 8'd80;  r_rows   <= 8'd25;  r_left <= 8'd0;  r_top  <= 8'd20;
            r_first <= 8'd0;   r_shape  <= 8'hCE;  r_crow <= 8'd0;  r_ccol <= 8'd0;
            r_height <= 8'd16; r_status <= 8'd0;
            late    <= 1'b0;   fetch_max <= 16'd0; wait_max <= 16'd0;
        end

        case (addr)
            8'h05:   rdata <= {late, 2'b00, display, writes_done, in_vblank, pix_stable, ddr_ready};
            8'h08:   rdata <= r_mode;
            8'h09:   rdata <= r_border;
            8'h0D:   rdata <= r_start[23:16];
            8'h0E:   rdata <= r_start[15:8];
            8'h0F:   rdata <= {r_start[7:4], 4'd0};
            8'h10:   rdata <= r_pitch[15:8];
            8'h11:   rdata <= {r_pitch[7:4], 4'd0};
            8'h18:   rdata <= r_cols;
            8'h19:   rdata <= r_rows;
            8'h1A:   rdata <= r_left;
            8'h1B:   rdata <= r_top;
            8'h1C:   rdata <= r_first;
            8'h1D:   rdata <= r_shape;
            8'h1E:   rdata <= r_crow;
            8'h1F:   rdata <= r_ccol;
            8'h20:   rdata <= r_height;
            8'h21:   rdata <= r_status;
            8'h30:   rdata <= fetch_max[15:8];
            8'h31:   rdata <= fetch_lo;
            8'h32:   rdata <= wait_max[15:8];
            8'h33:   rdata <= wait_lo;
            default: rdata <= 8'h00;
        endcase
        if (re && addr == 8'h30) fetch_lo <= fetch_max[7:0];
        if (re && addr == 8'h32) wait_lo  <= wait_max[7:0];
    end

    // ---- The copy, on the 68030's side -------------------------------------------------------------------
    reg         ask = 1'b0;                     // on clk_pix: "I'd like the registers"
    (* ASYNC_REG = "TRUE" *) reg [1:0] ask_s = 2'b00;
    reg         ready = 1'b0;                   // "they're in copy"; it stays until ask has gone
    reg [122:0] copy  = 123'd0;
    reg [6:0]   quiet = 7'd0;                   // clocks to go until 1 us without a write
    always @(posedge clk) begin
        ask_s <= {ask_s[0], ask};
        if (we || rst)           quiet <= 7'd100;
        else if (quiet != 7'd0)  quiet <= quiet - 7'd1;
        if (!ask_s[1]) begin
            ready <= 1'b0;
        end else if (!ready && quiet == 7'd0 && !we && !rst) begin
            ready <= 1'b1;
            copy  <= {r_mode[1:0] == 2'd1 || r_mode[1:0] == 2'd2, r_mode[1:0] == 2'd2, r_mode[7], r_start, r_pitch,
                      r_border, r_cols, r_rows, r_left, r_top, r_first, r_shape, r_crow, r_ccol, r_height, r_status};
        end
    end

    // ---- The request, on the screen's side ------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) reg [1:0] ready_s = 2'b00;
    reg         want = 1'b1;                    // this frame's copy is still to come
    reg  [13:0] wait_pix = 14'd0;
    always @(posedge clk_pix) begin
        ready_s <= {ready_s[0], ready};
        if (rst_pix) begin
            ask      <= 1'b0;
            want     <= 1'b1;
            wait_pix <= 14'd0;
        end else if (vblank) begin
            want     <= 1'b1;
            wait_pix <= 14'd0;
        end else if (want) begin
            wait_pix <= wait_pix + 14'd1;
            if (ask && ready_s[1]) begin
                {graphics, deep, blank, start, pitch,
                 border, t_cols, t_rows, t_left, t_top, t_first,
                 cur_shape, cur_row, cur_col, t_height, sl_rows} <= copy;
                ask  <= 1'b0;
                want <= 1'b0;
            end else if (&wait_pix) begin
                ask  <= 1'b0;
                want <= 1'b0;
            end else if (!ready_s[1]) begin
                ask  <= 1'b1;
            end
        end
    end

endmodule
