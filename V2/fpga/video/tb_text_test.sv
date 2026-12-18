// tb_text_test.sv - checks phase 2's text test: the button and the keyboard at one end, the picture at the other
//
// Revision 1, 17 Dec 2026. It prints TB PASS or TB FAIL. check-video.ps1 runs it.
//
// A model of the console, written from the list at the top of text_console.v, works out what each key should do
// to the text, the status line and the registers. After every key all three are compared, in full. Then whole
// frames are compared with text_model.sv, where the HDMI library takes the picture over.
//
// To be quick, this bench has a simple stand-in for pixclk.v, and an empty one for the HDMI library.
// tb_text_hdmi.sv has the real ones. Frames that aren't compared are cut short, and the slow timers are set
// to just before their end. The serial port runs at 5 Mb/s.

`timescale 1ns / 1ps

module tb_text_test;
    import text_types::*;

    logic clk100 = 1'b0;
    always #5 clk100 = ~clk100;

    localparam int BIT = 20;                            // clocks for one bit of the serial port
    logic       btn_n = 1'b1, usb_rx = 1'b1, hpd = 1'b0;
    wire  [7:0] led;
    wire        usb_tx, ck_p, ck_n;
    wire  [2:0] d_p, d_n;
    text_test_top #(.DEBOUNCE_BITS(10), .CLKS_PER_BIT(BIT)) dut (
        .clk100(clk100), .btn_n(btn_n), .led(led), .usb_rx(usb_rx), .usb_tx(usb_tx), .hdmi1_hpd(hpd),
        .hdmi1_clk_p(ck_p), .hdmi1_clk_n(ck_n), .hdmi1_d_p(d_p), .hdmi1_d_n(d_n));
    text_model m ();

    int errors = 0;
    function automatic void fail(input string what);
        errors++;
        if (errors <= 40) $display("FAIL at %0.3f us: %s", $realtime / 1000.0, what);
        if (errors == 40) begin                         // that's enough to go on
            $display("TB FAIL (tb_text_test): stopped after 40 errors");
            $finish;
        end
    endfunction

    // ---- What the console should do ---------------------------------------------------------------------------
    logic [31:0] page [0:32767];
    initial $readmemh("text_page.hex", page);

    int    c_scene = 0, c_top = 0, c_back = 0, c_row = 0, c_col = 0, c_scol = 0, c_shape = 0;
    int    c_seconds = 0;                               // on the clock
    bit    c_status = 0, c_in = 0, c_blank = 0, c_cycle = 0, c_scroll = 0, c_esc = 0, c_cr = 0;
    regs_t want = AFTER_RESET;

    function automatic int cols(); return (c_scene == 3) ? 100 : (c_scene == 4) ? 128 : 80; endfunction
    function automatic bit full(); return c_scene >= 2 && c_scene <= 5; endfunction
    function automatic int rows();
        int r;
        case (c_scene)
            2: r = 30;  3: r = 37;  4: r = 48;  5: r = 60;  default: r = 25;
        endcase
        return (full() && c_status) ? r - 1 : r;
    endfunction
    function automatic int first(input int s);
        case (s)
            2: return 25;  3: return 55;  4: return 92;  5: return 140;  6: return 200;  default: return 0;
        endcase
    endfunction
    function automatic logic [31:0] empty(); return (c_scene == 5) ? 32'h1C01B620 : 32'h0001B620; endfunction
    function automatic logic [7:0] shape(input int n);
        case (n)
            0: return 8'hCE;  1: return 8'h8E;  2: return 8'hC8;  3: return 8'hC0;  4: return 8'h80;  default: return 8'h00;
        endcase
    endfunction

    function automatic void set_regs();                 // the console writes them all, every time
        want.mode   = {c_blank, 7'd0};
        want.mode[5:4] = (c_scene == 3) ? 2'd1 : (c_scene == 4) ? 2'd2 : 2'd0;
        want.border = (c_scene == 1 || c_scene >= 6) ? 8'h01 : 8'h00;
        want.cols   = cols();
        want.rows   = rows();
        want.left   = 0;
        want.top    = (c_scene == 3) ? 2 : full() ? 0 : c_status ? 16 : 20;
        want.first  = (c_top - c_back + 512) % 256;
        want.shape  = shape(c_shape);
        want.shape[5] = c_in;
        want.crow   = c_in ? 0 : c_row;
        want.ccol   = c_in ? c_scol : c_col;
        want.height = (c_scene == 5) ? 8 : 16;
        want.status = c_status;
    endfunction
    function automatic void show();                     // the cursor's row stays on the screen
        if ((c_row - c_top + 256) % 256 >= rows()) c_top = (c_row - rows() + 1 + 256) % 256;
        set_regs();
    endfunction
    function automatic void set_clock();
        string s;
        s = $sformatf("%02d:%02d:%02d", (c_seconds / 3600) % 100, (c_seconds / 60) % 60, c_seconds % 60);
        for (int i = 0; i < 8; i++) m.status[70 + i][7:0] = s[i];
    endfunction
    function automatic void load(input int s);
        for (int i = 0; i < 32768; i++) m.text[i] = page[i];
        for (int i = 0; i < 128; i++) m.status[i] = page[(248 + s) * 128 + i];
        c_scene  = s;
        c_status = (s == 1 || s == 7);
        c_top    = first(s);
        c_back   = 0;
        c_row    = first(s) + rows() - 3;
        c_col    = 4;
        c_scol   = 54;
        c_shape  = 0;
        c_in     = 0;
        c_blank  = 0;
        c_cycle  = (s == 1);
        c_scroll = (s == 7);
        set_clock();
        if (s == 0) want = AFTER_RESET;
        else        set_regs();
    endfunction
    function automatic void typing();                   // back to where the cursor is
        if (!c_in) begin c_back = 0; c_scroll = 0; end
    endfunction
    function automatic void new_line();
        typing();
        if (c_in) begin
            c_scol = 54;
            for (int i = 54; i <= 68; i++) m.status[i][7:0] = " ";
        end else begin
            c_row = (c_row + 1) % 256;
            c_col = 4;
            if ((c_row - c_top + 256) % 256 >= rows())
                for (int i = 0; i < 128; i++) m.text[c_row * 128 + i] = empty();
        end
        show();
    endfunction
    function automatic void put(input logic [7:0] b);
        typing();
        if (c_in) begin
            m.status[c_scol][7:0] = b;
            if (c_scol < 68) c_scol++;
            show();
        end else begin
            m.text[c_row * 128 + c_col][7:0] = b;
            if (c_col == cols() - 5) new_line();
            else begin c_col++; show(); end
        end
    endfunction
    function automatic void key(input logic [7:0] b);
        bit esc, cr;
        esc = c_esc;  cr = c_cr;
        c_esc = 0;    c_cr = 0;
        if (esc) case (b)
            "0", "1", "2", "3", "4", "5", "6", "7": load(b - "0");
            "c", "C": begin c_cycle = 0; c_shape = (c_shape + 1) % 6; set_regs(); end
            "s", "S": begin c_status = !c_status; c_in = 0; show(); end
            "p", "P": begin c_in = !c_in; c_status = 1; show(); end
            "f", "F": for (int i = 0; i < 32768; i++) m.text[i][28:26] = m.text[i][28:26] + 1;
            "u", "U": begin c_scroll = 0; c_back = (c_back + 1) % 256; set_regs(); end
            "d", "D": begin c_scroll = 0; c_back = (c_back + 255) % 256; set_regs(); end
            "a", "A": c_scroll = !c_scroll;
            "b", "B": begin c_blank = !c_blank; set_regs(); end
            "e", "E": begin
                c_scroll = 0; c_in = 0; c_back = 0;
                c_row = c_top; c_col = 4;
                for (int i = 0; i < rows() * 128; i++) m.text[(c_top * 128 + i) % 32768] = empty();
                show();
            end
            "\\": put("\\");
            default: ;
        endcase
        else if (b == "\\") c_esc = 1;
        else if (b == 8'h0D) begin c_cr = 1; new_line(); end
        else if (b == 8'h0A) begin if (!cr) new_line(); end
        else if (b == 8'h08 || b == 8'h7F) begin
            if (c_in ? c_scol > 54 : c_col > 4) begin
                typing();
                if (c_in) begin c_scol--; m.status[c_scol][7:0] = " "; end
                else      begin c_col--;  m.text[c_row * 128 + c_col][7:0] = " "; end
                show();
            end
        end
        else if (b >= 8'h20) put(b);
    endfunction

    // ---- Comparing memory and registers ------------------------------------------------------------------------------
    int compares = 0;
    task automatic settle;                              // until the console has nothing left to do
        int wait_for;
        wait_for = 0;
        repeat (4) @(posedge clk100);
        while (!(dut.u_console.state == 0 && dut.u_console.fifo_in == dut.u_console.fifo_out && !dut.u_console.next_due
                 && !dut.u_console.second_due && !dut.u_console.scroll_due && !dut.u_console.shape_due)) begin
            @(posedge clk100);
            wait_for++;
            if (wait_for > 2_000_000) begin fail("the console never finishes"); break; end
        end
        repeat (4) @(posedge clk100);
        #1;
    endtask
    task automatic same(input string after);
        regs_t got;
        int    wrong;
        settle();
        got = {dut.u_regs.r_mode, dut.u_regs.r_border, dut.u_regs.r_cols, dut.u_regs.r_rows, dut.u_regs.r_left, dut.u_regs.r_top,
               dut.u_regs.r_first, dut.u_regs.r_shape, dut.u_regs.r_crow, dut.u_regs.r_ccol, dut.u_regs.r_height, dut.u_regs.r_status};
        if (got !== want) fail($sformatf("after %s the registers are %h, not %h", after, got, want));
        wrong = 0;
        for (int i = 0; i < 32768; i++) if (dut.u_text.u_ram_text.mem[i] !== m.text[i]) begin
            if (wrong == 0) fail($sformatf("after %s, text row %0d column %0d is %h, not %h", after, i / 128, i % 128, dut.u_text.u_ram_text.mem[i], m.text[i]));
            wrong++;
        end
        for (int i = 0; i < 1024; i++) if (dut.u_text.u_ram_status.mem[i] !== m.status[i]) begin
            if (wrong == 0) fail($sformatf("after %s, status row %0d column %0d is %h, not %h", after, i / 128, i % 128, dut.u_text.u_ram_status.mem[i], m.status[i]));
            wrong++;
        end
        if (led[5] !== c_scroll) fail("LED 5 doesn't show the scrolling");
        compares++;
    endtask

    // ---- The keyboard and the button ------------------------------------------------------------------------------------
    int keys = 0;
    task automatic send(input logic [7:0] b);
        usb_rx = 1'b0;
        #(BIT * 10);
        for (int i = 0; i < 8; i++) begin usb_rx = b[i]; #(BIT * 10); end
        usb_rx = 1'b1;
        #(BIT * 10);
        key(b);
        keys++;
    endtask
    always @(usb_rx) begin #1; if (usb_tx !== usb_rx) fail("the serial port doesn't echo"); end
    task automatic hit(input logic [7:0] b);            // one key, and look at the result
        send(b);
        same($sformatf("key %h", b));
    endtask
    task automatic command(input logic [7:0] b);
        send("\\");
        send(b);
        same($sformatf("command %s", string'(b)));
    endtask
    task automatic write_text(input string s);
        for (int i = 0; i < s.len(); i++) hit(s[i]);
    endtask
    task automatic press;                               // it bounces
        repeat (3) begin btn_n = 1'b0; #700; btn_n = 1'b1; #1100; end
        btn_n = 1'b0;
        #12000;
        if (led[6] !== 1'b1) fail("LED 6 is off while the button is down");
        repeat (3) begin btn_n = 1'b1; #900; btn_n = 1'b0; #600; end
        btn_n = 1'b1;
        #12000;
        if (led[6] !== 1'b0) fail("LED 6 is on while the button is up");
        load((c_scene + 1) % 8);
        same("the button");
    endtask

    // ---- The picture, as the HDMI library gets it ------------------------------------------------------------------------
    regs_t shown = AFTER_RESET;
    bit    compare = 0, cut = 1, de_q = 0;
    int    px = 0, py = 0, pixels = 0, frames = 0, file = 0, width, height;
    logic [23:0] got, should;
    always_comb case (dut.res_pix)
        2'd1:    begin width = 800;  height = 600; end
        2'd2:    begin width = 1024; height = 768; end
        default: begin width = 640;  height = 480; end
    endcase
    always @(negedge dut.clk_pix) begin
        if (compare) begin
            if (dut.u_dvi.de) begin
                got    = {dut.u_dvi.data_in_ch2, dut.u_dvi.data_in_ch1, dut.u_dvi.data_in_ch0};
                should = m.pixel(shown, px, py, dut.u_text.frames[4], dut.u_text.cur_frames[4]);
                if (got !== should) fail($sformatf("column %0d, line %0d is %h, not %h", px, py, got, should));
                if (file != 0) $fwrite(file, "%c%c%c", got[23:16], got[15:8], got[7:0]);
                px++;
                pixels++;
            end else if (de_q) begin
                if (px != width) fail($sformatf("line %0d has %0d pixels", py, px));
                px = 0;
                py++;
            end
        end
        de_q = dut.u_dvi.de;
        // frames that nobody looks at are cut short
        if (cut && !dut.rst_pix && dut.u_timing.h == 11'd20 && dut.u_timing.v >= dut.u_timing.v_start
            && dut.u_timing.v < dut.u_timing.v_end - 10'd1) dut.u_timing.v = dut.u_timing.v_end - 10'd1;
    end
    task automatic see(input string name);              // compare one whole frame
        settle();
        while (!(dut.stable && !dut.rst_pix)) @(posedge clk100);
        #2000;
        while (!dut.pic_vblank) @(negedge dut.clk_pix);
        #5000;                                          // the registers have acted by now
        if (dut.u_timing.v >= dut.u_timing.v_start && dut.u_timing.v < dut.u_timing.v_end) fail("too late for this frame");
        shown = want;
        px = 0; py = 0;
        if (name != "") begin
            file = $fopen(name, "wb");
            $fwrite(file, "P6\n%0d %0d\n255\n", width, height);
        end
        cut     = 0;
        compare = 1;
        @(negedge dut.clk_pix);
        while (!dut.pic_vblank) @(negedge dut.clk_pix);
        repeat (4) @(negedge dut.clk_pix);
        compare = 0;
        cut     = 1;
        if (py != height) fail($sformatf("the frame has %0d lines", py));
        if (file != 0) begin $fclose(file); file = 0; end
        if (led[4:0] !== {hpd, 1'b1, shown.mode[5:4] == 2'd2, shown.mode[5:4] == 2'd1, shown.mode[5:4] == 2'd0}) fail("LEDs 0 to 4");
        frames++;
    endtask

    task automatic scroll_tick;                         // the end of the 84 ms
        @(negedge clk100);
        dut.u_console.scroll_t = '1;
        if (c_scroll) begin c_back = (c_back + 255) % 256; set_regs(); end
        same("a scrolling tick");
    endtask
    task automatic shape_tick;                          // the end of the 2.7 s
        @(negedge clk100);
        dut.u_console.shape_t = '1;
        if (c_cycle) begin c_shape = (c_shape + 1) % 6; set_regs(); end
        same("a cursor tick");
    endtask
    task automatic second_tick(input int from);         // the end of a second, with this on the clock before
        @(negedge clk100);
        dut.u_console.digit[5] = (from / 36000) % 10;
        dut.u_console.digit[4] = (from / 3600) % 10;
        dut.u_console.digit[3] = (from / 600) % 6;
        dut.u_console.digit[2] = (from / 60) % 10;
        dut.u_console.digit[1] = (from / 10) % 6;
        dut.u_console.digit[0] = from % 10;
        dut.u_console.second_t = 27'd99_999_997;
        c_seconds = from + 1;
        set_clock();
        #100;
        same($sformatf("second %0d", c_seconds));
    endtask

    // ---- The test ---------------------------------------------------------------------------------------------------------------
    int pick;
    logic [7:0] b;
    initial begin
        #100;                                           // after the model's own start
        if ($bits(dut.u_console.scroll_t) != 23 || $bits(dut.u_console.shape_t) != 28) fail("the timers for scrolling and shapes");
        load(0);
        same("power-up");
        see("text_0.ppm");                              // the registers as a reset leaves them
        write_text("Hello, 68030!");
        see("");
        press();                                        // 1: the status line, and the cursor's shapes
        see("text_1.ppm");
        repeat (7) shape_tick();
        command("c");
        shape_tick();                                   // they don't go on after \c
        for (int i = 0; i < 4; i++) command("c");
        see("");
        command("c");
        press();                                        // 2
        see("text_2.ppm");
        command("s");                                   // the status line takes the last row
        see("");
        command("s");
        press();                                        // 3: 800 x 600
        see("text_3.ppm");
        hit(8'h0D); hit(8'h0D); hit(8'h0D);             // the cursor in the last row but ...
        command("s");                                   // ... one, which the status line takes: the text moves up
        see("");
        press();                                        // 4: 1024 x 768
        see("text_4.ppm");
        command("s");
        write_text("a line that is long enough to reach the right-hand side of a hundred and twenty-eight columns, where it has to go on in the next row");
        see("");
        press();                                        // 5: 8 lines a row
        see("text_5.ppm");
        for (int i = 0; i < 6; i++) begin write_text("new rows"); hit(8'h0D); end
        see("");
        press();                                        // 6: the fonts
        see("text_6.ppm");
        command("f");
        see("");
        press();                                        // 7: scrolling through the ring
        see("text_7.ppm");
        repeat (3) scroll_tick();
        command("p");                                   // typing in the status line, while the text goes on
        write_text("type here, too much for the field");
        hit(8'h08); hit(8'h7F);
        repeat (2) scroll_tick();
        see("");
        hit(8'h0D); hit(8'h08);
        command("p");
        for (int i = 0; i < 270; i++) scroll_tick();    // once round
        hit("x");                                       // typing in the text stops it
        scroll_tick();
        press();                                        // 0 again: a reset
        see("");

        // the console: scrolling at the bottom, looking back, erasing
        command("1");
        for (int i = 0; i < 30; i++) begin
            write_text($sformatf("line %0d", i));
            hit((i % 3 == 0) ? 8'h0A : 8'h0D);
            if (i % 3 == 1) hit(8'h0A);                 // CR and LF together are one new line
        end
        see("text_console.ppm");
        for (int i = 0; i < 12; i++) command("u");
        command("d");
        see("");
        hit("!");                                       // back to the cursor
        command("a");
        repeat (3) scroll_tick();
        command("a");
        scroll_tick();
        command("a"); command("u"); scroll_tick();      // looking up or down stops it, and so does erasing
        command("a"); command("d"); scroll_tick();
        command("a"); command("e"); scroll_tick();
        command("b");
        see("");
        command("b");
        command("\\");
        command("e");
        write_text("erased");
        see("");
        command("b");
        command("6");                                   // a new screen isn't blank
        for (int i = 0; i < 45; i++) hit(8'h0D);        // until row 255 is in the middle of the screen
        if (c_top != 243) fail("the test's own count of rows");
        write_text("above");
        command("e");                                   // all of it goes
        see("");
        command("z"); hit(8'h01); hit(8'h1B);           // nothing happens
        for (int i = 0; i < 8; i++) hit(8'h08);         // it stops at the margin

        // a burst: the next screen, and 60 characters while that's being loaded
        send("\\"); send("6");
        for (int i = 0; i < 60; i++) send(8'h21 + i);
        same("a burst");

        // the clock
        second_tick(0); second_tick(9); second_tick(59); second_tick(599); second_tick(3599); second_tick(35999);
        second_tick(71999); second_tick(359999);

        // anything, in any order
        for (int i = 0; i < 600; i++) begin
            pick = $urandom_range(99);
            if (pick < 45)      b = $urandom_range(8'h20, 8'hFF);
            else if (pick < 70) b = ($urandom_range(3) == 0) ? 8'h0A : 8'h0D;
            else if (pick < 76) b = 8'h08;
            else                b = "\\";
            send(b);
            if (b == "\\") begin
                case ($urandom_range(40))
                    0:       b = "0" + $urandom_range(7);
                    1, 2, 3, 4, 5:  b = "s";
                    6, 7, 8, 9:     b = "p";
                    10, 11, 12, 13: b = "u";
                    14, 15, 16, 17: b = "d";
                    18, 19, 20, 21: b = "a";
                    22, 23, 24:     b = "c";
                    25:      b = "e";
                    26:      b = "f";
                    27, 28:  b = "b";
                    29, 30:  b = "\\";
                    default: b = $urandom;
                endcase
                send(b);
            end
            same($sformatf("random key %0d, %h", i, b));
            if ($urandom_range(9) == 0) scroll_tick();
            if (i % 150 == 149) see("");
        end

        // the display's plug, and the frame counter's LED
        hpd = 1'b1;
        #100;
        if (led[4] !== 1'b1) fail("LED 4 is off with a display");
        @(negedge dut.clk_pix);
        dut.frames = 6'd31;
        #3_000_000;
        if (led[7] !== 1'b1) fail("LED 7 didn't change after 32 frames");

        $display("  %0d keys; text, status line and registers compared %0d times", keys, compares);
        $display("  %0d whole frames, %0d pixels compared", frames, pixels);
        if (errors == 0) $display("TB PASS (tb_text_test)");
        else             $display("TB FAIL (tb_text_test): %0d errors", errors);
        $finish;
    end

    initial begin
        #3s;
        $display("TB FAIL (tb_text_test): it never finished");
        $finish;
    end

endmodule

// ---- Stand-ins -----------------------------------------------------------------------------------------------------------------
// Like pixclk.v from the outside: for a new resolution the clock stops, the reset comes on, and 50 us later it
// all starts again.
module pixclk (
    input  logic       clk100,
    input  logic [1:0] res,
    output logic [1:0] res_now = 2'd0,
    output logic       stable  = 1'b0,
    output logic       clk_pix = 1'b0,
    output logic       clk_5x,
    output logic       rst_pix = 1'b1,
    output logic [1:0] res_pix
);
    assign clk_5x = 1'b0;
    realtime half = 19.853;
    bit      on   = 1'b0;
    always begin
        if (on) begin #(half); clk_pix = 1'b1; #(half); clk_pix = 1'b0; end
        else    @(posedge clk100);
    end
    always @(posedge clk100) if (!stable || (res == 2'd3 ? 2'd0 : res) != res_now) begin
        stable = 1'b0;
        on     = 1'b0;
        #640;
        rst_pix = 1'b1;
        res_now = (res == 2'd3) ? 2'd0 : res;
        half    = (res_now == 2'd1) ? 12.5 : (res_now == 2'd2) ? 7.692 : 19.853;
        #50000;
        on      = 1'b1;
        @(posedge clk_pix);
        res_pix <= res_now;
        #640;
        @(posedge clk_pix);
        rst_pix <= 1'b0;
        stable  = 1'b1;
    end
endmodule

module dvi_generator (
    input  logic clk_pix, clk_pix_5x, rst_pix, de,
    input  logic [7:0] data_in_ch0, data_in_ch1, data_in_ch2,
    input  logic [1:0] ctrl_in_ch0, ctrl_in_ch1, ctrl_in_ch2,
    output logic tmds_ch0_serial, tmds_ch1_serial, tmds_ch2_serial, tmds_clk_serial
);
    assign {tmds_ch0_serial, tmds_ch1_serial, tmds_ch2_serial, tmds_clk_serial} = 4'd0;
endmodule

module tmds_out (input logic tmds, output logic pin_p, pin_n);
    assign pin_p = tmds;
    assign pin_n = !tmds;
endmodule
