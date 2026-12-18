// video_timing.v - counts out the picture: which pixel is due, and the syncs
//
// Revision 1, 17 Dec 2026. Checked in simulation by tb_testcard.v and tb_hdmi_test.sv; not yet run on
// hardware.
//
//   res  picture      across: visible, front porch, sync, back porch   down: the same          syncs
//   0    640 x 480    640, 16, 96, 48     (800 in all)                 480, 10, 2, 33  (525)   low
//   1    800 x 600    800, 40, 128, 88    (1056)                       600, 1, 4, 23   (628)   high
//   2    1024 x 768   1024, 24, 136, 160  (1344)                       768, 3, 6, 29   (806)   low
//   3    the same as 0
//
// These are VESA's timings (docs/VideoCard.md 8.1). Each line is counted from the start of its sync pulse,
// and each frame from the start of vertical sync: sync, back porch, visible part, front porch. So vsync
// changes together with the start of hsync, as it should, and after a reset a frame starts from its top.
// All outputs come out of flip-flops, and belong to the same pixel.

`timescale 1ns / 1ps

module video_timing (
    input  wire        clk_pix,
    input  wire        rst_pix,
    input  wire [1:0]  res,             // may only change while rst_pix is high
    output reg  [10:0] x      = 11'd0,  // the pixel's column and line, from 0. They mean nothing while de is low.
    output reg  [9:0]  y      = 10'd0,
    output reg         de     = 1'b0,   // high in the visible part
    output reg         hsync  = 1'b1,   // these have the polarity the resolution wants
    output reg         vsync  = 1'b1,
    output reg         vblank = 1'b0    // high for one clock, right after the last visible pixel of a frame
);

    reg [10:0] h_sync, h_start, h_end, h_last;  // sync ends, visible part starts, ends; the line's last pixel
    reg [9:0]  v_sync, v_start, v_end, v_last;  // the same for lines
    reg        active;                          // a sync pulse's level
    always @* begin
        case (res)
            2'd1: begin
                h_sync = 11'd128; h_start = 11'd216; h_end = 11'd1016; h_last = 11'd1055;
                v_sync = 10'd4;   v_start = 10'd27;  v_end = 10'd627;  v_last = 10'd627;
                active = 1'b1;
            end
            2'd2: begin
                h_sync = 11'd136; h_start = 11'd296; h_end = 11'd1320; h_last = 11'd1343;
                v_sync = 10'd6;   v_start = 10'd35;  v_end = 10'd803;  v_last = 10'd805;
                active = 1'b0;
            end
            default: begin
                h_sync = 11'd96;  h_start = 11'd144; h_end = 11'd784;  h_last = 11'd799;
                v_sync = 10'd2;   v_start = 10'd35;  v_end = 10'd515;  v_last = 10'd524;
                active = 1'b0;
            end
        endcase
    end

    reg [10:0] h = 11'd0;
    reg [9:0]  v = 10'd0;
    always @(posedge clk_pix) begin
        if (rst_pix) begin
            h <= 11'd0;
            v <= 10'd0;
        end else if (h == h_last) begin
            h <= 11'd0;
            v <= (v == v_last) ? 10'd0 : v + 10'd1;
        end else begin
            h <= h + 11'd1;
        end

        x      <= h - h_start;
        y      <= v - v_start;
        de     <= !rst_pix && h >= h_start && h < h_end && v >= v_start && v < v_end;
        hsync  <= (!rst_pix && h < h_sync) ? active : !active;
        vsync  <= (!rst_pix && v < v_sync) ? active : !active;
        vblank <= !rst_pix && h == h_end && v == v_end - 10'd1;
    end

endmodule
