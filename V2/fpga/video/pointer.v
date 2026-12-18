// pointer.v - a mouse pointer drawn over the picture
//
// Revision 1, 18 Dec 2026. Checked in simulation by tb_pointer.sv, tb_gfx_test.sv and tb_slot.sv; not yet run on
// hardware. docs/VideoAccel.md has the design.
//
// A picture of 64 x 64 pixels, 4 bits each, goes over whatever the screen shows, text or graphics. Its pixels:
//   0      see-through: the screen shows through
//   1-14   a colour from the pointer's own table of 14, 24 bits each
//   15     the screen's colour, inverted
//
// The 68030's side, in the card's memory window:
//   0x50E5_0100  POS      31-16: Y of the pointer's top left pixel, 15-0: X, both signed. Writing it as a longword
//                         moves the pointer in one go. Lines and columns count from the picture's top left, 0.
//   0x50E5_0104  CTRL     bit 0: show the pointer
//   0x50E5_0140  COLOURS  16 longwords, 0x00RRGGBB, for pixel values 0-15. Only 1-14 are used.
//   0x50E6_0000  IMAGE    2,048 bytes: 64 rows of 32 bytes. Each byte has two pixels, the left one in bits 7-4.
//   The rest of 0x50E5_0100-0x50E5_01FF reads 0 and ignores writes.
// POS and CTRL act at the next vertical blank, so the pointer never tears. The colours and the image act at once.
// rst, V4's reset, hides the pointer and puts it at 0, 0. The colours and the image keep what they have: at power-up,
// what IMAGE_FILE and COLOUR_FILE say, or all 0 without them.
//
// The screen's side: the pointer's pixel is worked out in seven stages, beside gfxmode.v's seven, and goes over its
// picture in an eighth. So the picture, DE and the syncs come out a pixel clock later than gfxmode.v's. The colours
// and the image are both in block RAM with a port for each clock, as gfxmode.v's palette is, so nothing read on the
// pixel clock comes straight from a register written on the 68030's.

`timescale 1ns / 1ps

module pointer #(
    parameter IMAGE_FILE  = "",                 // what the image and the colours hold at power-up (vram32.v)
    parameter COLOUR_FILE = ""
) (
    // the 68030's side
    input  wire        clk,                     // 100 MHz
    input  wire        rst,
    input  wire        reg_we,                  // high for one clock: POS, CTRL or a colour
    input  wire        img_we,                  // high for one clock: the image
    input  wire [10:2] addr,
    input  wire [3:0]  be,                      // [3] is bits 31-24, the lowest address
    input  wire [31:0] wdata,
    output wire [31:0] reg_rdata,               // a clock after addr
    output wire [31:0] img_rdata,               // a clock after addr
    // the screen's side
    input  wire        clk_pix,
    input  wire        rst_pix,
    input  wire        vblank,                  // from textmode.v: the last pixel of a frame is out
    input  wire [10:0] x,                       // from video_timing.v
    input  wire [9:0]  y,
    input  wire        de_t,
    input  wire [7:0]  red_in,                  // from gfxmode.v, seven clocks after x and y
    input  wire [7:0]  green_in,
    input  wire [7:0]  blue_in,
    input  wire        de_in,
    input  wire        hsync_in,
    input  wire        vsync_in,
    output reg  [7:0]  red       = 8'd0,
    output reg  [7:0]  green     = 8'd0,
    output reg  [7:0]  blue      = 8'd0,
    output reg         de_out    = 1'b0,
    output reg         hsync_out = 1'b1,
    output reg         vsync_out = 1'b1
);

    function [31:0] merge(input [31:0] was, input [31:0] nv, input [3:0] b);
        merge = {b[3] ? nv[31:24] : was[31:24], b[2] ? nv[23:16] : was[23:16],
                 b[1] ? nv[15:8]  : was[15:8],  b[0] ? nv[7:0]   : was[7:0]};
    endfunction

    // ---- The registers, on clk -------------------------------------------------------------------------------
    wire        at_pos = addr[7:2] == 6'd0;
    wire        at_ctl = addr[7:2] == 6'd1;
    wire        at_col = addr[7:6] == 2'b01;
    reg  [31:0] pos   = 32'd0;
    reg         show  = 1'b0;
    reg  [31:0] r_q   = 32'd0;                  // POS or CTRL, read
    reg         sel_c = 1'b0;                   // a colour is read
    wire [31:0] c_rdata;
    always @(posedge clk) begin
        if (reg_we && at_pos)          pos  <= merge(pos, wdata, be);
        if (reg_we && at_ctl && be[0]) show <= wdata[0];
        r_q   <= at_pos ? pos : at_ctl ? {31'd0, show} : 32'd0;
        sel_c <= at_col;
        if (rst) begin
            pos  <= 32'd0;
            show <= 1'b0;
        end
    end
    assign reg_rdata = sel_c ? {8'd0, c_rdata[23:0]} : r_q;

    // POS and CTRL cross to the screen's side at the vertical blank, as cardregs.v's registers do: the screen's side
    // asks, this side takes a copy and says so, and the screen's side takes the copy.
    reg         ask = 1'b0;
    (* ASYNC_REG = "TRUE" *) reg [1:0] ask_s = 2'b00;
    reg         ready = 1'b0;
    reg  [24:0] copy  = 25'd0;
    always @(posedge clk) begin
        ask_s <= {ask_s[0], ask};
        if (!ask_s[1]) begin
            ready <= 1'b0;
        end else if (!ready) begin
            ready <= 1'b1;
            copy  <= {show, pos[27:16], pos[11:0]};
        end
    end

    // ---- The screen's side --------------------------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) reg [1:0] ready_s = 2'b00;
    reg         want  = 1'b1;
    (* extract_enable = "yes" *)                // (it comes from clk: a clock enable, and no logic before it)
    reg         on    = 1'b0;
    reg  [11:0] pos_x = 12'd0, pos_y = 12'd0;
    always @(posedge clk_pix) begin
        ready_s <= {ready_s[0], ready};
        if (rst_pix) begin
            ask  <= 1'b0;
            want <= 1'b1;
        end else if (vblank) begin
            want <= 1'b1;
        end else if (want) begin
            if (ask && ready_s[1]) begin
                {on, pos_y, pos_x} <= copy;
                ask  <= 1'b0;
                want <= 1'b0;
            end else if (!ready_s[1]) begin
                ask  <= 1'b1;
            end
        end
    end

    // stage 1: where this pixel is in the pointer
    reg  [12:0] dx1 = 13'd0, dy1 = 13'd0;
    reg         de1 = 1'b0;
    // stage 2: which longword of the image, and which pixel in it
    reg  [8:0]  a2 = 9'd0;
    reg  [2:0]  n2 = 3'd0;
    reg         hit2 = 1'b0;
    // stage 3: the longword
    wire [31:0] word3;
    reg  [2:0]  n3 = 3'd0;
    reg         hit3 = 1'b0;
    // stage 4: the pixel's value; 5: its colour, from the table; 6-7: the colour, waiting for gfxmode.v's picture
    reg  [3:0]  v4 = 4'd0, v5 = 4'd0, v6 = 4'd0, v7 = 4'd0;
    wire [31:0] c5;
    reg  [23:0] c6 = 24'd0, c7 = 24'd0;

    vram32 #(.ADDR_BITS(9), .INIT_FILE(IMAGE_FILE)) u_image (
        .clk(clk), .addr(addr[10:2]), .we(img_we ? be : 4'd0), .wdata(wdata), .rdata(img_rdata),
        .clk_pix(clk_pix), .addr_pix(a2), .rdata_pix(word3)
    );
    vram32 #(.ADDR_BITS(4), .INIT_FILE(COLOUR_FILE)) u_colours (
        .clk(clk), .addr(addr[5:2]), .we(reg_we && at_col ? {1'b0, be[2:0]} : 4'd0), .wdata(wdata),
        .rdata(c_rdata),
        .clk_pix(clk_pix), .addr_pix(v4), .rdata_pix(c5)
    );

    always @(posedge clk_pix) begin
        dx1  <= {2'b00, x} - {pos_x[11], pos_x};
        dy1  <= {3'b000, y} - {pos_y[11], pos_y};
        de1  <= de_t;
        a2   <= {dy1[5:0], dx1[5:3]};
        n2   <= dx1[2:0];
        hit2 <= de1 && on && dx1[12:6] == 7'd0 && dy1[12:6] == 7'd0;
        n3   <= n2;
        hit3 <= hit2;
        v4   <= hit3 ? word3[4 * (7 - n3) +: 4] : 4'd0;
        v5   <= v4;
        v6   <= v5;  c6 <= c5[23:0];
        v7   <= v6;  c7 <= c6;

        // stage 8: over the picture
        case (v7)
            4'd0:    {red, green, blue} <= {red_in, green_in, blue_in};
            4'd15:   {red, green, blue} <= ~{red_in, green_in, blue_in};
            default: {red, green, blue} <= c7;
        endcase
        de_out    <= de_in;
        hsync_out <= hsync_in;
        vsync_out <= vsync_in;
    end

endmodule
