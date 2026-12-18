// gfxmode.v - the video card's graphics modes: asks for lines, and turns them into pixels
//
// Revision 1, 17 Dec 2026. Checked in simulation by tb_videocard.sv and tb_gfx_test.sv; not yet run on hardware.
//
// A pixel is the byte at START + y * PITCH + x, or with 16 bits per pixel the word at START + y * PITCH + 2x
// (docs/VideoCard.md 8.2). The byte is an index into the palette: 256 longwords, 0x00RRGGBB. The word is the
// colour itself, RRRRRGGG GGGBBBBB.
//
// The lines come from gfxmem.v's two line buffers. Even lines are in the first and odd lines in the second. When
// the last pixel of line y has been read, its buffer is free, so this asks for line y + 2. The two lines above the
// picture ask for lines 0 and 1. So each line is asked for a whole line before it's due.
//
// The picture comes out seven pixel clocks after video_timing.v's outputs go in: one after textmode.v's, whose
// picture also passes through here. In text mode this shows the text, and asks for no lines.

`timescale 1ns / 1ps

module gfxmode #(
    parameter PALETTE_FILE = ""                 // the palette at power-up (vram32.v)
) (
    // the 68030's side of the palette
    input  wire         clk,
    input  wire [7:0]   pal_addr,
    input  wire [3:0]   pal_we,                 // one per byte; 3 is bits 31-24
    input  wire [31:0]  pal_wdata,
    output wire [31:0]  pal_rdata,              // a clock after pal_addr

    // the screen's side, from video_timing.v
    input  wire         clk_pix,
    input  wire         rst_pix,
    input  wire [1:0]   res,
    input  wire [10:0]  x,
    input  wire [9:0]   y,
    // from cardregs.v. They only change in the vertical blank.
    input  wire         graphics,
    input  wire         deep,                   // 16 bits per pixel, not 8
    input  wire         blank,
    input  wire [23:4]  start,
    input  wire [15:4]  pitch,
    // to and from gfxmem.v
    output reg          line_req  = 1'b0,       // turns over to ask for a line. A reset leaves it as it is.
    output reg  [23:4]  line_addr = 20'd0,
    output reg  [7:0]   line_len  = 8'd0,
    output reg          line_buf  = 1'b0,
    output reg  [7:0]   buf_addr  = 8'd0,
    input  wire [127:0] buf_data,
    // the text's picture, from textmode.v
    input  wire [7:0]   text_red,
    input  wire [7:0]   text_green,
    input  wire [7:0]   text_blue,
    input  wire         text_de,
    input  wire         text_hsync,
    input  wire         text_vsync,
    // the picture
    output reg  [7:0]   red       = 8'd0,
    output reg  [7:0]   green     = 8'd0,
    output reg  [7:0]   blue      = 8'd0,
    output reg          de_out    = 1'b0,
    output reg          hsync_out = 1'b1,
    output reg          vsync_out = 1'b1
);

    // ---- Asking for lines --------------------------------------------------------------------------------
    reg [10:0] width;
    reg [9:0]  height;
    always @* begin
        case (res)
            2'd1:    begin width = 11'd800;  height = 10'd600; end
            2'd2:    begin width = 11'd1024; height = 10'd768; end
            default: begin width = 11'd640;  height = 10'd480; end
        endcase
    end

    // y goes on counting outside the picture: the two lines above it are 1022 and 1023, so for them this is 0 and 1.
    wire [9:0] next = y + 10'd2;
    always @(posedge clk_pix) begin
        if (!rst_pix && graphics && x == width && next < height) begin
            line_req  <= !line_req;
            line_addr <= (next == 10'd0) ? start : line_addr + {8'd0, pitch};
            line_buf  <= next[0];
            line_len  <= deep ? {1'b0, width[10:4]} << 1 : {1'b0, width[10:4]};
        end
    end

    // ---- Along the line, in seven stages. Each signal ends in its stage's number. ----------------------------
    // 1: which block of the line.  2: the buffer answers (buf_data)
    reg [3:0] sub_1 = 4'd0, sub_2 = 4'd0;       // which pixel of the block
    always @(posedge clk_pix) begin
        buf_addr <= {y[0], deep ? x[9:3] : {1'b0, x[9:4]}};
        sub_1    <= deep ? {x[2:0], 1'b0} : x[3:0];
        sub_2    <= sub_1;
    end

    // 3: its longword.  4: its byte or word. The pixel at the lowest address is in the highest bits.
    reg [31:0] long_3 = 32'd0;
    reg [1:0]  sub_3  = 2'd0;
    reg [15:0] pix_4  = 16'd0;
    always @(posedge clk_pix) begin
        long_3 <= buf_data[{sub_2[3:2], 5'd0} +: 32];
        sub_3  <= sub_2[1:0];
        pix_4  <= deep ? long_3[{!sub_3[1], 4'd0} +: 16] : {8'd0, long_3[{~sub_3, 3'd0} +: 8]};
    end

    // 5: the palette answers (pal_5).  6: the colour, at 8 bits each
    wire [31:0] pal_5;
    reg  [15:0] pix_5 = 16'd0;
    reg  [23:0] rgb_6 = 24'd0;
    vram32 #(.ADDR_BITS(8), .INIT_FILE(PALETTE_FILE)) u_ram_palette (
        .clk(clk), .addr(pal_addr), .we(pal_we), .wdata(pal_wdata), .rdata(pal_rdata),
        .clk_pix(clk_pix), .addr_pix(pix_4[7:0]), .rdata_pix(pal_5)
    );
    always @(posedge clk_pix) begin
        pix_5 <= pix_4;
        rgb_6 <= !deep ? pal_5[23:0]
                       : {pix_5[15:11], pix_5[15:13], pix_5[10:5], pix_5[10:9], pix_5[4:0], pix_5[4:2]};
    end

    // 7: this picture or the text's
    always @(posedge clk_pix) begin
        de_out    <= text_de;
        hsync_out <= text_hsync;
        vsync_out <= text_vsync;
        if (!graphics)              {red, green, blue} <= {text_red, text_green, text_blue};
        else if (!text_de || blank) {red, green, blue} <= 24'h000000;
        else                        {red, green, blue} <= rgb_6;
    end

endmodule
