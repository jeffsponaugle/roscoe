// tb_pixclk.v - checks pixclk.v with Vivado's model of the clock generator
//
// Revision 1, 17 Dec 2026. It prints TB PASS or TB FAIL. check-video.ps1 runs it.
//
// What it checks:
//   * after power-up and after every change of resolution: the pixel clock against VESA's figure (0.1 %),
//     the 5x clock at exactly five times that, and their edges together;
//   * every register written, against three clock generators that have the same settings built in;
//   * at all times: no short pulse on clk_pix, rst_pix goes up only while clk_pix stands still and down only
//     in step with it, and the resolution changes only in between;
//   * new requests in the middle of a change, a lost lock, and a lock that takes far too long.

`timescale 1ns / 1ps

module tb_pixclk;

    reg clk100 = 1'b0;
    always #5 clk100 = ~clk100;

    reg  [1:0] res = 2'd0;
    wire [1:0] res_now, res_pix;
    wire       stable, clk_pix, clk_5x, rst_pix;
    pixclk dut (.clk100(clk100), .res(res), .res_now(res_now), .stable(stable),
                .clk_pix(clk_pix), .clk_5x(clk_5x), .rst_pix(rst_pix), .res_pix(res_pix));

    integer errors = 0;
    task fail(input [8*80:1] what);
        begin
            errors = errors + 1;
            if (errors <= 40) $display("FAIL at %0.1f ns: %0s", $realtime, what);
        end
    endtask

    // VESA's pixel clocks, in MHz: the answer that's wanted, not how pixclk.v gets there
    function real vesa_mhz(input [1:0] r);
        vesa_mhz = (r == 2'd1) ? 40.0 : (r == 2'd2) ? 65.0 : 25.175;
    endfunction
    function real half_ns(input [1:0] r);
        half_ns = 500.0 / vesa_mhz(r);
    endfunction

    // ---- Watch every edge --------------------------------------------------------------------------
    real    t_rise = 0.0, t_fall = 0.0, t_5x = 0.0;     // the last edges
    real    worst_skew = 0.0, skew;
    integer fives = 0;                                  // 5x clocks since the last pixel clock
    integer pulses = 0;                                 // pixel clocks so far
    integer in_reset = 0;                               // pixel clocks during this reset
    reg     counting = 1'b0;
    always @(posedge clk_5x) begin
        fives = fives + 1;
        t_5x  = $realtime;
    end
    always @(posedge clk_pix) begin
        if (pulses > 0 && $realtime - t_fall < 0.98 * half_ns(res_now)) fail("clk_pix was low for too short a time");
        t_rise = $realtime;
        pulses = pulses + 1;
        if (rst_pix) in_reset = in_reset + 1;
        #0.3;                                           // long enough for a 5x edge at the same moment
        skew = (t_5x > t_rise) ? t_5x - t_rise : t_rise - t_5x;
        if (stable) begin
            if (skew > worst_skew) worst_skew = skew;
            if (skew > 0.15) fail("the edges of clk_pix and clk_5x aren't together");
            if (counting && fives != 5) fail("not five 5x clocks in a pixel clock");
        end
        counting = stable;
        fives = 0;
    end
    always @(negedge clk_pix) if (pulses > 0) begin
        t_fall = $realtime;
        if (t_fall - t_rise < 0.98 * half_ns(res_now) || t_fall - t_rise > 1.02 * half_ns(res_now))
            fail("a pulse on clk_pix has the wrong length");
    end

    always @(posedge rst_pix) if ($realtime > 0.0) begin
        if (clk_pix !== 1'b0 || $realtime - t_fall < 100.0) fail("rst_pix went up while clk_pix was running");
        in_reset = 0;
    end
    always @(negedge rst_pix) begin
        if ($realtime - t_rise > 0.2) fail("rst_pix went down out of step with clk_pix");
        if (in_reset < 10) fail("rst_pix saw fewer than 10 pixel clocks");
        if (res_pix !== res_now) fail("rst_pix went down before res_pix was right");
    end
    always @(res_now) if ($realtime > 0.0) begin
        if (rst_pix !== 1'b1) fail("res_now changed outside reset");
        if (clk_pix !== 1'b0 || (pulses > 0 && $realtime - t_fall < 100.0)) fail("res_now changed while clk_pix was running");
        if (res_now === 2'd3) fail("res_now is 3");
    end
    always @(res_pix) if ($realtime > 0.0 && rst_pix !== 1'b1) fail("res_pix changed outside reset");
    reg expect_late = 1'b0;                             // the request changes again on the way
    always @(posedge stable) if (res_now !== ((res == 2'd3) ? 2'd0 : res) && !expect_late) fail("stable, but for another resolution");

    // ---- The registers: what the design writes, against generators with the settings built in ----------
    localparam integer REGS = 13;
    function [6:0] reg_addr(input integer i);
        case (i)
            0: reg_addr = 7'h28;  1: reg_addr = 7'h08;  2: reg_addr = 7'h09;  3: reg_addr = 7'h0A;
            4: reg_addr = 7'h0B;  5: reg_addr = 7'h16;  6: reg_addr = 7'h14;  7: reg_addr = 7'h15;
            8: reg_addr = 7'h18;  9: reg_addr = 7'h19; 10: reg_addr = 7'h1A; 11: reg_addr = 7'h4E;
            default: reg_addr = 7'h4F;
        endcase
    endfunction
    reg  [6:0]  ref_addr = 7'd0;
    reg         ref_den  = 1'b0;
    wire [15:0] ref_do0, ref_do1, ref_do2;
    wire        ref_rdy;
    builtin_mmcm #(.M(34.0), .D(3), .N5(9.0), .N(45)) ref0 (.clk(clk100), .addr(ref_addr), .den(ref_den), .dout(ref_do0), .drdy(ref_rdy));
    builtin_mmcm #(.M(10.0), .D(1), .N5(5.0), .N(25)) ref1 (.clk(clk100), .addr(ref_addr), .den(ref_den), .dout(ref_do1), .drdy());
    builtin_mmcm #(.M(13.0), .D(2), .N5(2.0), .N(10)) ref2 (.clk(clk100), .addr(ref_addr), .den(ref_den), .dout(ref_do2), .drdy());

    reg [15:0] wanted [0:3*REGS-1];
    reg [15:0] written [0:127];
    reg [127:0] was_written = 128'd0;
    reg         refs_ready = 1'b0;
    integer     k;
    initial begin
        #200;
        for (k = 0; k < REGS; k = k + 1) begin
            @(posedge clk100); #1 ref_addr = reg_addr(k); ref_den = 1'b1;
            @(posedge clk100); #1 ref_den = 1'b0;
            while (!ref_rdy) @(negedge clk100);
            wanted[k]          = ref_do0;
            wanted[REGS + k]   = ref_do1;
            wanted[2*REGS + k] = ref_do2;
            @(posedge clk100);
        end
        refs_ready = 1'b1;
    end

    always @(posedge dut.mmcm_rst) was_written = 128'd0;
    always @(posedge clk100) if (dut.den && dut.dwe) begin
        if (!dut.mmcm_rst) fail("a register was written while the clock generator wasn't in reset");
        written[dut.addr]     = dut.di;
        was_written[dut.addr] = 1'b1;
    end

    integer j, b, regs_checked = 0;
    reg [127:0] expected_set;
    task check_registers;                               // bits the model leaves unknown don't matter
        begin
            wait (refs_ready);
            expected_set = 128'd0;
            for (j = 0; j < REGS; j = j + 1) begin
                expected_set[reg_addr(j)] = 1'b1;
                for (b = 0; b < 16; b = b + 1)
                    if (wanted[res_now*REGS + j][b] !== 1'bx && written[reg_addr(j)][b] !== wanted[res_now*REGS + j][b]) begin
                        errors = errors + 1;
                        $display("FAIL: res %0d, register %h: wrote %b, wanted %b", res_now, reg_addr(j), written[reg_addr(j)], wanted[res_now*REGS + j]);
                        b = 16;
                    end
                regs_checked = regs_checked + 1;
            end
            if (was_written !== expected_set) fail("not the 13 registers it should have written");
        end
    endtask

    // ---- Measure the clock over 200 periods ----------------------------------------------------------
    real t0, mhz;
    task measure;
        begin
            @(posedge clk_pix); t0 = $realtime;
            repeat (200) @(posedge clk_pix);
            mhz = 200.0 * 1000.0 / ($realtime - t0);
            if (mhz < 0.999 * vesa_mhz(res) || mhz > 1.001 * vesa_mhz(res)) fail("the pixel clock has the wrong frequency");
        end
    endtask

    // ---- Ask for a resolution and wait for it ----------------------------------------------------------
    real    t_ask, took;
    integer changes = 0;
    task wait_stable(input real limit_ns);
        begin
            t_ask = $realtime;
            while (!(stable && res_now === ((res == 2'd3) ? 2'd0 : res)) && $realtime - t_ask < limit_ns) @(negedge clk100);
            took = $realtime - t_ask;
            if (!stable) fail("the clock never came back");
        end
    endtask
    task change(input [1:0] r);
        begin
            @(posedge clk100); #1 res = r;
            repeat (3) @(negedge clk100);
            wait_stable(400000.0);
            measure;
            check_registers;
            changes = changes + 1;
            $display("  res %0d: %0.3f MHz after %0.1f us", r, mhz, took / 1000.0);
        end
    endtask

    integer i, before, seed, resets;
    always @(posedge dut.mmcm_rst) resets = resets + 1;

    initial begin
        seed = 32'h0517_2026;
        resets = 0;
        wait_stable(400000.0);
        measure;
        check_registers;
        $display("  after power-up: res %0d, %0.3f MHz after %0.1f us", res_now, mhz, took / 1000.0);

        // every change there is, then 3, which counts as 0
        change(2'd1); change(2'd2); change(2'd0); change(2'd2); change(2'd1); change(2'd0);
        change(2'd1); change(2'd3);
        before = resets;
        change(2'd0);
        if (resets != before) fail("3 to 0 isn't a change, but the clock was set up again");

        // nothing asked for: nothing may happen
        before = pulses;
        repeat (10000) @(posedge clk100);
        if (resets != 0 && !stable) fail("the clock stopped by itself");
        if (pulses - before < 2500) fail("clk_pix missed pulses while nothing was asked for");

        // a second request at any moment of a change
        expect_late = 1'b1;
        for (i = 0; i < 40; i = i + 1) begin
            @(posedge clk100); #1 res = $random(seed);
            repeat ($unsigned($random(seed)) % 900) @(posedge clk100);
            #1 res = $random(seed);
            repeat ($unsigned($random(seed)) % 60) @(posedge clk100);
            #1 res = $random(seed);
            repeat (3) @(negedge clk100);
            wait_stable(800000.0);
            measure;
            check_registers;
        end
        expect_late = 1'b0;

        // the lock drops out for a moment
        before = resets;
        force dut.locked = 1'b0;
        repeat (20) @(posedge clk100);
        release dut.locked;
        repeat (100) @(posedge clk100);
        if (stable) fail("a lost lock went unnoticed");
        wait_stable(400000.0);
        measure;
        check_registers;
        if (resets == before) fail("after a lost lock the clock wasn't set up again");

        // no lock for 2 ms: it has to keep trying, with clk_pix stopped
        force dut.locked = 1'b0;
        repeat (500) @(posedge clk100);
        before = pulses;
        resets = 0;
        #2000000;
        if (resets < 2) fail("it gave up waiting for the lock");
        if (pulses != before) fail("clk_pix ran without a lock");
        release dut.locked;
        wait_stable(1500000.0);
        measure;
        check_registers;

        $display("  %0d registers compared, %0d pixel clocks watched, worst skew to the 5x clock %0.0f ps",
                 regs_checked, pulses, worst_skew * 1000.0);
        if (errors == 0) $display("TB PASS (tb_pixclk)");
        else             $display("TB FAIL (tb_pixclk): %0d errors", errors);
        $finish;
    end

    initial begin
        #20000000;
        $display("TB FAIL (tb_pixclk): it never finished");
        $finish;
    end

endmodule


// A clock generator with its settings built in, whose registers can be read
module builtin_mmcm #(
    parameter real    M  = 10.0,
    parameter integer D  = 1,
    parameter real    N5 = 5.0,
    parameter integer N  = 25
) (
    input  wire        clk,
    input  wire [6:0]  addr,
    input  wire        den,
    output wire [15:0] dout,
    output wire        drdy
);
    wire fb;
    MMCME2_ADV #(
        .BANDWIDTH("OPTIMIZED"), .COMPENSATION("INTERNAL"), .CLKIN1_PERIOD(10.0),
        .CLKFBOUT_MULT_F(M), .DIVCLK_DIVIDE(D), .CLKOUT0_DIVIDE_F(N5), .CLKOUT1_DIVIDE(N)
    ) u_mmcm (
        .CLKIN1(clk), .CLKIN2(1'b0), .CLKINSEL(1'b1), .CLKFBIN(fb), .CLKFBOUT(fb), .CLKFBOUTB(),
        .CLKOUT0(), .CLKOUT0B(), .CLKOUT1(), .CLKOUT1B(), .CLKOUT2(), .CLKOUT2B(),
        .CLKOUT3(), .CLKOUT3B(), .CLKOUT4(), .CLKOUT5(), .CLKOUT6(),
        .RST(1'b0), .PWRDWN(1'b0), .LOCKED(), .CLKINSTOPPED(), .CLKFBSTOPPED(),
        .DCLK(clk), .DADDR(addr), .DEN(den), .DWE(1'b0), .DI(16'd0), .DO(dout), .DRDY(drdy),
        .PSCLK(1'b0), .PSEN(1'b0), .PSINCDEC(1'b0), .PSDONE()
    );
endmodule
