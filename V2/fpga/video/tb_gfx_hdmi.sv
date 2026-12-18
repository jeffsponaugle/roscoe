// tb_gfx_hdmi.sv - checks phase 3's graphics at the HDMI pins, with the real clocks, encoders and serialisers
//
// Revision 1, 17 Dec 2026. It prints TB PASS or TB FAIL. check-video.ps1 runs it. It takes a few minutes, because
// Vivado's models of the clock generators and the serialisers are slow.
//
// The display on the pins is tb_text_hdmi.sv's: it times its bits from the clock pair, finds the words by their
// blanking codes, decodes them, and counts its own lines and columns. It compares every pixel it sees with
// card_model.sv. So what it checks is the whole way from the DDR3 controller's port to the pins. It sees the report's
// first rows, and then the first lines of five graphics screens, chosen over the serial port at its real speed.
//
// To save time it skips most blank lines. And instead of waiting until the player has drawn its pictures, it fills the
// first lines with pixels of all sorts. ddr3_standin.sv stands in for the DDR3 and its controller.

`timescale 1ns / 1ps

module tb_gfx_hdmi;
    import text_types::*;
    import card_types::*;

    logic clk100 = 1'b0;
    always #5 clk100 = ~clk100;

    logic       usb_rx = 1'b1;
    wire  [7:0] led;
    wire        usb_tx, ck_p, ck_n;
    wire  [2:0] d_p, d_n;
    wire [15:0] dq;
    wire  [1:0] dqs_p, dqs_n;
    gfx_test_top dut (
        .clk100(clk100), .btn_n(1'b1), .led(led), .usb_rx(usb_rx), .usb_tx(usb_tx), .hdmi1_hpd(1'b1),
        .hdmi1_clk_p(ck_p), .hdmi1_clk_n(ck_n), .hdmi1_d_p(d_p), .hdmi1_d_n(d_n),
        .ddr3_dq(dq), .ddr3_dqs_p(dqs_p), .ddr3_dqs_n(dqs_n), .ddr3_addr(), .ddr3_ba(), .ddr3_ras_n(), .ddr3_cas_n(),
        .ddr3_we_n(), .ddr3_reset_n(), .ddr3_ck_p(), .ddr3_ck_n(), .ddr3_cke(), .ddr3_cs_n(), .ddr3_dm(), .ddr3_odt());
    card_model m ();

    int errors = 0;
    function automatic void fail(input string what);
        errors++;
        if (errors <= 40) $display("FAIL at %0.3f us: %s", $realtime / 1000.0, what);
        if (errors == 40) begin                         // that's enough to go on
            $display("TB FAIL (tb_gfx_hdmi): stopped after 40 errors");
            $finish;
        end
    endfunction

    // ---- What should be on the screen, and VESA's numbers for it ---------------------------------------------------
    card_regs_t shown = CARD_AFTER_RESET;
    real   want_mhz;
    int    want_line, want_width, want_pol;
    always_comb case (shown.t.mode[5:4])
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

    // ---- Skip most blank lines, but not the two in which the first lines are fetched. A frame that the display doesn't
    // watch, or no longer, ends at its next line. ----------------------------------------------------------------------------
    wire [9:0] v       = dut.u_card.u_timing.v;
    wire [9:0] v_start = dut.u_card.u_timing.v_start;
    wire [9:0] v_end   = dut.u_card.u_timing.v_end;
    always @(negedge dut.clk_pix) if (!dut.rst_pix && dut.u_card.u_timing.h == 11'd20) begin
        if (v == dut.u_card.u_timing.v_sync + 10'd1)                                          dut.u_card.u_timing.v = v_start - 10'd3;
        else if (v == v_end + 10'd1)                                                          dut.u_card.u_timing.v = dut.u_card.u_timing.v_last;
        else if (!(listen && framed) && v > v_start && v < v_end - 10'd1)                     dut.u_card.u_timing.v = v_end - 10'd1;
    end

    // ---- The test ---------------------------------------------------------------------------------------------------------
    localparam int LINES = 24;                          // of each screen
    task automatic send(input logic [7:0] b);           // at 2,000,000 baud
        usb_rx = 1'b0; #500;
        for (int i = 0; i < 8; i++) begin usb_rx = b[i]; #500; end
        usb_rx = 1'b1; #500;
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
        if (led[6:0] !== {4'b0111, shown.t.mode[5:4] == 2'd2, shown.t.mode[5:4] == 2'd1, shown.t.mode[5:4] == 2'd0}) fail("LEDs 0 to 6");
        $display("  %4d pixels wide, %0d bits, %0.3f MHz: %0d lines, %0d pixels compared, %0d of them not black", want_width,
                 8 * shown.t.mode[1:0], mhz, lines, seen, lit);
    endtask
    logic [31:0] l;
    task automatic go(input int s, input logic [7:0] mode);
        send("0" + s);
        while (dut.u_main.state != 4'd2) @(posedge dut.clk);            // it's about to draw
        @(negedge dut.clk);
        dut.u_main.state = 4'd3;                                        // it needn't: show the screen
        for (int y = 0; y < LINES + 4; y++) for (int x = 0; x < 2048; x += 4) begin
            l = (y % 4 == 0) ? {4{8'(x / 4 + y)}} : $urandom;           // all 256 values in turn, or anything
            m.gfx[(2048 * y + x) / 4] = l;
            dut.u_ddr3.mem[dut.u_ddr3.place(dut.u_card.u_mem.place((2048 * y + x) / 16))][32 * ((x / 4) % 4) +: 32] = l;
        end
        while (!(dut.shown && dut.stable && dut.res_now == mode[5:4])) @(posedge clk100);
        while (!dut.u_card.graphics || dut.u_card.deep != mode[1] || dut.u_card.blank) @(posedge clk100);
        forget();
        shown        = CARD_AFTER_RESET;
        shown.t.mode = mode;
    endtask

    initial begin
        #1 $readmemh("gfx_page.hex", m.t.text);         // after the model has read the page of phase 2
        while (dut.stable !== 1'b1) @(posedge clk100);
        while (dut.ddr_ready !== 1'b1) @(posedge clk100);
        see(60);                                        // the report: its first row begins at line 40
        go(6, 8'h22);  see(LINES);
        go(5, 8'h21);  see(LINES);
        go(4, 8'h12);  see(LINES);
        go(1, 8'h01);  see(LINES);
        go(2, 8'h02);  see(LINES);

        $display("  %0d pixels compared in all", total);
        errors += dut.u_ddr3.errors;
        if (errors == 0) $display("TB PASS (tb_gfx_hdmi)");
        else             $display("TB FAIL (tb_gfx_hdmi): %0d errors", errors);
        $finish;
    end

    initial begin
        #40ms;
        $display("TB FAIL (tb_gfx_hdmi): it never finished");
        $finish;
    end

endmodule
