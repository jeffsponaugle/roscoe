// tb_ddr3.sv - checks phase 3's graphics test with AMD's real DDR3 controller, and a model of the DDR3 behind it
//
// Revision 2, 18 Dec 2026. It prints TB PASS or TB FAIL. check-video.ps1 runs it.
//   Revision 2: for gfx_test_top.v's revision 2, without the memory test's rounds with the blitter, which would
//   take hours here. tb_blit_ddr3.sv has the blitter with this controller.
//   Revision 1, 17 Dec 2026.
//
// The controller and the DDR3's model both come from Vivado, which makes them from ddr3_pt.prj. The model is the
// memory chip's maker's, and it complains about every command that comes too early or too late. Here the player runs
// at the slot's real speed, so the times that this bench measures are the ones to expect. It checks
//   * that the controller starts, and that the report says when, and how warm the FPGA is
//   * the memory test: all four of its orders, and what really is in the chip afterwards
//   * a picture from the chip to the display, at 1024 x 768 with 16 bits per pixel, which needs the most, while the
//     memory test goes on
//   * that the player is as fast as the slot allows, and no faster (docs/VideoCard.md 6.3)
//
// All this is slow to simulate, so it's cut short: the controller starts up in its quick way for simulations, the memory
// test does 8 longwords of each chunk, the picture has only its first four lines, and most of the blank lines are left
// out. Where nothing is measured, the player goes as fast as it can.
// hdmi_standins.sv stands in for the pixel clock and the HDMI library.

`timescale 1ns / 1ps

module tb_ddr3;
    logic clk100 = 1'b0;
    always #5 clk100 = ~clk100;

    // the FPGA's temperature, for Vivado's model of its sensor. It reads this file when the simulation starts.
    function automatic bit write_temperature();
        int f;
        f = $fopen("design.txt", "w");
        $fwrite(f, "TIME TEMP\n0 51.5\n");
        $fclose(f);
        return 1'b1;
    endfunction
    bit written = write_temperature();

    logic       usb_rx = 1'b1;
    wire  [7:0] led;
    wire        usb_tx, ck_p, ck_n;
    wire  [2:0] d_p, d_n;
    wire [15:0] dq;
    wire  [1:0] dqs_p, dqs_n, dm;
    wire [13:0] ma;
    wire  [2:0] ba;
    wire        ras_n, cas_n, we_n, reset_n;
    wire  [0:0] dck_p, dck_n, cke, cs_n, odt;
    gfx_test_top #(.BLITS(0)) dut (
        .clk100(clk100), .btn_n(1'b1), .led(led), .usb_rx(usb_rx), .usb_tx(usb_tx), .hdmi1_hpd(1'b1),
        .hdmi1_clk_p(ck_p), .hdmi1_clk_n(ck_n), .hdmi1_d_p(d_p), .hdmi1_d_n(d_n),
        .ddr3_dq(dq), .ddr3_dqs_p(dqs_p), .ddr3_dqs_n(dqs_n), .ddr3_addr(ma), .ddr3_ba(ba), .ddr3_ras_n(ras_n),
        .ddr3_cas_n(cas_n), .ddr3_we_n(we_n), .ddr3_reset_n(reset_n), .ddr3_ck_p(dck_p), .ddr3_ck_n(dck_n),
        .ddr3_cke(cke), .ddr3_cs_n(cs_n), .ddr3_dm(dm), .ddr3_odt(odt));
    ddr3_model #(.DEBUG(0), .MEM_BITS(11)) u_chip (
        .rst_n(reset_n), .ck(dck_p[0]), .ck_n(dck_n[0]), .cke(cke[0]), .cs_n(cs_n[0]), .ras_n(ras_n), .cas_n(cas_n),
        .we_n(we_n), .dm_tdqs(dm), .ba(ba), .addr(ma), .dq(dq), .dqs(dqs_p), .dqs_n(dqs_n), .tdqs_n(), .odt(odt[0]));
    wire clk = dut.clk;

    int errors = 0;
    function automatic void fail(input string what);
        errors++;
        if (errors <= 40) $display("FAIL at %0.3f us: %s", $realtime / 1000.0, what);
        if (errors == 40) begin                         // that's enough to go on
            $display("TB FAIL (tb_ddr3): stopped after 40 errors");
            $finish;
        end
    endfunction

    // ---- Cutting it short -----------------------------------------------------------------------------------------
    bit hurry = 0;                                      // the player's accesses come as fast as it can
    always @(negedge clk) begin
        // the memory test: the 8 longwords of a chunk whose bits 17-1 are all 0 or all 1. Turned round, the address bits
        // of each still make one of the 8, so both orders go to the same places.
        if (dut.u_main.state == 4'd5 && dut.u_main.i[17:0] == 18'd2) dut.u_main.i[17:0] = 18'h3FFFE;
        if (dut.u_main.state == 4'd1 && dut.u_main.n == 8'd8)   dut.u_main.n = 8'hF8;           // the palette
        if (dut.u_main.state == 4'd2 && dut.u_main.word_at == 20'd2048) dut.u_main.state = 4'd3;        // the pictures
        if (hurry) dut.u_bus.pause = 6'd0;
    end
    bit jump = 0;                                       // to the last line of the picture
    always @(negedge dut.clk_pix) if (!dut.rst_pix && dut.u_card.u_timing.h == 11'd20) begin
        if (jump) begin
            dut.u_card.u_timing.v = dut.u_card.u_timing.v_end - 10'd1;
            jump = 0;
        end else if (dut.u_card.u_timing.v == dut.u_card.u_timing.v_end + 10'd1) begin      // two blank lines below the picture
            dut.u_card.u_timing.v = dut.u_card.u_timing.v_last;
        end else if (dut.u_card.u_timing.v == dut.u_card.u_timing.v_sync + 10'd1) begin     // and three above it
            dut.u_card.u_timing.v = dut.u_card.u_timing.v_start - 10'd3;
        end
    end
    task automatic end_frame;                           // the vertical blank starts within two lines
        @(posedge clk) jump = 1;
        while (!dut.vblank_start) @(posedge clk);
    endtask

    // ---- What's in the chip. One of its rows holds 2 KB of the card's memory, and the next 2 KB are in the next bank. ----
    task automatic chip(input logic [23:0] at, output logic [31:0] value);
        logic [2:0]   bank;
        logic [13:0]  row;
        logic [9:0]   col;
        logic [127:0] burst;
        bank = (at / 2048) % 8;
        row  = at / 16384;
        col  = ((at % 2048) / 16) * 8;
        u_chip.memory_read(bank, row, col, burst);
        value = burst[32 * ((at / 4) % 4) +: 32];
    endtask
    function automatic logic [31:0] mix(input logic [31:0] seed);       // Marsaglia's xorshift, 13-17-5
        logic [31:0] s;
        s = seed;
        s = s ^ {s[18:0], 13'd0};
        s = s ^ {17'd0, s[31:17]};
        return s ^ {s[26:0], 5'd0};
    endfunction

    // ---- The memory test: where it has been, and what it should have written there ---------------------------------------
    logic [31:0] values [int];
    int          rounds = 0, longwords = 0, pieces = 0;
    bit          reading_q = 0;
    always @(posedge clk) begin
        if (dut.mem_wr && dut.u_bus.who == 2'd2 && dut.shown) begin
            values[{dut.mem_addr, 2'b00}] = mix({10'd0, dut.mem_addr} ^ {dut.u_main.seed[15:0], dut.u_main.seed[15:0]});
            if (dut.mem_be != 4'b1111) pieces++;
        end
        if (dut.u_main.reading && !reading_q) begin     // all written: look into the chip, once the queue is empty
            fork begin
                logic [31:0] is;
                while (!dut.u_card.writes_done) @(posedge clk);
                repeat (60) @(posedge clk);
                foreach (values[a]) begin
                    longwords++;
                    chip(a, is);
                    if (is !== values[a]) fail($sformatf("%h in the chip is %h, not %h", a, is, values[a]));
                end
                values.delete();
            end join_none
        end
        if (!dut.u_main.reading && reading_q) rounds++;
        reading_q = dut.u_main.reading;
    end

    // ---- The pace: 310 ns from one access to the next at least, and 250 ns from a read's answer ---------------------------
    int now = 0, began = -1000, answered = -1000, calm = 0, least_apart = 1000, least_after = 1000;
    always @(posedge clk) begin
        now++;
        if (dut.mem_rd || dut.mem_wr || dut.reg_re || dut.reg_we) begin
            calm = hurry ? 0 : calm + 1;                // accesses since it was last in a hurry
            if (calm > 2 && now - began < least_apart)    least_apart = now - began;
            if (calm > 2 && now - answered < least_after) least_after = now - answered;
            began = now;
        end
        if (dut.mem_valid) answered = now;
    end

    // ---- The longest times ---------------------------------------------------------------------------------------------------
    int fetch_max = 0, read_max = 0, reads = 0, read_sum = 0, read_was = 0, fetches = 0, fetch_was = 0, late = 0;
    always @(posedge clk) begin
        if (dut.u_card.fetch_time > fetch_max) fetch_max = dut.u_card.fetch_time;
        if (dut.u_card.wait_time > read_max)   read_max  = dut.u_card.wait_time;
        if (dut.u_card.wait_time == 0 && read_was > 1) begin reads++; read_sum += read_was; end
        if (dut.u_card.fetch_time == 0 && fetch_was != 0) fetches++;
        if (dut.u_card.line_late) late++;
        read_was  = dut.u_card.wait_time;
        fetch_was = dut.u_card.fetch_time;
    end
    task automatic measure;
        fetch_max = 0; read_max = 0; reads = 0; read_sum = 0; fetches = 0;
    endtask

    // ---- The picture's first four lines, where the HDMI library takes them over ---------------------------------------------------
    bit compare = 0, de_q = 0;
    int px = 0, py = 0, pixels = 0;
    function automatic logic [15:0] drawn(input int x, input int y);    // picture A in mode 6, for y from 0 to 3
        int r, g, b, bar;
        if (x == 0 || x == 1023 || y == 0) return 16'hFFFF;
        bar = x / 128;                                  // white, yellow, cyan, green, magenta, red, blue, black
        g = (bar < 4) ? 255 : 0;
        r = (bar == 0 || bar == 1 || bar == 4 || bar == 5) ? 255 : 0;
        b = (bar % 2 == 0) ? 255 : 0;
        if ((3 * x - 4 * y > -4 && 3 * x - 4 * y < 4) || (3 * (1023 - x) - 4 * y > -4 && 3 * (1023 - x) - 4 * y < 4)) begin
            r = (r + 128) % 256;  g = (g + 128) % 256;  b = (b + 128) % 256;
        end
        return {5'(r / 8), 6'(g / 4), 5'(b / 8)};
    endfunction
    function automatic logic [23:0] colour(input logic [15:0] p);
        return {p[15:11], p[15:13], p[10:5], p[10:9], p[4:0], p[4:2]};
    endfunction
    always @(negedge dut.clk_pix) begin
        if (compare) begin
            if (dut.de) begin
                if (py < 4) begin
                    if ({dut.red, dut.green, dut.blue} !== colour(drawn(px, py)))
                        fail($sformatf("column %0d, line %0d is %h, not %h", px, py, {dut.red, dut.green, dut.blue}, colour(drawn(px, py))));
                    pixels++;
                end
                px++;
            end else if (de_q) begin
                if (px != 1024) fail($sformatf("line %0d has %0d pixels", py, px));
                px = 0;
                py++;
            end
        end
        de_q = dut.de;
    end

    // ---- The test --------------------------------------------------------------------------------------------------------------------
    function automatic string row_text(input int row, input int col, input int width);
        string s;
        s = "";
        for (int i = 0; i < width; i++) s = {s, string'(dut.u_card.u_text.u_ram_text.mem[128 * row + col + i][7:0])};
        return s;
    endfunction
    task automatic send(input logic [7:0] b);           // at 2,000,000 baud
        usb_rx = 1'b0; #500;
        for (int i = 0; i < 8; i++) begin usb_rx = b[i]; #500; end
        usb_rx = 1'b1; #500;
    endtask
    realtime ready_at;
    string   us;

    initial begin
        while (dut.ddr_ready !== 1'b1) begin
            @(posedge clk100);
            if ($realtime > 500_000.0) begin fail("the DDR3 controller doesn't start"); $display("TB FAIL (tb_ddr3)"); $finish; end
        end
        ready_at = $realtime;
        $display("  %0.1f us: the controller has started", ready_at / 1000.0);

        // the memory test, with nothing else going on: each of its four orders once, two of them at the slot's speed
        hurry = 1;
        while (rounds == 0) @(posedge clk);
        hurry = 0;
        measure();
        while (rounds < 3) @(posedge clk);
        $display("  text: the longest read of the DDR3 took %0d clocks, all %0d of them %0.1f on average", read_max, reads, 1.0 * read_sum / reads);
        hurry = 1;
        while (rounds < 4) @(posedge clk);
        hurry = 0;
        $display("  %0.1f us: %0d rounds of the memory test, %0d longwords, %0d pieces", $realtime / 1000.0, rounds, longwords, pieces);
        if (dut.wrong !== 32'd0) fail($sformatf("the memory test found %0d wrong longwords", dut.wrong));
        if (pieces == 0) fail("no longword was written in pieces");

        // the report: when the DDR3 was ready, and the temperature
        @(negedge clk);
        dut.u_report.frames = 4'd15;
        end_frame();
        while (!dut.u_report.writing) @(posedge clk);
        while (dut.u_report.writing) @(posedge clk);
        us = $sformatf("%8d", int'(ready_at) / 1000);
        if (row_text(2, 19, 8) != us) fail($sformatf("the report says the DDR3 was ready after%s us, and not%s", row_text(2, 19, 8), us));
        if (row_text(2, 57, 5) != " 51 C" && row_text(2, 57, 5) != " 52 C") fail($sformatf("the report says that the FPGA has %s", row_text(2, 57, 5)));

        // screen 6, with the memory test going on
        rounds = 0;
        hurry  = 1;
        send("6");
        while (dut.screen != 3'd6 || !dut.shown) @(posedge clk);
        repeat (100) @(posedge clk);
        hurry  = 0;
        end_frame();                                    // the new screen's registers act
        #10000;
        end_frame();
        #5000;
        measure();
        compare = 1;
        while (py < 24) @(posedge clk);
        $display("  %0.1f us: 24 lines of 1024 x 768 at 16 bits per pixel, %0d pixels compared", $realtime / 1000.0, pixels);
        $display("  the longest of %0d line fetches took %0d clocks, and the longest of %0d reads %0d; they took %0.1f on average",
                 fetches, fetch_max, reads, read_max, 1.0 * read_sum / reads);
        if (fetches < 20 || reads < 100 || pixels != 4096) fail("that's too little to judge by");
        if (fetch_max > 400) fail("a line fetch took more than 4 us");
        if (read_max > 150) fail("a read took more than 1.5 us");
        if (late != 0) fail("a line came late");
        if (least_apart != 31 || least_after != 25)
            fail($sformatf("the shortest way from one access to the next was %0d clocks, and from an answer %0d", least_apart, least_after));
        while (rounds < 2) @(posedge clk);
        if (dut.wrong !== 32'd0) fail($sformatf("the memory test found %0d wrong longwords", dut.wrong));
        if (led[6:0] !== 7'b0111100) fail($sformatf("the LEDs are %b", led));
        $display("  %0.1f us: the end; %0d longwords seen in the chip", $realtime / 1000.0, longwords);

        if (errors == 0) $display("TB PASS (tb_ddr3)");
        else             $display("TB FAIL (tb_ddr3): %0d errors", errors);
        $finish;
    end

    initial begin
        #5ms;
        $display("TB FAIL (tb_ddr3): it never finished");
        $finish;
    end

endmodule
