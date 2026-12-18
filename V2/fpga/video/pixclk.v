// pixclk.v - the video card's pixel clock, which can change while the FPGA runs
//
// Revision 1, 17 Dec 2026. For the Alchitry Pt V2 (XC7A100T). Checked in simulation by tb_pixclk.v and
// tb_hdmi_test.sv, with Vivado's model of the clock generator; not yet run on hardware.
//
// One MMCM turns the Pt's 100 MHz into the pixel clock and five times the pixel clock, which the HDMI
// serialisers need. For another resolution, its settings are rewritten through its DRP port.
//
//   res  picture      M    D     VCO, MHz    N5   5x clock    N    pixel clock    frames
//   0    640 x 480    34   3     1133.33     9    125.93      45   25.185 MHz     59.97 Hz
//   1    800 x 600    10   1     1000.00     5    200.00      25   40.000 MHz     60.32 Hz
//   2    1024 x 768   13   2      650.00     2    325.00      10   65.000 MHz     60.00 Hz
//   3    the same as 0
//
// VCO = 100 MHz x M / D, 5x clock = VCO / N5, pixel clock = VCO / N. VESA's clock for 640 x 480 is
// 25.175 MHz, so this one is 0.04 % fast. The VCO stays within 600-1200 MHz, which every speed grade allows.
// Of the two settings that give 65 MHz, this one has the lower jitter by Vivado's estimate: 160 ps on the 5x
// clock, against 180 for M / D = 39 / 4.
//
// How a change goes, on clk100:
//   1. Close the gate on clk_pix. It stops low, and never gives a short pulse. (One of those on a block
//      RAM's clock can spoil what the RAM holds, and the card's text and fonts will live in block RAM.)
//   2. Raise rst_pix while clk_pix stands still, and take the new resolution into res_now.
//   3. Reset the MMCM, rewrite its 13 registers, and wait for it to lock.
//   4. Open the gate. 64 clocks later, let rst_pix go, in step with clk_pix.
// The same steps set the clock up after the FPGA loads, and again if the MMCM ever loses lock.

`timescale 1ns / 1ps

module pixclk (
    input  wire       clk100,           // 100 MHz, always running
    input  wire [1:0] res,              // the resolution wanted (on clk100); it may change at any time
    output reg  [1:0] res_now = 2'd0,   // the resolution clk_pix is set for (on clk100)
    output reg        stable  = 1'b0,   // clk_pix is running at that speed (on clk100)
    output wire       clk_pix,          // the pixel clock
    output wire       clk_5x,           // five times as fast, and in step with it
    output wire       rst_pix,          // reset for everything on clk_pix
    output wire [1:0] res_pix           // res_now for the logic on clk_pix; it only changes while rst_pix is high
);

    // ---- What each resolution needs ----------------------------------------------------------------
    // The lock detector's and the loop filter's values depend on M only. They're from AMD's tables for the
    // 7 series, at BANDWIDTH = OPTIMIZED (XAPP888; Vivado's Clocking Wizard uses the same ones).
    reg [6:0] m, d, n5, n;
    reg [4:0] lock_dly;
    reg [9:0] lock_cnt;
    reg [3:0] cp, rs;                   // charge pump, filter resistor
    always @* begin
        case (res_now)
            2'd1: begin
                m = 7'd10; d = 7'd1; n5 = 7'd5; n = 7'd25;
                lock_dly = 5'd28; lock_cnt = 10'd1000; cp = 4'd15; rs = 4'd5;
            end
            2'd2: begin
                m = 7'd13; d = 7'd2; n5 = 7'd2; n = 7'd10;
                lock_dly = 5'd31; lock_cnt = 10'd750;  cp = 4'd15; rs = 4'd9;
            end
            default: begin
                m = 7'd34; d = 7'd3; n5 = 7'd9; n = 7'd45;
                lock_dly = 5'd31; lock_cnt = 10'd275;  cp = 4'd3;  rs = 4'd4;
            end
        endcase
    end

    // ---- The MMCM's registers ----------------------------------------------------------------------
    // A divider counts VCO clocks: high for bits 11-6, low for bits 5-0. An odd divider splits the odd one
    // with EDGE, which keeps the clock's two halves equal. To divide by 1 it's bypassed (NO_COUNT).
    function [11:0] high_low(input [6:0] div);
        high_low = (div == 7'd1) ? {6'd1, 6'd1} : {div[6:1], div[6:1] + {5'd0, div[0]}};
    endfunction
    function [1:0] edge_nocount(input [6:0] div);
        edge_nocount = (div == 7'd1) ? 2'b01 : {div[0], 1'b0};
    endfunction

    localparam [3:0] LAST_STEP = 4'd12;
    reg [3:0]  step = 4'd0;
    reg [6:0]  addr;
    reg [15:0] keep;                    // the bits of the old value that have to stay as they are
    reg [15:0] val;                     // the new value of the others
    always @* begin
        case (step)
            // all of it powered
            4'd0:    begin addr = 7'h28; keep = 16'h0000; val = 16'hFFFF; end
            // CLKOUT0, the 5x clock
            4'd1:    begin addr = 7'h08; keep = 16'h1000; val = {4'h0, high_low(n5)}; end
            4'd2:    begin addr = 7'h09; keep = 16'h8000; val = {8'h00, edge_nocount(n5), 6'd0}; end
            // CLKOUT1, the pixel clock
            4'd3:    begin addr = 7'h0A; keep = 16'h1000; val = {4'h0, high_low(n)}; end
            4'd4:    begin addr = 7'h0B; keep = 16'hFC00; val = {8'h00, edge_nocount(n), 6'd0}; end
            // the input divider, D
            4'd5:    begin addr = 7'h16; keep = 16'hC000; val = {2'b00, edge_nocount(d), high_low(d)}; end
            // the feedback divider, M
            4'd6:    begin addr = 7'h14; keep = 16'h1000; val = {4'h0, high_low(m)}; end
            4'd7:    begin addr = 7'h15; keep = 16'h8000; val = {8'h00, edge_nocount(m), 6'd0}; end
            // the lock detector
            4'd8:    begin addr = 7'h18; keep = 16'hFC00; val = {6'd0, lock_cnt}; end
            4'd9:    begin addr = 7'h19; keep = 16'h8000; val = {1'b0, lock_dly, 10'd1}; end
            4'd10:   begin addr = 7'h1A; keep = 16'h8000; val = {1'b0, lock_dly, 10'd1001}; end
            // the loop filter
            4'd11:   begin addr = 7'h4E; keep = 16'h66FF; val = {cp[3], 2'b00, cp[2:1], 2'b00, cp[0], 8'h00}; end
            default: begin addr = 7'h4F; keep = 16'h666F; val = {rs[3], 2'b00, rs[2:1], 2'b00, rs[0], 8'h00}; end
        endcase
    end

    // ---- The sequence ------------------------------------------------------------------------------
    localparam [3:0] STOP = 4'd0, HOLD = 4'd1, READ = 4'd2, READ_WAIT = 4'd3, WRITE = 4'd4, WRITE_WAIT = 4'd5,
                     LOCK = 4'd6, OPEN = 4'd7, RUN = 4'd8;
    reg  [3:0]  state    = STOP;
    reg  [16:0] timer    = 17'd0;       // clocks since STOP began, and again since OPEN began
    reg         run      = 1'b0;        // opens the gate on clk_pix
    reg         hold     = 1'b1;        // keeps rst_pix high
    reg         mmcm_rst = 1'b1;
    reg         den = 1'b0, dwe = 1'b0;
    reg  [15:0] di = 16'd0;
    wire [15:0] dout;
    wire        drdy, locked;
    (* ASYNC_REG = "TRUE" *) reg [1:0] locked_s = 2'b00;

    wire [1:0]  want = (res == 2'd3) ? 2'd0 : res;

    always @(posedge clk100) begin
        locked_s <= {locked_s[0], locked};
        den      <= 1'b0;
        dwe      <= 1'b0;
        timer    <= timer + 17'd1;
        case (state)
            STOP: begin                 // 640 ns, or 16 of the slowest pixel clocks; the gate closes within 3
                run    <= 1'b0;
                stable <= 1'b0;
                if (timer == 17'd63) state <= HOLD;
            end
            HOLD: begin
                hold <= 1'b1;
                if (timer == 17'd71) begin
                    mmcm_rst <= 1'b1;
                    res_now  <= want;
                    step     <= 4'd0;
                end
                if (timer == 17'd79) state <= READ;
            end
            READ: begin
                den   <= 1'b1;
                state <= READ_WAIT;
            end
            READ_WAIT: if (drdy) begin
                di    <= (dout & keep) | val;
                state <= WRITE;
            end
            WRITE: begin
                den   <= 1'b1;
                dwe   <= 1'b1;
                state <= WRITE_WAIT;
            end
            WRITE_WAIT: if (drdy) begin
                if (step == LAST_STEP) begin
                    mmcm_rst <= 1'b0;
                    state    <= LOCK;
                end else begin
                    step  <= step + 4'd1;
                    state <= READ;
                end
            end
            LOCK: if (locked_s[1]) begin
                run   <= 1'b1;
                timer <= 17'd0;
                state <= OPEN;
            end
            OPEN: if (timer == 17'd63) begin
                hold   <= 1'b0;
                stable <= 1'b1;
                state  <= RUN;
            end
            RUN: begin
                timer <= 17'd0;
                if (want != res_now || !locked_s[1]) state <= STOP;
            end
            default: begin
                timer <= 17'd0;
                state <= STOP;
            end
        endcase
        // The MMCM should lock within 0.1 ms (DS181). After 0.66 ms, start again from the top.
        if (timer[16]) begin
            timer <= 17'd0;
            state <= STOP;
        end
    end

    // ---- The clock generator -----------------------------------------------------------------------
    // The settings here are those for 1024 x 768, the fastest, so that's what Vivado checks the timing of
    // everything on clk_pix and clk_5x against. The sequence above always rewrites them before first use.
    wire fb, mmcm_5x, mmcm_pix, clk_free;
    MMCME2_ADV #(
        .BANDWIDTH        ("OPTIMIZED"),
        .COMPENSATION     ("INTERNAL"),
        .STARTUP_WAIT     ("FALSE"),
        .CLKIN1_PERIOD    (10.0),
        .CLKFBOUT_MULT_F  (13.0),
        .DIVCLK_DIVIDE    (2),
        .CLKOUT0_DIVIDE_F (2.0),
        .CLKOUT1_DIVIDE   (10)
    ) u_mmcm (
        .CLKIN1(clk100), .CLKIN2(1'b0), .CLKINSEL(1'b1), .CLKFBIN(fb), .CLKFBOUT(fb), .CLKFBOUTB(),
        .CLKOUT0(mmcm_5x), .CLKOUT0B(), .CLKOUT1(mmcm_pix), .CLKOUT1B(), .CLKOUT2(), .CLKOUT2B(),
        .CLKOUT3(), .CLKOUT3B(), .CLKOUT4(), .CLKOUT5(), .CLKOUT6(),
        .RST(mmcm_rst), .PWRDWN(1'b0), .LOCKED(locked), .CLKINSTOPPED(), .CLKFBSTOPPED(),
        .DCLK(clk100), .DADDR(addr), .DEN(den), .DWE(dwe), .DI(di), .DO(dout), .DRDY(drdy),
        .PSCLK(1'b0), .PSEN(1'b0), .PSINCDEC(1'b0), .PSDONE()
    );

    BUFG u_bufg_5x   (.I(mmcm_5x),  .O(clk_5x));
    BUFG u_bufg_free (.I(mmcm_pix), .O(clk_free));          // never gated: it only moves the gate

    // BUFGCE's enable has to be in step with its own clock, or it could cut a pulse short.
    (* ASYNC_REG = "TRUE" *) reg [1:0] open = 2'b00;
    always @(posedge clk_free) open <= {open[0], run};
    BUFGCE #(.SIM_DEVICE("7SERIES")) u_gate (.I(mmcm_pix), .CE(open[1]), .O(clk_pix));

    // ---- Reset for the pixel side: on at once (clk_pix stands still then), off in step with clk_pix ----
    (* ASYNC_REG = "TRUE" *) reg [2:0] rst_s = 3'b111;
    always @(posedge clk_pix or posedge hold)
        if (hold) rst_s <= 3'b111;
        else      rst_s <= {rst_s[1:0], 1'b0};
    assign rst_pix = rst_s[2];

    // Both bits have long settled when rst_pix goes: the gate opens 640 ns earlier.
    (* ASYNC_REG = "TRUE" *) reg [1:0] res_a = 2'd0, res_b = 2'd0;
    always @(posedge clk_pix) begin
        res_a <= res_now;
        res_b <= res_a;
    end
    assign res_pix = res_b;

endmodule
