// slotregs.v - the registers that come with the slot: the ID, interrupts, the line and frame counters, DDC
//
// Revision 2, 18 Dec 2026. Checked in simulation by tb_slot.sv; not yet run on hardware.
//   Revision 2: INT_EN and INT_STAT bit 2, a blit is done (docs/VideoAccel.md). VERSION 2.
//   Revision 1, 17 Dec 2026.
//
// cardregs.v has the registers for the picture. These are the rest, by their offset from 0x3000_0500
// (docs/VideoCard.md 11.2):
//   00-03  ID         "RVID": 0x52, 0x56, 0x49, 0x44
//   04     VERSION    2
//   06     INT_EN     bit 0: the vertical blank may interrupt. Bit 1: the raster line may. Bit 2: a blit that asked
//                     for it, in GO's bit 11, may, when it's done.
//   07     INT_STAT   the same bits, set when it happens, enabled or not. Writing 1 clears a bit. If it happens again
//                     in the same clock, it stays set.
//   0A-0B  RASTER     the line for the raster interrupt, highest byte first. Writing 0B takes both bytes.
//   12-13  LINE       the line the screen is on: 0 to 479 (599, 767) are the visible ones, then the front porch, the
//                     sync and the back porch, up to 524 (627, 805). Reading 12 holds 13.
//   14-17  FRAMES     counts frames, at the end of each one's last visible line. Reading 14 holds 15-17.
//   24     DDC        the display's data lines: bit 0 SDA, bit 1 SCL. Reading gives their levels. Writing 0 to a bit
//                     pulls that line low, and writing 1 lets it go, so its pull-up takes it high.
//   28     SCRATCH    for bus tests
// The others read 0 here, and cardregs.v answers for its own.
//
// The line comes from a second video_timing.v on the pixel clock, which counts in step with videocard.v's own: both
// start together from rst_pix. A line lasts 20 us or more, so it crosses to clk in a register with an enable that
// comes through two flip-flops. The raster line is the one whose sync has just started: its first pixel comes a few
// microseconds later.
//
// rst puts every register back as after power-up. The card gives it V4's reset, nEXP_SYS_RESET.

`timescale 1ns / 1ps

module slotregs (
    input  wire        clk,                     // 100 MHz
    input  wire        rst,
    input  wire        we,                      // high for one clock to write
    input  wire        re,                      // high for one clock to read
    input  wire [7:0]  addr,
    input  wire [7:0]  wdata,
    output reg  [7:0]  rdata  = 8'd0,           // a clock after addr; 0 for offsets this doesn't own
    input  wire        vblank_start,            // from videocard.v: high for one clock when a frame is over
    input  wire        blit_done,               // from videocard.v: high for one clock when a blit is done
    input  wire        sda_in,                  // the DDC lines, as the pins see them
    input  wire        scl_in,
    output wire        sda_low,                 // pull them low
    output wire        scl_low,
    output reg         irq    = 1'b0,           // pull nEXP_IRQ3 low
    output reg  [9:0]  line   = 10'd0,          // for the logic analyser's header
    output reg         line_new = 1'b0,
    // the pixel clock's side
    input  wire        clk_pix,
    input  wire        rst_pix,
    input  wire [1:0]  res_pix
);

    // ---- The line, on clk_pix ---------------------------------------------------------------------------------------
    wire [9:0] y;
    video_timing u_timing (
        .clk_pix(clk_pix), .rst_pix(rst_pix), .res(res_pix), .x(), .y(y), .de(), .hsync(), .vsync(), .vblank()
    );
    // y counts from the first visible line, so the lines of the sync and the back porch, which come first, have
    // numbers near 1024. Adding the lines of a frame puts them after the front porch.
    reg [9:0] total;
    always @* case (res_pix)
        2'd1:    total = 10'd628;
        2'd2:    total = 10'd806;
        default: total = 10'd525;
    endcase
    wire [9:0] line_now = (y >= 10'd900) ? y + total : y;
    reg  [9:0] line_pix = 10'd0;
    reg        changed  = 1'b0, line_tog = 1'b0;
    always @(posedge clk_pix) begin
        changed <= line_now != line_pix;
        if (line_now != line_pix) line_pix <= line_now;
        if (changed) line_tog <= !line_tog;     // a clock after line_pix has changed
    end

    // ---- ... and on clk ------------------------------------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) reg [1:0] tog_s = 2'b00, sda_s = 2'b11, scl_s = 2'b11;
    reg tog_was = 1'b0;
    always @(posedge clk) begin
        tog_s    <= {tog_s[0], line_tog};
        sda_s    <= {sda_s[0], sda_in};
        scl_s    <= {scl_s[0], scl_in};
        tog_was  <= tog_s[1];
        line_new <= tog_s[1] != tog_was;
        if (tog_s[1] != tog_was) line <= line_pix;
    end

    // ---- The registers --------------------------------------------------------------------------------------------------
    reg [2:0]  int_en   = 3'b000, int_stat = 3'b000;
    reg [15:0] raster   = 16'd0;
    reg [7:0]  raster_b = 8'd0;                 // 0A, until 0B is written
    reg [31:0] frames   = 32'd0;
    reg [7:0]  line_lo  = 8'd0;                 // held since 12 was read
    reg [23:0] frames_lo = 24'd0;               // held since 14 was read
    reg [1:0]  ddc      = 2'b11;
    reg [7:0]  scratch  = 8'd0;
    assign sda_low = !ddc[0];
    assign scl_low = !ddc[1];

    wire hit = line_new && {6'd0, line} == raster;  // line_new is high in the new line's first clock
    wire [2:0] event_now = {blit_done, hit, vblank_start};
    always @(posedge clk) begin
        if (vblank_start) frames <= frames + 32'd1;
        if (we) case (addr)
            8'h06: int_en   <= wdata[2:0];
            8'h07: int_stat <= (int_stat & ~wdata[2:0]) | event_now;
            8'h0A: raster_b <= wdata;
            8'h0B: raster   <= {raster_b, wdata};
            8'h24: ddc      <= wdata[1:0];
            8'h28: scratch  <= wdata;
            default: ;
        endcase
        if (!(we && addr == 8'h07)) int_stat <= int_stat | event_now;
        irq <= |(int_stat & int_en);

        case (addr)
            8'h00:   rdata <= 8'h52;            // R
            8'h01:   rdata <= 8'h56;            // V
            8'h02:   rdata <= 8'h49;            // I
            8'h03:   rdata <= 8'h44;            // D
            8'h04:   rdata <= 8'h02;
            8'h06:   rdata <= {5'd0, int_en};
            8'h07:   rdata <= {5'd0, int_stat};
            8'h0A:   rdata <= raster[15:8];
            8'h0B:   rdata <= raster[7:0];
            8'h12:   rdata <= {6'd0, line[9:8]};
            8'h13:   rdata <= line_lo;
            8'h14:   rdata <= frames[31:24];
            8'h15:   rdata <= frames_lo[23:16];
            8'h16:   rdata <= frames_lo[15:8];
            8'h17:   rdata <= frames_lo[7:0];
            8'h24:   rdata <= {6'd0, scl_s[1], sda_s[1]};
            8'h28:   rdata <= scratch;
            default: rdata <= 8'h00;
        endcase
        if (re && addr == 8'h12) line_lo   <= line[7:0];
        if (re && addr == 8'h14) frames_lo <= frames[23:0];

        if (rst) begin
            int_en    <= 3'b000;
            int_stat  <= 3'b000;
            raster    <= 16'd0;
            raster_b  <= 8'd0;
            frames    <= 32'd0;
            line_lo   <= 8'd0;
            frames_lo <= 24'd0;
            ddc       <= 2'b11;
            scratch   <= 8'd0;
            irq       <= 1'b0;
        end
    end

endmodule
