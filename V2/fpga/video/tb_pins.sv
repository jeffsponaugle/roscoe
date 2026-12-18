// tb_pins.sv - phase 4: the bench for pin_test_top.v, the Br's pin test
//
// Revision 1, 17 Dec 2026. The Pt's 92 pins under it, each with the pull-down its XDC gives it, and nothing else on
// them. First the Br is clean: the report must say so, and every pin must toggle at its own frequency. Then faults of
// every kind go in, and a key over the serial port tests again: the report must name them, those pins must stay
// still, and the others must toggle. Then the faults come out, and the button tests again.
// Ends with "TB PASS" or "TB FAIL".

`timescale 1ns / 1ps

module tb_pins;

    reg clk100 = 1'b0;
    always #5 clk100 = ~clk100;
    reg  btn_n = 1'b1, usb_rx = 1'b1;
    wire usb_tx;
    wire [7:0]  led;
    wire [91:0] pin;
    integer errors = 0;

    pin_test_top #(.CLKS_PER_BIT(50), .SETTLE(200), .QUIET(2000), .DEBOUNCE_BITS(4), .BLINK_BITS(8)) dut (
        .clk100(clk100), .btn_n(btn_n), .usb_rx(usb_rx), .usb_tx(usb_tx), .led(led), .pin(pin));

    // ---- The board: pull-downs, and the faults -----------------------------------------------------------------------------
    genvar g;
    generate for (g = 0; g < 92; g = g + 1) begin : g_pd
        pulldown (pin[g]);
    end endgenerate

    reg faults = 1'b0;
    localparam integer J1A = 4, J1B = 5;        // A9 and A10, side by side
    localparam integer J2A = 51, J2B = 52;      // A78 and B3, on two connectors
    localparam integer HI = 72;                 // B33, on a supply
    localparam integer LO = 87;                 // L3, on ground
    tranif1 (pin[J1A], pin[J1B], faults);
    tranif1 (pin[J2A], pin[J2B], faults);
    assign pin[HI] = faults ? 1'b1 : 1'bz;
    assign (supply0, highz1) pin[LO] = faults ? 1'b0 : 1'bz;
    function automatic bit faulty(input integer p);
        return p == J1A || p == J1B || p == J2A || p == J2B || p == HI || p == LO;
    endfunction

    // Two drivers fighting show up as X. xsim also shows a joined pair as X for no time at all while its driver changes,
    // so an X has to last half a nanosecond to count.
    always @(pin) if ($time > 0 && $isunknown(pin)) begin
        #0.5;
        if ($isunknown(pin)) begin
            errors = errors + 1;
            if (errors < 20) $display("ERROR at %0t: a pin is X: %b", $time, pin);
        end
    end
    // Two pins that fight go on fighting to the end, and xsim can run out of memory on it: stop once it's plain.
    always @(errors) if (errors >= 50) begin
        $display("TB FAIL: %0d errors, and it stopped there", errors);
        $finish;
    end

    // ---- What each pin should do ---------------------------------------------------------------------------------------------
    function automatic integer khz(input integer p);
        if (p < 52)      return 3 + 6 * (p / 4) + p % 4;
        else if (p < 84) return 103 + 6 * ((p - 52) / 4) + (p - 52) % 4;
        else             return 200 + p - 84;
    endfunction
    function automatic string label(input integer p);
        if (p < 52)      return $sformatf("A%0d", 3 + 6 * (p / 4) + p % 4);
        else if (p < 84) return $sformatf("B%0d", 3 + 6 * ((p - 52) / 4) + (p - 52) % 4);
        else             return $sformatf("L%0d", p - 84);
    endfunction

    integer edges [0:91];
    real    first_t [0:91], last_t [0:91];
    reg     counting = 1'b0;
    generate for (g = 0; g < 92; g = g + 1) begin : g_count
        always @(posedge pin[g]) if (counting) begin
            if (edges[g] == 0) first_t[g] = $realtime;
            last_t[g] = $realtime;
            edges[g] = edges[g] + 1;
        end
    end endgenerate

    task automatic check_toggles(input bit with_faults);
        real f;
        integer n;
        for (int p = 0; p < 92; p++) edges[p] = 0;
        counting = 1'b1;
        #2_000_000;
        counting = 1'b0;
        n = 0;
        for (int p = 0; p < 92; p++) begin
            if (with_faults && faulty(p)) begin
                if (edges[p] != 0) begin
                    errors = errors + 1;
                    $display("ERROR: %s has a fault, but toggles", label(p));
                end
            end else if (edges[p] < 3) begin
                errors = errors + 1;
                $display("ERROR: %s doesn't toggle (%0d rising edges in 2 ms)", label(p), edges[p]);
            end else begin
                f = (edges[p] - 1) / (last_t[p] - first_t[p]) * 1.0e6;     // kHz, from ns
                if (f < khz(p) * 0.999 || f > khz(p) * 1.001) begin
                    errors = errors + 1;
                    $display("ERROR: %s toggles at %.3f kHz, not %0d", label(p), f, khz(p));
                end else n = n + 1;
            end
        end
        $display("%0t: %0d pins toggle, each at its own frequency", $time, n);
    endtask

    // ---- The serial port, at 2,000,000 baud -------------------------------------------------------------------------------------
    string lines [$];
    string cur = "";
    initial begin
        reg [7:0] c;
        forever begin
            @(negedge usb_tx);
            #750;
            for (int b = 0; b < 8; b++) begin
                c[b] = usb_tx;
                #500;
            end
            if (usb_tx !== 1'b1) begin
                errors = errors + 1;
                $display("ERROR at %0t: a bad stop bit", $time);
            end
            if (c == 8'h0A) begin
                lines.push_back(cur);
                cur = "";
            end else if (c != 8'h0D) cur = $sformatf("%s%c", cur, c);
        end
    end
    task automatic send_key(input [7:0] b);
        usb_rx = 1'b0;
        #500;
        for (int k = 0; k < 8; k++) begin
            usb_rx = b[k];
            #500;
        end
        usb_rx = 1'b1;
        #500;
    endtask
    task automatic expect_report(input string want [$]);
        int t;
        t = 0;
        while (lines.size() < want.size() && t < 3000) begin
            #1000;
            t++;
        end
        #20_000;                                // and nothing more
        if (lines.size() != want.size()) begin
            errors = errors + 1;
            $display("ERROR: the report has %0d lines, not %0d", lines.size(), want.size());
        end
        for (int i = 0; i < lines.size(); i++) begin
            if (i < want.size() && lines[i] == want[i]) $display("  report: %s", lines[i]);
            else begin
                errors = errors + 1;
                if (i < want.size()) $display("ERROR: report line %0d is \"%s\", not \"%s\"", i, lines[i], want[i]);
                else                 $display("ERROR: report line %0d is \"%s\", one too many", i, lines[i]);
            end
        end
        lines.delete();
    endtask
    task automatic expect_leds(input [7:0] want, input string what);
        if ((led & 8'h7F) !== want) begin
            errors = errors + 1;
            $display("ERROR: %s: LEDs 0-6 are %b, not %b", what, led[6:0], want[6:0]);
        end
    endtask

    // ---- The test -------------------------------------------------------------------------------------------------------------------
    string clean [$], broken [$];
    initial begin
        clean = '{"Roscoe video card, pin test: the Pt's 92 pins on the Br",
                  "PINS OK. All 92 toggle now:",
                  "  a hole marked n on J7-J10 gives n kHz, on J11-J14 n + 100 kHz,",
                  "  and Ln on J17-J20 200 + n kHz. A key or the button tests again.",
                  ""};
        broken = '{"Roscoe video card, pin test: the Pt's 92 pins on the Br",
                   "  B33 is high with nothing driving it",
                   "  A9 and A10 are joined",
                   "  A78 and B3 are joined",
                   "  L3 doesn't go high",
                   "Problems found: 4. The other pins toggle now:",
                   "  a hole marked n on J7-J10 gives n kHz, on J11-J14 n + 100 kHz,",
                   "  and Ln on J17-J20 200 + n kHz. A key or the button tests again.",
                   ""};

        $display("---- A clean Br");
        expect_report(clean);
        expect_leds(8'b0010_0000, "clean");
        check_toggles(1'b0);

        $display("---- Two pairs joined, a pin on a supply, one on ground; a key tests again");
        send_key("r");
        #200;
        faults = 1'b1;                          // while no pin is driven
        expect_report(broken);
        expect_leds(8'b0100_0100, "with faults");
        check_toggles(1'b1);

        $display("---- The faults out; the button tests again");
        faults = 1'b0;
        btn_n = 1'b0;
        #2000;
        btn_n = 1'b1;
        expect_report(clean);
        expect_leds(8'b0010_0000, "clean again");
        check_toggles(1'b0);

        if (errors == 0) $display("TB PASS");
        else             $display("TB FAIL: %0d errors", errors);
        $finish;
    end

    initial begin
        #30_000_000;
        $display("ERROR: the bench took too long");
        $display("TB FAIL: timeout");
        $finish;
    end

endmodule
