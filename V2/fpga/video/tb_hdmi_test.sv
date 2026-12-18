// tb_hdmi_test.sv - checks all of phase 1, from the button and the serial line to the HDMI pins
//
// Revision 1, 17 Dec 2026. It prints TB PASS or TB FAIL. check-video.ps1 runs it. It takes about three minutes,
// because Vivado's models of the clock generator and the serialisers are slow.
//
// A model of a display sits on the HDMI pins. It knows nothing of the design: it times its bits from the clock
// pair, finds the words in the three data pairs by their blanking codes, and decodes them. Then:
//   * every word is compared with what testcard.v put out, colours and syncs;
//   * the pixel clock, the length of a line, its visible part and the sync polarity are compared with VESA's
//     table for the resolution that should be on;
//   * the two wires of every pair have to be opposite, and every word has to start where the clock rises.
// The test lets it go round all three resolutions, then uses the button (which bounces) and the serial port.
//
// To save time it skips most blank lines, and moves from band to band of the picture after every line, by
// changing two counters in the design. tb_testcard.v checks whole frames.

`timescale 1ns / 1ps

module tb_hdmi_test;

    logic clk100 = 1'b0;
    always #5 clk100 = ~clk100;

    logic       btn_n = 1'b1, usb_rx = 1'b1, hpd = 1'b0;
    wire  [7:0] led;
    wire        usb_tx, ck_p, ck_n;
    wire  [2:0] d_p, d_n;
    hdmi_test_top #(.ROUND_BITS(16), .DEBOUNCE_BITS(10)) dut (   // 0.66 ms in each resolution; 10 us of debounce
        .clk100(clk100), .btn_n(btn_n), .led(led), .usb_rx(usb_rx), .usb_tx(usb_tx), .hdmi1_hpd(hpd),
        .hdmi1_clk_p(ck_p), .hdmi1_clk_n(ck_n), .hdmi1_d_p(d_p), .hdmi1_d_n(d_n));

    int errors = 0;
    function void fail(input string what);
        errors++;
        if (errors <= 40) $display("FAIL at %0.3f us: %s", $realtime / 1000.0, what);
    endfunction

    // ---- VESA's table, for the resolution that's on ------------------------------------------------------------
    int      want_res = 0;                              // the test checks that this is the one it should be
    always @(dut.res_now) want_res = dut.res_now;
    real     want_mhz;
    int      want_line, want_width, want_pol;
    always_comb case (want_res)
        1:       begin want_mhz = 40.0;   want_line = 1056; want_width = 800;  want_pol = 1; end
        2:       begin want_mhz = 65.0;   want_line = 1344; want_width = 1024; want_pol = 0; end
        default: begin want_mhz = 25.175; want_line = 800;  want_width = 640;  want_pol = 0; end
    endcase

    // ---- What was sent: testcard.v's output, the last 64 pixels -------------------------------------------------
    logic [26:0] sent [64];
    int          n_sent = 0, n_vs = -1;                 // pixels since the reset; the one where vsync first ended
    logic        sent_vs_q = 1'b0;
    always @(posedge dut.clk_pix) begin
        if (dut.rst_pix) begin
            n_sent = 0; n_vs = -1; sent_vs_q = 1'b0;
        end else begin
            sent[n_sent % 64] = {dut.pic_de, dut.pic_vsync, dut.pic_hsync, dut.red, dut.green, dut.blue};
            if (n_vs < 0 && sent_vs_q && dut.pic_vsync != want_pol[0]) n_vs = n_sent;
            if (n_sent > 8) sent_vs_q = (dut.pic_vsync == want_pol[0]);
            n_sent++;
        end
    end

    // ---- The display ----------------------------------------------------------------------------------------------
    function automatic bit is_blank(input logic [9:0] w);
        return w == 10'b1101010100 || w == 10'b0010101011 || w == 10'b0101010100 || w == 10'b1010101011;
    endfunction
    function automatic logic [1:0] blank_bits(input logic [9:0] w);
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

    realtime     t_ck = 0, per = 0, per_old = 0, t_bit;
    int          steady = 0;                            // clocks in a row of the same length
    logic [19:0] win [3];                               // the last 20 bits of each pair, the oldest in bit 0
    logic [9:0]  fresh [3];
    int          hits [3][10];                          // blanking codes in a row, for each place a word may start
    int          place [3];                             // where the words start; -1 until it's known
    logic [9:0]  w [3];
    bit          blank0, blank1, blank2, got_de, got_hs, got_vs;
    logic [23:0] got_rgb;
    logic [26:0] was;

    int  n_got = 0, m_vs = -1, latency = -1, first_latency = -1;
    bit  vs_q = 0, vs_known = 0, hs_q = 0, de_q = 0;
    int  since_hs = -1, de_len = 0, seen_line = 0, seen_width = 0, seen_pol = -1, lines_ok = 0;
    real seen_mhz = 0.0;
    int  compared = 0, visible = 0, compared_total = 0, visible_total = 0;
    bit [255:0] levels [3];                             // which levels came through on each colour

    task automatic unlock;
        for (int c = 0; c < 3; c++) begin
            place[c] = -1;
            for (int o = 0; o < 10; o++) hits[c][o] = 0;
        end
        n_got = 0; m_vs = -1; latency = -1; vs_known = 0; since_hs = -1; de_len = 0; de_q = 0; hs_q = 0;
        seen_line = 0; seen_width = 0; seen_pol = -1; lines_ok = 0; compared = 0; visible = 0;
    endtask

    initial begin
        unlock();
        forever begin                                   // the clock has stopped: forget everything
            #100;
            if (steady > 0 && $realtime - t_ck > 200.0) begin
                steady = 0;
                per    = 0;
                unlock();
            end
        end
    end

    always @(posedge ck_p) begin
        per_old = per;
        per     = $realtime - t_ck;
        t_ck    = $realtime;
        if (per > 0.995 * per_old && per < 1.005 * per_old) steady++;
        else begin
            steady = 0;
            unlock();
        end
        if (steady >= 4) begin
            t_bit    = per / 10.0;
            seen_mhz = 1000.0 / per;
            #(t_bit / 2.0);                             // the middle of each bit
            for (int k = 0; k < 10; k++) begin
                for (int c = 0; c < 3; c++) begin
                    fresh[c][k] = d_p[c];
                    if (d_n[c] !== ~d_p[c]) fail("the two wires of a pair aren't opposite");
                end
                if (ck_n !== ~ck_p) fail("the two wires of the clock pair aren't opposite");
                if (k < 9) #(t_bit);
            end
            word();
        end
    end

    task automatic word;
        // When a change begins, clk_pix stops, and for 640 ns the serialisers send their last word again and
        // again. Then the reset silences them. A display can't use any of that, so it isn't compared.
        if (!dut.stable) return;
        for (int c = 0; c < 3; c++) begin
            win[c] = {fresh[c], win[c][19:10]};
            for (int o = 0; o < 10; o++) begin
                hits[c][o] = is_blank(win[c][o +: 10]) ? hits[c][o] + 1 : 0;
                if (place[c] < 0 && hits[c][o] == 12) begin
                    place[c] = o;                       // a display copes with any place, but 0 is what's meant
                    if (o != 0) fail($sformatf("pair %0d's words start %0d bits after the clock rises", c, o));
                end
            end
        end
        if (place[0] < 0 || place[1] < 0 || place[2] < 0) return;
        for (int c = 0; c < 3; c++) w[c] = win[c][place[c] +: 10];
        blank0 = is_blank(w[0]); blank1 = is_blank(w[1]); blank2 = is_blank(w[2]);
        if (blank0 != blank1 || blank0 != blank2) fail("one pair is blank while another isn't");
        got_de  = !blank0;
        got_rgb = got_de ? {colour(w[2]), colour(w[1]), colour(w[0])} : 24'd0;
        if (!got_de) begin
            {got_vs, got_hs} = blank_bits(w[0]);
            if (blank1 && blank_bits(w[1]) != 2'b00) fail("pair 1's control bits aren't 0");
            if (blank2 && blank_bits(w[2]) != 2'b00) fail("pair 2's control bits aren't 0");
        end

        // the display's own measurements, in pixels
        if (got_de && !de_q) begin
            seen_pol = got_hs ? 0 : 1;                  // hsync rests at the other level
            de_len = 0;
        end
        if (got_de) de_len++;
        if (!got_de && de_q) seen_width = de_len;
        if (since_hs >= 0) since_hs++;
        if (!got_de && got_hs == want_pol[0] && hs_q != want_pol[0] && n_got > 0) begin
            if (since_hs > 0) begin
                seen_line = since_hs;
                if (seen_line != want_line) fail($sformatf("a line is %0d pixels long, not %0d", seen_line, want_line));
                else lines_ok++;
            end
            since_hs = 0;
        end
        hs_q = got_hs; de_q = got_de;

        // the same pixel as the design sent: the first end of vsync shows how many pixels the way out takes
        if (m_vs < 0 && vs_known && vs_q == want_pol[0] && got_vs != want_pol[0]) begin
            m_vs = n_got;
            latency = n_sent - n_vs;
            if (n_vs < 0 || latency < 1 || latency > 40) fail($sformatf("the way out takes %0d pixels", latency));
            if (first_latency < 0) first_latency = latency;
        end
        vs_q = got_vs; vs_known = 1;
        if (m_vs >= 0 && n_vs >= 0) begin
            was = sent[(n_vs + n_got - m_vs) % 64];
            if ({got_de, got_de ? was[25:24] : {got_vs, got_hs}, got_rgb} !== {was[26:24], was[26] ? was[23:0] : 24'd0})
                fail($sformatf("pixel %0d: got DE %b, syncs %b%b, colour %h; sent %b, %b, %h", n_got, got_de, got_vs, got_hs, got_rgb, was[26], was[25:24], was[23:0]));
            compared++; compared_total++;
            if (got_de) begin
                visible++; visible_total++;
                levels[0][got_rgb[7:0]] = 1; levels[1][got_rgb[15:8]] = 1; levels[2][got_rgb[23:16]] = 1;
            end
        end
        n_got++;
    endtask

    // ---- Skip blank lines, and show another band of the picture on every line ----------------------------------------
    // Both counters are only touched in the middle of a blank stretch.
    bit hurry = 1;
    int shown = 0;                                      // visible lines since the reset
    always @(posedge dut.rst_pix) shown = 0;
    always @(negedge dut.clk_pix) if (hurry && !dut.rst_pix) begin
        if (dut.u_timing.h == 11'd20 && dut.u_timing.v == dut.u_timing.v_sync + 10'd1) dut.u_timing.v = dut.u_timing.v_start - 10'd1;
        if (dut.u_timing.h == 11'd20 && dut.u_timing.v > dut.u_timing.v_start && dut.u_timing.v < dut.u_timing.v_end) begin
            shown++;
            if (shown >= 2) begin
                dut.u_testcard.band   = 3 + (shown - 2) % 5;
                dut.u_testcard.band_y = 7'd20;
            end
        end
    end

    // ---- The test -----------------------------------------------------------------------------------------------------
    task automatic see(input int r, input int lines);   // wait for resolution r and that many good visible lines
        realtime t0;
        t0 = $realtime;
        while (!(dut.stable && dut.res_now == r) && $realtime - t0 < 900_000.0) @(posedge clk100);
        if (!(dut.stable && dut.res_now == r)) begin fail($sformatf("resolution %0d never came", r)); return; end
        while ((visible < lines * want_width || lines_ok < lines || de_q) && $realtime - t0 < 1_800_000.0) @(posedge clk100);
        if (visible < lines * want_width) fail($sformatf("only %0d visible pixels arrived", visible));
        if (seen_mhz < 0.999 * want_mhz || seen_mhz > 1.001 * want_mhz) fail($sformatf("the HDMI clock is %0.3f MHz", seen_mhz));
        if (seen_width != want_width) fail($sformatf("the visible part is %0d pixels wide", seen_width));
        if (seen_pol != want_pol) fail("hsync has the wrong polarity");
        if (lines_ok < lines) fail("too few whole lines");
        if (latency != first_latency) fail($sformatf("the way out takes %0d pixels, and took %0d before", latency, first_latency));
        if (led[2:0] !== (3'b001 << r)) fail("LEDs 0-2 don't show the resolution");
        if (led[3] !== 1'b1) fail("LED 3 is off");
        $display("  %4d pixels wide, %0.3f MHz: %0d pixels compared, %0d of them visible", seen_width, seen_mhz, compared, visible);
    endtask

    task automatic stays(input int r, input realtime t);
        realtime t0;
        t0 = $realtime;
        while ($realtime - t0 < t) begin
            @(posedge clk100);
            if (dut.res != r) begin fail($sformatf("it left resolution %0d", r)); break; end
        end
    endtask

    task automatic send(input byte b, input real bit_ns = 8680.6, input bit stop = 1'b1);
        usb_rx = 1'b0; #(bit_ns);
        for (int i = 0; i < 8; i++) begin usb_rx = b[i]; #(bit_ns); end
        usb_rx = stop; #(bit_ns);
        usb_rx = 1'b1; #(bit_ns);
    endtask

    always @(usb_rx) begin #1; if (usb_tx !== usb_rx) fail("the serial port doesn't echo"); end

    int taken = 0;                                      // bytes the serial port took, whether they mean anything or not
    always @(posedge dut.clk) if (dut.key_valid) taken++;

    initial begin
        for (int c = 0; c < 3; c++) levels[c] = '0;
        // by itself: all three, and round to the first
        #1000;
        if (led[5] !== 1'b1) fail("LED 5 is off while it goes round");
        see(0, 7); see(1, 7); see(2, 12);
        if (&levels[0] !== 1'b1 || &levels[1] !== 1'b1 || &levels[2] !== 1'b1) fail("not all 256 levels of each colour came through");
        see(0, 1);

        // the button: it bounces both ways, and counts once
        repeat (5) begin btn_n = 1'b0; #700; btn_n = 1'b1; #1100; end
        btn_n = 1'b0;
        #40000;
        if (dut.res != 1) fail("the button didn't go to the next resolution");
        if (led[5] !== 1'b0) fail("LED 5 is on after the button");
        if (led[6] !== 1'b1) fail("LED 6 is off while the button is down");
        repeat (5) begin btn_n = 1'b1; #900; btn_n = 1'b0; #600; end
        btn_n = 1'b1;
        see(1, 2);
        if (led[6] !== 1'b0) fail("LED 6 is on after the button came up");
        stays(1, 750_000.0);                            // longer than a round's 0.66 ms

        // the serial port, at its real speed
        send("3"); see(2, 2);
        send("1"); see(0, 1);

        // LED 7 changes every 32 frames. This puts the count at 31, and plays only the end of the next frame.
        if (led[7] !== 1'b0) fail("LED 7 is on too soon");
        @(negedge dut.clk_pix);
        dut.frames = 6'd31;
        while (dut.u_timing.h != 11'd20) @(negedge dut.clk_pix);
        dut.u_timing.v = dut.u_timing.v_end - 10'd1;
        #40000;                                         // a line takes 32 us
        if (led[7] !== 1'b1) fail("LED 7 didn't change after 32 frames");

        send("2", 8680.6 * 1.02); if (dut.res != 1) fail("a byte 2 % slow wasn't understood");
        send("3", 8680.6 * 0.98); if (dut.res != 2) fail("a byte 2 % fast wasn't understood");
        send("1", 8680.6, 1'b0);
        #100000;
        if (taken != 4 || dut.res != 2) fail("a byte with a bad stop bit was taken");
        send("x");
        if (taken != 5) fail("x wasn't received");
        if (dut.res != 2) fail("x did something");
        usb_rx = 1'b0; #300; usb_rx = 1'b1; #100000;
        if (taken != 5) fail("a spike on the serial line was taken for a byte");
        see(2, 2);
        send("a");
        if (led[5] !== 1'b1) fail("LED 5 is off after a");
        stays(2, 300_000.0);
        see(0, 1);

        // the display's plug
        if (led[4] !== 1'b0) fail("LED 4 is on without a display");
        hpd = 1'b1; #200;
        if (led[4] !== 1'b1) fail("LED 4 is off with a display");

        $display("  %0d pixels compared in all, %0d of them visible; they take %0d pixel clocks to come out", compared_total, visible_total, first_latency);
        if (errors == 0) $display("TB PASS (tb_hdmi_test)");
        else             $display("TB FAIL (tb_hdmi_test): %0d errors", errors);
        $finish;
    end

    initial begin
        #12_000_000;
        $display("TB FAIL (tb_hdmi_test): it never finished");
        $finish;
    end

endmodule
