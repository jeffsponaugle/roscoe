// tb_text_hdmi.sv - checks phase 2's text test at the HDMI pins, with the real clocks, encoders and serialisers
//
// Revision 1, 17 Dec 2026. It prints TB PASS or TB FAIL. check-video.ps1 runs it. It takes about two
// minutes, because Vivado's models of the clock generator and the serialisers are slow.
//
// The display on the pins works like tb_hdmi_test.sv's. It times its bits from the clock pair, finds the words
// by their blanking codes, and decodes them. This one also counts its own lines and columns, and compares every
// pixel it sees with text_model.sv. So what it checks is the whole way from the text in memory to the pins, with
// nothing taken from inside the design. It sees the first rows of a screen in each resolution, chosen over the
// serial port at its real speed. tb_text_test.sv checks the rest of the picture, up to the HDMI library.
//
// To save time it changes two counters in the design: it skips most blank lines, and cuts the loading of a
// screen short, as the memory holds that page already.

`timescale 1ns / 1ps

module tb_text_hdmi;
    import text_types::*;

    logic clk100 = 1'b0;
    always #5 clk100 = ~clk100;

    logic       usb_rx = 1'b1;
    wire  [7:0] led;
    wire        usb_tx, ck_p, ck_n;
    wire  [2:0] d_p, d_n;
    text_test_top dut (
        .clk100(clk100), .btn_n(1'b1), .led(led), .usb_rx(usb_rx), .usb_tx(usb_tx), .hdmi1_hpd(1'b1),
        .hdmi1_clk_p(ck_p), .hdmi1_clk_n(ck_n), .hdmi1_d_p(d_p), .hdmi1_d_n(d_n));
    text_model m ();

    int errors = 0;
    function automatic void fail(input string what);
        errors++;
        if (errors <= 40) $display("FAIL at %0.3f us: %s", $realtime / 1000.0, what);
        if (errors == 40) begin                         // that's enough to go on
            $display("TB FAIL (tb_text_hdmi): stopped after 40 errors");
            $finish;
        end
    endfunction

    // ---- What should be on the screen, and VESA's numbers for it ---------------------------------------------------
    regs_t shown = AFTER_RESET;
    real   want_mhz;
    int    want_line, want_width, want_pol;
    always_comb case (shown.mode[5:4])
        2'd1:    begin want_mhz = 40.0;   want_line = 1056; want_width = 800;  want_pol = 1; end
        2'd2:    begin want_mhz = 65.0;   want_line = 1344; want_width = 1024; want_pol = 0; end
        default: begin want_mhz = 25.175; want_line = 800;  want_width = 640;  want_pol = 0; end
    endcase

    // ---- The display ----------------------------------------------------------------------------------------------------
    function automatic bit is_blank(input logic [9:0] w);
        return w == 10'b1101010100 || w == 10'b0010101011 || w == 10'b0101010100 || w == 10'b1010101011;
    endfunction
    function automatic logic [1:0] blank_bits(input logic [9:0] w);     // vsync and hsync, on pair 0
        case (w)
            10'b1101010100: return 2'b00;
            10'b0010101011: return 2'b01;
            10'b0101010100: return 2'b10;
            default:        return 2'b11;
        endcase
    endfunction
    function automatic logic [7:0] colour(input logic [9:0] w);
        logic [7:0] q;
        q = w[9] ? ~w[7:0] : w[7:0];
        colour[0] = q[0];
        for (int i = 1; i < 8; i++) colour[i] = w[8] ? (q[i] ^ q[i-1]) : ~(q[i] ^ q[i-1]);
    endfunction

    bit          listen = 0;                            // a picture is expected
    realtime     t_ck = 0, per = 0, per_old = 0, t_bit;
    int          steady = 0;                            // clocks in a row of the same length
    logic [9:0]  w [3];
    int          codes = 0;                             // blanking codes in a row, on all three pairs
    bit          locked = 0, framed = 0;                // the words are found; vsync has ended, so lines count
    bit          got_de, got_hs, got_vs, de_q = 0, hs_q = 0, vs_q = 0;
    logic [23:0] got, want;
    int          px = 0, py = -1, since_hs = -1, lines_ok = 0, seen = 0, total = 0, lit = 0;
    real         mhz = 0.0;

    task automatic forget;
        codes = 0; locked = 0; framed = 0; de_q = 0; hs_q = 0; vs_q = 0;
        px = 0; py = -1; since_hs = -1; lines_ok = 0; seen = 0; lit = 0;
    endtask

    always @(posedge ck_p) begin
        per_old = per;
        per     = $realtime - t_ck;
        t_ck    = $realtime;
        if (per > 0.995 * per_old && per < 1.005 * per_old) steady++;
        else begin steady = 0; forget(); end
        if (listen && steady >= 4) begin
            t_bit = per / 10.0;
            mhz   = 1000.0 / per;
            #(t_bit / 2.0);                             // the middle of each bit
            for (int k = 0; k < 10; k++) begin
                for (int c = 0; c < 3; c++) begin
                    w[c][k] = d_p[c];
                    if (d_n[c] !== ~d_p[c]) fail("the two wires of a pair aren't opposite");
                end
                if (k < 9) #(t_bit);
            end
            word();
        end
    end

    task automatic word;                                // one pixel's three words, each from the clock's rise
        bit b0, b1, b2;
        b0 = is_blank(w[0]); b1 = is_blank(w[1]); b2 = is_blank(w[2]);
        if (!locked) begin
            codes = (b0 && b1 && b2) ? codes + 1 : 0;
            if (codes < 12) return;
            locked = 1;
            {vs_q, hs_q} = blank_bits(w[0]);            // a sync that's on already doesn't start here
        end
        if (b0 != b1 || b0 != b2) fail("one pair is blank while another isn't");
        got_de = !b0;
        if (b0) {got_vs, got_hs} = blank_bits(w[0]);

        // lines and columns, counted from the end of vsync
        if (b0 && vs_q == want_pol[0] && got_vs != want_pol[0]) begin framed = 1; py = -1; end
        if (since_hs >= 0) since_hs++;
        if (b0 && got_hs == want_pol[0] && hs_q != want_pol[0]) begin
            if (since_hs > 0 && since_hs != want_line) fail($sformatf("a line is %0d pixels long, not %0d", since_hs, want_line));
            else if (since_hs > 0) lines_ok++;
            since_hs = 0;
        end
        if (framed) begin
            if (got_de) begin
                if (!de_q) begin py++; px = 0; end
                got  = {colour(w[2]), colour(w[1]), colour(w[0])};
                want = m.pixel(shown, px, py, 1'b0, 1'b0);      // within the first 16 frames: nothing has blinked yet
                if (got !== want) fail($sformatf("column %0d, line %0d is %h, not %h", px, py, got, want));
                if (got != 24'd0) lit++;
                px++; seen++; total++;
            end else if (de_q && px != want_width) fail($sformatf("line %0d has %0d pixels", py, px));
        end
        de_q = got_de; hs_q = got_hs; vs_q = got_vs;
    endtask

    // ---- Skip most blank lines -----------------------------------------------------------------------------------------
    always @(negedge dut.clk_pix) if (!dut.rst_pix && dut.u_timing.h == 11'd20 && dut.u_timing.v == dut.u_timing.v_sync + 10'd1)
        dut.u_timing.v = dut.u_timing.v_start - 10'd1;

    // ---- The test ---------------------------------------------------------------------------------------------------------
    task automatic send(input logic [7:0] b);           // at 115,200 baud
        usb_rx = 1'b0; #8680.6;
        for (int i = 0; i < 8; i++) begin usb_rx = b[i]; #8680.6; end
        usb_rx = 1'b1; #8680.6;
    endtask
    task automatic see(input int lines);                // wait until that many lines have been compared
        realtime t0;
        t0 = $realtime;
        listen = 1;
        while (!(py >= lines) && $realtime - t0 < 4_000_000.0) @(posedge clk100);
        listen = 0;
        if (py < lines) fail($sformatf("only %0d lines arrived", py + 1));
        if (mhz < 0.999 * want_mhz || mhz > 1.001 * want_mhz) fail($sformatf("the HDMI clock is %0.3f MHz", mhz));
        if (lines_ok < lines) fail("too few whole lines");
        if (led[4:0] !== {2'b11, shown.mode[5:4] == 2'd2, shown.mode[5:4] == 2'd1, shown.mode[5:4] == 2'd0}) fail("LEDs 0 to 4");
        $display("  %4d pixels wide, %0.3f MHz: %0d lines, %0d pixels compared, %0d of them not black", want_width, mhz, lines, seen, lit);
    endtask
    task automatic go(input logic [7:0] s, input regs_t r);     // the command for a screen
        send("\\");
        send(s);
        while (dut.u_console.state != 4'd2) @(posedge clk100);      // LOAD
        @(negedge clk100);
        dut.u_console.n = 16'h7F80;
        while (dut.res_now != r.mode[5:4]) @(posedge clk100);
        while (!dut.stable) @(posedge clk100);
        forget();
        shown = r;
    endtask

    initial begin
        // as it comes up: 80 x 25, from the registers' reset values, with the cursor in the top left corner
        while (!dut.stable) @(posedge clk100);
        see(60);
        // 100 x 37 at 800 x 600, then 128 x 48 at 1024 x 768
        go("3", {8'h10, 8'h00, 8'd100, 8'd37, 8'd0, 8'd2, 8'd55, 8'hCE, 8'd89,  8'd4, 8'd16, 8'd0});
        see(38);
        go("4", {8'h20, 8'h00, 8'd128, 8'd48, 8'd0, 8'd0, 8'd92, 8'hCE, 8'd137, 8'd4, 8'd16, 8'd0});
        see(34);

        $display("  %0d pixels compared in all", total);
        if (errors == 0) $display("TB PASS (tb_text_hdmi)");
        else             $display("TB FAIL (tb_text_hdmi): %0d errors", errors);
        $finish;
    end

    initial begin
        #20ms;
        $display("TB FAIL (tb_text_hdmi): it never finished");
        $finish;
    end

endmodule
