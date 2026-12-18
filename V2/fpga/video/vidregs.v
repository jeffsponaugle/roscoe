// vidregs.v - the video card's registers for text, and their way to the screen
//
// Revision 1, 17 Dec 2026. Checked in simulation by tb_textmode.sv and tb_text_test.sv; not yet run on hardware.
//
// These are the ones that text needs (docs/VideoCard.md 11.2), by their offset from 0x3000_0500:
//   08  MODE       bit 7 blanks the screen, bits 5-4 are the resolution. Bits 1-0 will choose between text and
//                  graphics. They're kept, but do nothing until phase 3.
//   09  BORDER     the colour around the text, RRRGGGBB
//   18  T_COLS     19  T_ROWS     columns and rows of text
//   1A  T_LEFT     1B  T_TOP      margins: left in 8 pixels, top in 2 lines
//   1C  T_FIRST                   the row of text memory at the top of the screen
//   1D  CUR_SHAPE  1E  CUR_ROW    1F  CUR_COL     the cursor
//   20  T_HEIGHT                  screen lines in a row
//   21  SL_ROWS                   rows of status line under the text
// Each is 8 bits, and reads back what was written. The other offsets read 0 and ignore writes.
//
// The resolution goes straight to pixclk.v. All the rest act together, at the next vertical blank:
//   1. At the vertical blank, and after a reset of the pixel side, the screen's side asks for them.
//   2. The 68030's side waits until no register has been written for 1 us. Then it takes a copy of them all,
//      and says that it's ready. The 68030 makes four byte cycles out of a longword, about 0.4 us apart, so
//      the bytes of a longword are never split between two frames.
//   3. The screen's side takes the copy, which doesn't change again before the next request.
// If there's no such pause in 16,384 pixel clocks (0.25 ms or more), the next frame keeps the old values, and
// the one after it tries again. In every resolution that's long before the first visible line, so nothing
// changes in the middle of a picture.

`timescale 1ns / 1ps

module vidregs (
    // the 68030's side
    input  wire        clk,                     // 100 MHz
    input  wire        rst,                     // puts them all back as after power-up
    input  wire        we,                      // high for one clock to write
    input  wire [7:0]  addr,
    input  wire [7:0]  wdata,
    output reg  [7:0]  rdata     = 8'd0,        // a clock after addr
    output wire [1:0]  res,                     // the resolution, for pixclk.v
    // the screen's side
    input  wire        clk_pix,
    input  wire        rst_pix,
    input  wire        vblank,                  // from textmode.v: the last pixel of a frame is out
    output reg         blank     = 1'b0,        // all of these only change in the vertical blank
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
    reg [7:0] r_mode  = 8'h00, r_border = 8'h00;
    reg [7:0] r_cols  = 8'd80, r_rows = 8'd25, r_left = 8'd0, r_top = 8'd20;
    reg [7:0] r_first = 8'd0,  r_shape = 8'hCE, r_crow = 8'd0, r_ccol = 8'd0;
    reg [7:0] r_height = 8'd16, r_status = 8'd0;
    assign res = r_mode[5:4];

    always @(posedge clk) begin
        if (we) case (addr)
            8'h08: r_mode   <= wdata;
            8'h09: r_border <= wdata;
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
            default: ;
        endcase
        if (rst) begin
            r_mode  <= 8'h00;  r_border <= 8'h00;
            r_cols  <= 8'd80;  r_rows   <= 8'd25;  r_left <= 8'd0;  r_top  <= 8'd20;
            r_first <= 8'd0;   r_shape  <= 8'hCE;  r_crow <= 8'd0;  r_ccol <= 8'd0;
            r_height <= 8'd16; r_status <= 8'd0;
        end
        case (addr)
            8'h08:   rdata <= r_mode;
            8'h09:   rdata <= r_border;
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
            default: rdata <= 8'h00;
        endcase
    end

    // ---- The copy, on the 68030's side -------------------------------------------------------------------
    reg        ask = 1'b0;                      // on clk_pix: "I'd like the registers"
    (* ASYNC_REG = "TRUE" *) reg [1:0] ask_s = 2'b00;
    reg        ready = 1'b0;                    // "they're in copy"; it stays until ask has gone
    reg [88:0] copy  = 89'd0;
    reg [6:0]  quiet = 7'd0;                    // clocks to go until 1 us without a write
    always @(posedge clk) begin
        ask_s <= {ask_s[0], ask};
        if (we || rst)           quiet <= 7'd100;
        else if (quiet != 7'd0)  quiet <= quiet - 7'd1;
        if (!ask_s[1]) begin
            ready <= 1'b0;
        end else if (!ready && quiet == 7'd0 && !we && !rst) begin
            ready <= 1'b1;
            copy  <= {r_mode[7], r_border, r_cols, r_rows, r_left, r_top, r_first,
                      r_shape, r_crow, r_ccol, r_height, r_status};
        end
    end

    // ---- The request, on the screen's side ------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) reg [1:0] ready_s = 2'b00;
    reg         want = 1'b1;                    // this frame's copy is still to come
    reg  [13:0] late = 14'd0;
    always @(posedge clk_pix) begin
        ready_s <= {ready_s[0], ready};
        if (rst_pix) begin
            ask  <= 1'b0;
            want <= 1'b1;
            late <= 14'd0;
        end else if (vblank) begin
            want <= 1'b1;
            late <= 14'd0;
        end else if (want) begin
            late <= late + 14'd1;
            if (ask && ready_s[1]) begin
                {blank, border, t_cols, t_rows, t_left, t_top, t_first,
                 cur_shape, cur_row, cur_col, t_height, sl_rows} <= copy;
                ask  <= 1'b0;
                want <= 1'b0;
            end else if (&late) begin
                ask  <= 1'b0;
                want <= 1'b0;
            end else if (!ready_s[1]) begin
                ask  <= 1'b1;
            end
        end
    end

endmodule
