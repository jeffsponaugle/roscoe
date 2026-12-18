// picture.v - draws phase 3's two test pictures, a longword at a time
//
// Revision 1, 17 Dec 2026. Checked in simulation by tb_gfx_test.sv; not yet run on hardware.
//
// Both fill the screen, in any of the three resolutions and at 8 or 16 bits per pixel. Picture A comes first, and
// B goes right below it, with 2,048 bytes from each line to the next. Both have a white edge, one pixel wide.
//
//   A is split into eight bands of equal height, like phase 1's test card:
//     1-3   eight colour bars: white, yellow, cyan, green, magenta, red, blue, black
//     4-7   red, green, blue and grey, each rising from left to right
//     8     single pixels, white and black by turns, like a chessboard
//     Two thin diagonals run through all of it. They're straight only if each line is in its place.
//   B, at 8 bits per pixel: all 256 colours of the palette, 16 to a row
//   B, at 16: red rises to the right and blue falls, and green rises downwards: 32 levels, 32 and 64

`timescale 1ns / 1ps

module picture (
    input  wire        clk,
    input  wire        start,                   // high for one clock: begin with A's first longword
    input  wire        next,                    // high for one clock: word has been taken
    input  wire [1:0]  res,                     // 0: 640 x 480, 1: 800 x 600, 2: 1024 x 768
    input  wire        deep,                    // 16 bits per pixel, not 8
    output reg         valid = 1'b0,            // word is there
    output reg  [31:0] word  = 32'd0,           // the leftmost pixel is in the highest bits
    output wire [21:2] addr,                    // where it goes
    output wire        last                     // it's B's last
);

    reg [10:0] width;
    reg [9:0]  height;
    always @* case (res)
        2'd1:    begin width = 11'd800;  height = 10'd600; end
        2'd2:    begin width = 11'd1024; height = 10'd768; end
        default: begin width = 11'd640;  height = 10'd480; end
    endcase

    reg  drawing = 1'b0;
    wire run = drawing && (!valid || next);     // everything below stands still until word has been taken

    // ---- The next pixel's place ------------------------------------------------------------------------------
    // u and v are its column and line as parts of 256 of the width and the height. Both screens and bands divide
    // well that way: u[7:5] is the colour bar, v[7:5] the band, and u itself the level of a ramp.
    reg         which = 1'b0;                   // 0: A, 1: B
    reg  [10:0] x = 11'd0;
    reg  [9:0]  y = 10'd0;
    reg  [7:0]  u = 8'd0, v = 8'd0;
    reg  [10:0] u_rest = 11'd0;                 // 256 * x - width * u
    reg  [9:0]  v_rest = 10'd0;                 // 256 * y - height * v
    reg  signed [12:0] d1 = 13'sd0, d2 = 13'sd0;        // 3x - 4y, and the same from the right-hand side
    wire        right  = x == width - 11'd1;
    wire        bottom = y == height - 10'd1;
    wire [10:0] u_more = u_rest + 11'd256;
    wire [9:0]  v_more = v_rest + 10'd256;
    wire signed [12:0] y4     = {1'b0, y, 2'b00};                                   // 4y
    wire signed [12:0] right3 = {1'b0, width, 1'b0} + {2'b00, width} - 13'd3;       // 3 * (width - 1)
    always @(posedge clk) if (start) begin
        which <= 1'b0;
        x <= 11'd0;  u <= 8'd0;  u_rest <= 11'd0;
        y <= 10'd0;  v <= 8'd0;  v_rest <= 10'd0;
        d1 <= 13'sd0;
        d2 <= right3;
    end else if (run) begin
        if (!right) begin
            x      <= x + 11'd1;
            u      <= (u_more >= width) ? u + 8'd1 : u;
            u_rest <= (u_more >= width) ? u_more - width : u_more;
            d1     <= d1 + 13'sd3;
            d2     <= d2 - 13'sd3;
        end else begin
            x  <= 11'd0;  u <= 8'd0;  u_rest <= 11'd0;
            d1 <= bottom ? 13'sd0 : -y4 - 13'sd4;
            d2 <= bottom ? right3 : right3 - y4 - 13'sd4;
            if (!bottom) begin
                y      <= y + 10'd1;
                v      <= (v_more >= height) ? v + 8'd1 : v;
                v_rest <= (v_more >= height) ? v_more - height : v_more;
            end else begin
                which <= 1'b1;
                y <= 10'd0;  v <= 8'd0;  v_rest <= 10'd0;
            end
        end
    end

    // ---- Its colour --------------------------------------------------------------------------------------------------
    reg        frame_1 = 1'b0, cross_1 = 1'b0, which_1 = 1'b0, chess_1 = 1'b0;
    reg  [7:0] u_1 = 8'd0, v_1 = 8'd0;
    reg [23:0] rgb;                             // A's, red in the highest byte
    always @* begin
        case (v_1[7:5])
            3'd0, 3'd1, 3'd2: rgb = {{8{!u_1[6]}}, {8{!u_1[7]}}, {8{!u_1[5]}}};
            3'd3:             rgb = {u_1, 16'd0};
            3'd4:             rgb = {8'd0, u_1, 8'd0};
            3'd5:             rgb = {16'd0, u_1};
            3'd6:             rgb = {u_1, u_1, u_1};
            default:          rgb = {24{chess_1}};
        endcase
        if (cross_1) rgb = rgb ^ 24'h808080;    // so a diagonal shows on any colour
    end
    reg [15:0] pix_2 = 16'd0;
    always @(posedge clk) if (run) begin
        frame_1 <= x == 11'd0 || right || y == 10'd0 || bottom;
        cross_1 <= (d1 > -13'sd4 && d1 < 13'sd4) || (d2 > -13'sd4 && d2 < 13'sd4);
        which_1 <= which;
        chess_1 <= x[0] == y[0];
        u_1     <= u;
        v_1     <= v;
        if (frame_1)      pix_2 <= 16'hFFFF;
        else if (which_1) pix_2 <= deep ? {u_1[7:3], v_1[7:2], ~u_1[7:3]} : {8'd0, v_1[7:4], u_1[7:4]};
        else              pix_2 <= deep ? {rgb[23:19], rgb[15:10], rgb[7:3]} : {8'd0, rgb[23:21], rgb[15:13], rgb[7:6]};
    end

    // ---- Two or four of them make a longword --------------------------------------------------------------------------
    reg  [1:0] waits = 2'd0;                    // until the first pixel has come through
    reg  [1:0] count = 2'd0;
    reg  [10:0] line = 11'd0;                   // which line of both pictures together,
    reg  [8:0]  col  = 9'd0;                    // and which of its longwords
    wire [8:0]  col_last  = deep ? width[10:1] - 10'd1 : width[10:2] - 9'd1;
    wire [10:0] line_last = {height, 1'b0} - 11'd1;
    assign addr = {line, col};
    assign last = line == line_last && col == col_last;
    always @(posedge clk) begin
        if (next) begin
            valid <= 1'b0;
            if (last) drawing <= 1'b0;
            col <= (col == col_last) ? 9'd0 : col + 9'd1;
            if (col == col_last) line <= line + 11'd1;
        end
        if (run) begin
            if (waits != 2'd0) begin
                waits <= waits - 2'd1;
            end else begin
                word  <= deep ? {word[15:0], pix_2} : {word[23:0], pix_2[7:0]};
                count <= count + 2'd1;
                if (deep ? count[0] : &count) valid <= 1'b1;
            end
        end
        if (start) begin
            drawing <= 1'b1;
            valid   <= 1'b0;
            waits   <= 2'd2;
            count   <= 2'd0;
            col     <= 9'd0;
            line    <= 11'd0;
        end
    end

endmodule
