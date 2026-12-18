// testcard.v - the picture for phase 1's HDMI test
//
// Revision 1, 17 Dec 2026. Checked in simulation by tb_testcard.v and tb_hdmi_test.sv; not yet run on
// hardware.
//
// The screen is split into eight bands of equal height:
//   1-3   eight colour bars: white, yellow, cyan, green, magenta, red, blue, black
//   4-7   red, green, blue and grey, each rising through all 256 levels from left to right
//   8     black, with one, two or three white squares for the resolution (640, 800, 1024), and a white bar
//         that moves one pixel to the right in every frame, for 256 frames, and then starts again
// A white line, one pixel wide, runs round the edge. If one of its sides is missing, the display isn't
// showing the whole picture.
//
// The colours and syncs come out one clock after they go in.

`timescale 1ns / 1ps

module testcard (
    input  wire        clk_pix,
    input  wire        rst_pix,
    input  wire [1:0]  res,             // as video_timing's; may only change while rst_pix is high
    input  wire [10:0] x,               // from video_timing
    input  wire [9:0]  y,
    input  wire        de,
    input  wire        hsync,
    input  wire        vsync,
    input  wire        vblank,
    output reg  [7:0]  red       = 8'd0,
    output reg  [7:0]  green     = 8'd0,
    output reg  [7:0]  blue      = 8'd0,
    output reg         de_out    = 1'b0,
    output reg         hsync_out = 1'b1,
    output reg         vsync_out = 1'b1
);

    reg [10:0] width;
    reg [9:0]  height;
    reg [6:0]  bar_last, band_last;     // an eighth of each, less one
    reg [8:0]  slope;                   // what a ramp gains per pixel, in 1/1024 of a level
    reg [1:0]  squares;                 // how many, less one
    always @* begin
        case (res)
            2'd1:    begin width = 11'd800;  height = 10'd600; bar_last = 7'd99;  band_last = 7'd74; slope = 9'd328; squares = 2'd1; end
            2'd2:    begin width = 11'd1024; height = 10'd768; bar_last = 7'd127; band_last = 7'd95; slope = 9'd256; squares = 2'd2; end
            default: begin width = 11'd640;  height = 10'd480; bar_last = 7'd79;  band_last = 7'd59; slope = 9'd410; squares = 2'd0; end
        endcase
    end

    // ---- Across: which bar, and how far up the ramps -------------------------------------------------
    reg [2:0]  bar      = 3'd0;
    reg [6:0]  bar_x    = 7'd0;
    reg [17:0] ramp     = 18'd0;
    wire [7:0] level    = ramp[17:10];
    always @(posedge clk_pix) begin
        if (!de) begin
            bar   <= 3'd0;
            bar_x <= 7'd0;
            ramp  <= 18'd0;
        end else begin
            ramp <= ramp + {9'd0, slope};
            if (bar_x == bar_last) begin
                bar   <= bar + 3'd1;
                bar_x <= 7'd0;
            end else begin
                bar_x <= bar_x + 7'd1;
            end
        end
    end

    // ---- Down: which band, and the line within it ----------------------------------------------------
    reg [2:0]  band   = 3'd0;
    reg [6:0]  band_y = 7'd0;
    reg [7:0]  moved  = 8'd0;           // how far the moving bar has come
    always @(posedge clk_pix) begin
        if (rst_pix || vblank) begin
            band   <= 3'd0;
            band_y <= 7'd0;
        end else if (de_out && !de) begin   // a visible line has ended
            if (band_y == band_last) begin
                band   <= band + 3'd1;
                band_y <= 7'd0;
            end else begin
                band_y <= band_y + 7'd1;
            end
        end
        if (rst_pix)     moved <= 8'd0;
        else if (vblank) moved <= moved + 8'd1;
    end

    // ---- The picture -------------------------------------------------------------------------------
    wire        edge_px = x == 11'd0 || x == width - 11'd1 || y == 10'd0 || y == height - 10'd1;
    wire        in_row  = band_y >= 7'd14 && band_y < 7'd46;    // 32 lines for the squares and the moving bar
    wire        square  = in_row && x[5] && x[10:6] <= {3'd0, squares};
    wire [10:0] bar_at  = {1'b0, width[10:1]} + {3'd0, moved};  // it starts in the middle of the screen
    wire        mover   = in_row && x >= bar_at && x < bar_at + 11'd8;

    always @(posedge clk_pix) begin
        de_out    <= de;
        hsync_out <= hsync;
        vsync_out <= vsync;
        if (!de)          {red, green, blue} <= 24'h000000;
        else if (edge_px) {red, green, blue} <= 24'hFFFFFF;
        else case (band)
            3'd0, 3'd1, 3'd2: {red, green, blue} <= {{8{!bar[1]}}, {8{!bar[2]}}, {8{!bar[0]}}};
            3'd3:             {red, green, blue} <= {level, 8'd0, 8'd0};
            3'd4:             {red, green, blue} <= {8'd0, level, 8'd0};
            3'd5:             {red, green, blue} <= {8'd0, 8'd0, level};
            3'd6:             {red, green, blue} <= {level, level, level};
            default:          {red, green, blue} <= {24{square || mover}};
        endcase
    end

endmodule
