// textmode.v - the video card's text engine: the text, status line and font memories, and the drawing
//
// Revision 1, 17 Dec 2026. Checked in simulation by tb_textmode.sv and tb_text_test.sv; not yet run on hardware.
//
// The 68030's side is the part of the card's memory that starts at 0x50E0_0000 (docs/VideoCard.md 11.1):
//   0x00000-0x1FFFF   text: 256 rows of 128 cells, a longword each
//   0x20000-0x27FFF   fonts 0-7: 256 characters of 16 bytes each. Writes to font 0 are ignored.
//   0x40000-0x40FFF   the status line: 8 rows of 128 cells
//   the rest          reads 0 and ignores writes
//
// A cell (7.2):
//   7-0    character                    26-28  font
//   10-8   foreground red               29     blink: the character comes and goes, the background stays
//   13-11  foreground green             30     invert: foreground and background change places
//   16-14  foreground blue              31     a blinking block cursor on this cell
//   25-17  background, in the same order
//
// The screen's side draws T_ROWS rows of text from row T_FIRST on (after row 255 comes row 0), and under them
// SL_ROWS rows of the status line. Each row is T_HEIGHT lines high. A character has 16 lines, so from line 16
// on its cell is empty. Around it all is the border. The cursor turns over the colour bits of its cell, from
// the line in CUR_SHAPE down to the bottom.
//
// What blinks is there for 16 frames and gone for 16. The cells blink in step. The cursor has a count of its
// own, which starts again when it moves, so it shows at once.
//
// The picture comes out six pixel clocks after video_timing.v's outputs go in. The syncs and vblank come out
// with it. The registers get that vblank too, so they can't change before a frame's last pixel is out.

`timescale 1ns / 1ps

module textmode #(
    parameter TEXT_FILE   = "",                 // what the memories hold at power-up (vram32.v)
    parameter STATUS_FILE = "",
    parameter FONT_FILE   = ""
) (
    // the 68030's side
    input  wire        clk,
    input  wire [16:0] addr,                    // address bits 18-2
    input  wire [3:0]  we,                      // one per byte; 3 is bits 31-24, the lowest address
    input  wire [31:0] wdata,
    output reg  [31:0] rdata = 32'd0,           // two clocks after addr
    // the screen's side, from video_timing.v
    input  wire        clk_pix,
    input  wire        rst_pix,
    input  wire [10:0] x,
    input  wire        de,
    input  wire        hsync,
    input  wire        vsync,
    input  wire        vblank,
    // from vidregs.v. They only change in the vertical blank.
    input  wire        blank,
    input  wire [7:0]  border,
    input  wire [7:0]  t_cols,
    input  wire [7:0]  t_rows,
    input  wire [7:0]  t_left,
    input  wire [7:0]  t_top,
    input  wire [7:0]  t_first,
    input  wire [7:0]  t_height,                // 0 counts as 1
    input  wire [7:0]  sl_rows,                 // more than 8 shows them again
    input  wire [7:0]  cur_shape,
    input  wire [7:0]  cur_row,
    input  wire [7:0]  cur_col,
    // the picture
    output reg  [7:0]  red       = 8'd0,
    output reg  [7:0]  green     = 8'd0,
    output reg  [7:0]  blue      = 8'd0,
    output reg         de_out    = 1'b0,
    output reg         hsync_out = 1'b1,
    output reg         vsync_out = 1'b1,
    output reg         vblank_out = 1'b0        // for vidregs.v
);

    // ---- The memories -----------------------------------------------------------------------------------
    wire in_text   = addr[16:15] == 2'b00;
    wire in_font   = addr[16:13] == 4'b0100;
    wire in_status = addr[16:10] == 7'b1000000;
    wire font_0    = addr[12:10] == 3'd0;

    wire [31:0] text_q, font_q, status_q;
    wire [31:0] text_2, status_2, font_4;       // for the screen; the number is the stage it belongs to, below
    reg  [14:0] cell_1 = 15'd0;                 // row and column in text memory
    reg  [31:0] cell_3 = 32'd0;
    reg  [7:0]  line_3 = 8'd0;

    vram32 #(.ADDR_BITS(15), .INIT_FILE(TEXT_FILE)) u_ram_text (
        .clk(clk), .addr(addr[14:0]), .we(in_text ? we : 4'd0), .wdata(wdata), .rdata(text_q),
        .clk_pix(clk_pix), .addr_pix(cell_1), .rdata_pix(text_2)
    );
    vram32 #(.ADDR_BITS(10), .INIT_FILE(STATUS_FILE)) u_ram_status (
        .clk(clk), .addr(addr[9:0]), .we(in_status ? we : 4'd0), .wdata(wdata), .rdata(status_q),
        .clk_pix(clk_pix), .addr_pix(cell_1[9:0]), .rdata_pix(status_2)
    );
    vram32 #(.ADDR_BITS(13), .INIT_FILE(FONT_FILE)) u_ram_font (
        .clk(clk), .addr(addr[12:0]), .we(in_font && !font_0 ? we : 4'd0), .wdata(wdata), .rdata(font_q),
        .clk_pix(clk_pix), .addr_pix({cell_3[28:26], cell_3[7:0], line_3[3:2]}), .rdata_pix(font_4)
    );

    reg [2:0] from = 3'd0;
    always @(posedge clk) begin
        from  <= {in_text, in_font, in_status};
        rdata <= (from[2] ? text_q : 32'd0) | (from[1] ? font_q : 32'd0) | (from[0] ? status_q : 32'd0);
    end

    // ---- Down the screen: what this line is part of --------------------------------------------------------
    // These stand still along a line, and go on when it has ended. Through the vertical blank they wait at
    // their values for the top line, so new registers are already in them when the picture starts.
    localparam [1:0] ABOVE = 2'd0, TEXT = 2'd1, STATUS = 2'd2, BELOW = 2'd3;
    reg  [1:0] zone    = BELOW;
    reg  [8:0] margin  = 9'd0;                  // ABOVE: lines of it still to come, with this one
    reg  [7:0] nth     = 8'd0;                  // TEXT, STATUS: which of its rows
    reg  [7:0] line    = 8'd0;                  //               which line of the row
    reg        waiting = 1'b1;
    reg        de_1    = 1'b0;
    wire [1:0] after_text = (sl_rows != 8'd0) ? STATUS : BELOW;
    wire [1:0] after_top  = (t_rows  != 8'd0) ? TEXT   : after_text;
    wire       row_ends   = {1'b0, line} + 9'd1 >= {1'b0, t_height};
    wire       zone_ends  = nth + 8'd1 == ((zone == TEXT) ? t_rows : sl_rows);
    always @(posedge clk_pix) begin
        if (rst_pix || vblank) waiting <= 1'b1;
        else if (de)           waiting <= 1'b0;

        if (waiting) begin
            zone   <= (t_top != 8'd0) ? ABOVE : after_top;
            margin <= {t_top, 1'b0};
            nth    <= 8'd0;
            line   <= 8'd0;
        end else if (de_1 && !de) begin         // a visible line has ended
            case (zone)
                ABOVE: begin
                    margin <= margin - 9'd1;
                    if (margin == 9'd1) zone <= after_top;
                end
                TEXT, STATUS: begin
                    if (!row_ends) begin
                        line <= line + 8'd1;
                    end else begin
                        line <= 8'd0;
                        nth  <= zone_ends ? 8'd0 : nth + 8'd1;
                        if (zone_ends) zone <= (zone == TEXT) ? after_text : BELOW;
                    end
                end
                default: ;
            endcase
        end
    end

    // ---- Blinking ----------------------------------------------------------------------------------------------
    reg  [4:0]  frames     = 5'd0;              // bit 4 is high while what blinks is gone
    reg  [4:0]  cur_frames = 5'd0;
    wire [16:0] cur_place  = {cur_shape[5], cur_row, cur_col};
    reg  [16:0] cur_was    = 17'd0;             // a clock ago
    always @(posedge clk_pix) begin
        cur_was <= cur_place;
        if (rst_pix)                              frames <= 5'd0;
        else if (vblank_out)                      frames <= frames + 5'd1;
        if (rst_pix || cur_place != cur_was)      cur_frames <= 5'd0;
        else if (vblank_out)                      cur_frames <= cur_frames + 5'd1;
    end
    wire cur_on = cur_shape[7] && !(cur_shape[6] && cur_frames[4]);

    // ---- Along the line, in six stages. Each signal ends in its stage's number. ----------------------------------
    // 1: which cell, and whether the cursor is there
    wire [7:0] row = (zone == STATUS) ? nth : t_first + nth;
    wire [7:0] col = x[10:3] - t_left;
    reg        in_1 = 1'b0, status_1 = 1'b0, cursor_1 = 1'b0;
    reg  [2:0] dot_1  = 3'd0;
    reg  [7:0] line_1 = 8'd0;
    always @(posedge clk_pix) begin
        de_1     <= de;
        in_1     <= (zone == TEXT || zone == STATUS) && x[10:3] >= t_left && col < t_cols;
        status_1 <= zone == STATUS;
        cell_1   <= {row, col[6:0]};
        dot_1    <= x[2:0];
        line_1   <= line;
        cursor_1 <= cur_on && zone == (cur_shape[5] ? STATUS : TEXT) && row == cur_row && col == cur_col
                    && line >= {3'd0, cur_shape[4:0]};
    end

    // 2: the two memories answer.  3: the cell.  4: four lines of its character
    reg        de_2 = 1'b0, in_2 = 1'b0, cursor_2 = 1'b0, status_2q = 1'b0;
    reg        de_3 = 1'b0, in_3 = 1'b0, cursor_3 = 1'b0;
    reg        de_4 = 1'b0, in_4 = 1'b0, cursor_4 = 1'b0;
    reg  [2:0] dot_2 = 3'd0, dot_3 = 3'd0, dot_4 = 3'd0;
    reg  [7:0] line_2 = 8'd0, line_4 = 8'd0;
    reg [31:8] cell_4 = 24'd0;
    always @(posedge clk_pix) begin
        {de_2, in_2, cursor_2, dot_2, line_2} <= {de_1, in_1, cursor_1, dot_1, line_1};
        status_2q                             <= status_1;
        {de_3, in_3, cursor_3, dot_3, line_3} <= {de_2, in_2, cursor_2, dot_2, line_2};
        cell_3                                <= status_2q ? status_2 : text_2;
        {de_4, in_4, cursor_4, dot_4, line_4} <= {de_3, in_3, cursor_3, dot_3, line_3};
        cell_4                                <= cell_3[31:8];
    end

    // 5: is this dot lit, and in which colours?
    wire [7:0] dots = font_4[{~line_4[1:0], 3'b000} +: 8];      // line 0 is in the highest byte
    reg        de_5 = 1'b0, in_5 = 1'b0, lit_5 = 1'b0, turn_5 = 1'b0;
    reg  [8:0] fore_5 = 9'd0, back_5 = 9'd0;                    // blue, green, red: three bits each
    always @(posedge clk_pix) begin
        {de_5, in_5} <= {de_4, in_4};
        lit_5        <= dots[~dot_4] && line_4[7:4] == 4'd0 && !(cell_4[29] && frames[4]);      // bit 7 is the leftmost dot
        turn_5       <= cursor_4 || (cell_4[31] && !frames[4]);
        fore_5       <= cell_4[30] ? cell_4[25:17] : cell_4[16:8];
        back_5       <= cell_4[30] ? cell_4[16:8]  : cell_4[25:17];
    end

    // 6: the colour, at 8 bits each
    function [7:0] wide(input [2:0] c);
        wide = {c, c, c[2:1]};
    endfunction
    wire [8:0] ink = (lit_5 ? fore_5 : back_5) ^ {9{turn_5}};
    always @(posedge clk_pix) begin
        de_out <= de_5;
        if (!de_5 || blank) {red, green, blue} <= 24'h000000;
        else if (in_5)      {red, green, blue} <= {wide(ink[2:0]), wide(ink[5:3]), wide(ink[8:6])};
        else                {red, green, blue} <= {wide(border[7:5]), wide(border[4:2]), {4{border[1:0]}}};
    end

    // The rest takes the same six clocks.
    reg [4:0] hsync_d = 5'h1F, vsync_d = 5'h1F, vblank_d = 5'h00;
    always @(posedge clk_pix) begin
        {hsync_out,  hsync_d}  <= {hsync_d,  hsync};
        {vsync_out,  vsync_d}  <= {vsync_d,  vsync};
        {vblank_out, vblank_d} <= {vblank_d, vblank};
    end

endmodule
