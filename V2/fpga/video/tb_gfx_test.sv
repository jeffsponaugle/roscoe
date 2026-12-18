// tb_gfx_test.sv - checks phase 3's graphics test: the button and the serial port at one end, the picture at the other
//
// Revision 2, 18 Dec 2026. It prints TB PASS or TB FAIL. check-video.ps1 runs it.
//   Revision 2: for gfx_test_top.v's revision 2. The memory test's rounds with the blitter are checked as the
//   others are, and the mouse pointer is drawn over every frame by the bench itself. A section of its own shows
//   the pointer, puts it at the edges, and has the PC change its picture and its colours.
//   Revision 1, 17 Dec 2026.
//
// The bench works out each pixel of the two test pictures by division, from the descriptions in picture.v's
// header, and compares whole frames where the HDMI library takes them over. It reads the report off the text
// memory, and compares it with what it has measured and counted by itself. It also checks that the memory test
// goes through all of its addresses, with the blitter and without, and that it finds what's wrong with a DDR3 that
// really has a fault.
//
// To be quick, this bench has simple stand-ins for pixclk.v, the HDMI library, the clock primitives and AMD's
// controller. tb_gfx_hdmi.sv and tb_ddr3.sv have the real ones. The player's accesses come faster than the slot
// allows, the memory test has smaller chunks, and frames that aren't compared are cut short. The serial port runs
// at 5 Mb/s.

`timescale 1ns / 1ps

module tb_gfx_test;
    import text_types::*;
    import card_types::*;

    logic clk100 = 1'b0;
    always #5 clk100 = ~clk100;

    localparam int BIT = 20, SECOND = 3_000_000, CHUNK = 10;
    logic       btn_n = 1'b1, usb_rx = 1'b1, hpd = 1'b0;
    wire  [7:0] led;
    wire        usb_tx, ck_p, ck_n;
    wire  [2:0] d_p, d_n;
    wire [15:0] dq;
    wire  [1:0] dqs_p, dqs_n;
    gfx_test_top #(.DEBOUNCE_BITS(10), .CLKS_PER_BIT(BIT), .SECOND(SECOND), .PACE(2), .GAP(3), .CHUNK_BITS(CHUNK)) dut (
        .clk100(clk100), .btn_n(btn_n), .led(led), .usb_rx(usb_rx), .usb_tx(usb_tx), .hdmi1_hpd(hpd),
        .hdmi1_clk_p(ck_p), .hdmi1_clk_n(ck_n), .hdmi1_d_p(d_p), .hdmi1_d_n(d_n),
        .ddr3_dq(dq), .ddr3_dqs_p(dqs_p), .ddr3_dqs_n(dqs_n), .ddr3_addr(), .ddr3_ba(), .ddr3_ras_n(), .ddr3_cas_n(),
        .ddr3_we_n(), .ddr3_reset_n(), .ddr3_ck_p(), .ddr3_ck_n(), .ddr3_cke(), .ddr3_cs_n(), .ddr3_dm(), .ddr3_odt());
    card_model m ();                                    // for the text screen, and for the palette's colours
    wire clk = dut.clk;

    int errors = 0;
    function automatic void fail(input string what);
        errors++;
        if (errors <= 40) $display("FAIL at %0.3f us: %s", $realtime / 1000.0, what);
        if (errors == 40) begin                         // that's enough to go on
            $display("TB FAIL (tb_gfx_test): stopped after 40 errors");
            $finish;
        end
    endfunction

    // what the report should say
    realtime ready_at = 0;                              // in ns, from the moment the FPGA has loaded
    int      degrees = 0, hottest = 0, wrongs = 0;
    logic [23:0] first_at;                              // the first wrong longword
    logic [31:0] first_got, first_want;

    // ---- The screens, and the pictures' pixels as they should be in memory ----------------------------------------
    function automatic int  wide(input int s);  return (s >= 5) ? 1024 : (s >= 3) ? 800 : 640; endfunction
    function automatic int  high(input int s);  return (s >= 5) ? 768  : (s >= 3) ? 600 : 480; endfunction
    function automatic bit  is_deep(input int s); return s == 2 || s == 4 || s == 6;           endfunction
    function automatic int  size(input int v);  return (v < 0) ? -v : v;                       endfunction
    function automatic logic [15:0] drawn(input int s, input int x, input int total_line);
        int w, h, y, r, g, b, t;
        bit second;
        w = wide(s);  h = high(s);
        second = total_line >= h;
        y = second ? total_line - h : total_line;
        if (x == 0 || x == w - 1 || y == 0 || y == h - 1) return is_deep(s) ? 16'hFFFF : 16'h00FF;
        if (second) begin
            if (is_deep(s)) return {5'(x * 32 / w), 6'(y * 64 / h), 5'(31 - x * 32 / w)};
            return 16 * (y * 16 / h) + x * 16 / w;
        end
        t = x * 256 / w;
        case (y * 8 / h)
            0, 1, 2: begin
                int bar;
                bar = x * 8 / w;                        // white, yellow, cyan, green, magenta, red, blue, black
                g = (bar < 4) ? 255 : 0;
                r = (bar == 0 || bar == 1 || bar == 4 || bar == 5) ? 255 : 0;
                b = (bar % 2 == 0) ? 255 : 0;
            end
            3:       begin r = t; g = 0; b = 0; end
            4:       begin r = 0; g = t; b = 0; end
            5:       begin r = 0; g = 0; b = t; end
            6:       begin r = t; g = t; b = t; end
            default: begin r = ((x + y) % 2 == 0) ? 255 : 0; g = r; b = r; end
        endcase
        if (size(3 * x - 4 * y) < 4 || size(3 * (w - 1 - x) - 4 * y) < 4) begin
            r = (r + 128) % 256;  g = (g + 128) % 256;  b = (b + 128) % 256;
        end
        return is_deep(s) ? {5'(r / 8), 6'(g / 4), 5'(b / 8)} : {8'd0, 3'(r / 32), 3'(g / 32), 2'(b / 64)};
    endfunction
    function automatic logic [23:0] colour(input int s, input logic [15:0] p);
        return is_deep(s) ? m.rgb565(p) : m.rgb332(p[7:0]);
    endfunction

    int  now_screen = 0;                                // what should be on the display

    // ---- The mouse pointer, over whatever is shown (docs/VideoAccel.md 3) ------------------------------------------
    logic [31:0] ptr_image [0:511], ptr_colours [0:15];
    initial begin
        $readmemh("pointer_image.hex", ptr_image);
        $readmemh("pointer_colours.hex", ptr_colours);
    end
    bit  p_on = 0;                                      // as this frame has it
    int  p_x = 0, p_y = 0, ptr_pixels = 0;
    logic [15:0] ptr_values = '0;                       // which of its values have been seen
    function automatic logic [23:0] with_pointer(input logic [23:0] under, input int x, input int y);
        int dx, dy;
        logic [3:0] v;
        dx = x - p_x;  dy = y - p_y;
        if (!p_on || dx < 0 || dx > 63 || dy < 0 || dy > 63) return under;
        v = ptr_image[8 * dy + dx / 8] >> (4 * (7 - dx % 8));
        ptr_pixels++;
        ptr_values[v] = 1'b1;
        if (v == 4'd0)  return under;
        if (v == 4'd15) return ~under;
        return ptr_colours[v][23:0];
    endfunction
    // where the report has put it: the last two places
    int  pos_x [2], pos_y [2];
    logic [3:0] edges = '0;                             // it has been at the left, the right, the top and the bottom
    initial for (int i = 0; i < 2; i++) begin pos_x[i] = 100; pos_y[i] = 60; end
    always @(posedge clk) if (dut.mem_wr && dut.u_bus.who == 2'd0 && {dut.mem_addr, 2'b00} == 24'hE50100) begin
        pos_x[1] = pos_x[0];  pos_y[1] = pos_y[0];
        pos_x[0] = int'($signed(dut.mem_wdata[11:0]));  pos_y[0] = int'($signed(dut.mem_wdata[27:16]));
        if (dut.mem_be !== 4'b1111 || dut.mem_wdata[15:12] !== {4{dut.mem_wdata[11]}} || dut.mem_wdata[31:28] !== {4{dut.mem_wdata[27]}})
            fail("the report doesn't write POS as a longword with its signs");
        if (pos_x[0] < -16 || pos_x[0] > wide(now_screen) - 48 || pos_y[0] < -16 || pos_y[0] > high(now_screen) - 48)
            if (dut.shown && now_screen == int'(dut.screen)) fail($sformatf("the report puts the pointer at %0d, %0d", pos_x[0], pos_y[0]));
        if (pos_x[0] == -16) edges[0] = 1'b1;
        if (pos_x[0] == wide(now_screen) - 48) edges[1] = 1'b1;
        if (pos_y[0] == -16) edges[2] = 1'b1;
        if (pos_y[0] == high(now_screen) - 48) edges[3] = 1'b1;
    end

    // ---- The picture, as the HDMI library gets it ------------------------------------------------------------------------
    int  from_line = 0;                                 // START / 2048 for this frame
    bit  compare = 0, cut = 1, de_q = 0;
    int  px = 0, py = 0, pixels = 0, frames = 0, file = 0;
    logic [23:0] got, should;
    regs_t text_regs = AFTER_RESET;
    always @(negedge dut.clk_pix) begin
        if (compare) begin
            if (dut.de) begin
                got    = {dut.u_dvi.data_in_ch2, dut.u_dvi.data_in_ch1, dut.u_dvi.data_in_ch0};
                should = (now_screen == 0) ? m.t.pixel(text_regs, px, py, dut.u_card.u_text.frames[4], dut.u_card.u_text.cur_frames[4])
                                           : colour(now_screen, drawn(now_screen, px, from_line + py));
                should = with_pointer(should, px, py);
                if (got !== should) fail($sformatf("screen %0d: column %0d, line %0d is %h, not %h", now_screen, px, py, got, should));
                if (dut.u_card.u_ptr.on !== p_on || int'($signed(dut.u_card.u_ptr.pos_x)) != p_x || int'($signed(dut.u_card.u_ptr.pos_y)) != p_y)
                    fail("the pointer moves in the middle of a frame");
                if (file != 0) $fwrite(file, "%c%c%c", got[23:16], got[15:8], got[7:0]);
                px++;
                pixels++;
            end else if (de_q) begin
                if (px != wide(now_screen)) fail($sformatf("line %0d has %0d pixels", py, px));
                px = 0;
                py++;
            end
        end
        de_q = dut.de;
        // frames that nobody looks at are cut short, but for the two lines above the picture and two of it
        if (cut && !dut.rst_pix && dut.u_card.u_timing.h == 11'd20) begin
            if (dut.u_card.u_timing.v == dut.u_card.u_timing.v_start + 10'd2) dut.u_card.u_timing.v = dut.u_card.u_timing.v_end - 10'd1;
            else if (dut.u_card.u_timing.v == dut.u_card.u_timing.v_sync + 10'd2) dut.u_card.u_timing.v = dut.u_card.u_timing.v_start - 10'd3;
        end
    end

    // START has acted 5 us after the end of the last frame.
    int  acted = 0;
    always @(posedge clk) if (dut.vblank_start) begin
        acted = int'(dut.u_card.u_regs.r_start) * 16;
        #5000;
        if (dut.u_card.graphics && int'(dut.u_card.start) * 16 != acted) fail("START didn't act at the vertical blank");
    end
    task automatic see(input string name);              // compare one whole frame
        while (!dut.vblank_start) @(posedge clk);
        repeat (20) @(negedge dut.clk_pix);
        #6000;
        from_line = acted / 2048;
        if (now_screen == 0) for (int i = 0; i < 3200; i++) m.t.text[i] = dut.u_card.u_text.u_ram_text.mem[i];
        p_on = dut.u_card.u_ptr.on;
        p_x  = int'($signed(dut.u_card.u_ptr.pos_x));
        p_y  = int'($signed(dut.u_card.u_ptr.pos_y));
        if (p_on && !((p_x == pos_x[0] && p_y == pos_y[0]) || (p_x == pos_x[1] && p_y == pos_y[1])))
            fail($sformatf("the pointer is at %0d, %0d, not where the report put it", p_x, p_y));
        px = 0; py = 0;
        if (name != "") begin
            file = $fopen(name, "wb");
            $fwrite(file, "P6\n%0d %0d\n255\n", wide(now_screen), high(now_screen));
        end
        cut     = 0;
        compare = 1;
        while (!dut.u_card.vblank_pix) @(negedge dut.clk_pix);
        repeat (4) @(negedge dut.clk_pix);
        compare = 0;
        cut     = 1;
        if (py != high(now_screen)) fail($sformatf("the frame has %0d lines", py));
        if (file != 0) begin $fclose(file); file = 0; end
        frames++;
    endtask

    // ---- What the player measures, measured here too -------------------------------------------------------------------------
    int  t_fetch [7], t_read [7], t_late [7], t_frames [7];     // the table in the report
    int  since = 0;                                     // frames since the screen was shown
    int  fetch_max = 0, read_max = 0, s_at;
    bit  late_one = 0, shown_was = 0;
    initial for (int i = 0; i < 7; i++) begin t_fetch[i] = 0; t_read[i] = 0; t_late[i] = 0; t_frames[i] = 0; end
    always @(posedge clk) begin
        if (dut.u_card.fetch_time > fetch_max) fetch_max = dut.u_card.fetch_time;
        if (dut.u_card.wait_time > read_max)   read_max  = dut.u_card.wait_time;
        if (dut.u_card.line_late) late_one = 1;
        if (!dut.shown) since = 0;
        if (dut.reg_we && dut.u_bus.who == 2'd0 && since == 2) case (dut.reg_addr)      // the screen has settled
            8'h05: late_one  = 0;
            8'h30: fetch_max = 0;
            8'h32: read_max  = 0;
            default: ;
        endcase
        if (dut.vblank_start && dut.shown) begin
            since++;
            s_at = dut.screen;
            if (since > 2) begin                        // it reads the registers a little later
                fork begin
                    wait (dut.u_report.state == 4'd3);
                    if (fetch_max > t_fetch[s_at]) t_fetch[s_at] = fetch_max;
                    if (read_max > t_read[s_at])   t_read[s_at]  = read_max;
                    if (late_one) t_late[s_at]++;
                    late_one = 0;
                    t_frames[s_at]++;
                end join_none
            end
        end
    end

    // ---- The report -------------------------------------------------------------------------------------------------------------
    int reports = 0;
    function automatic string row_text(input int row, input int col, input int width);
        string s;
        s = "";
        for (int i = 0; i < width; i++) s = {s, string'(dut.u_card.u_text.u_ram_text.mem[128 * row + col + i][7:0])};
        return s;
    endfunction
    function automatic void expect_text(input int row, input int col, input string want, input string also = "");
        string is;
        is = row_text(row, col, want.len());
        if (is != want && (also == "" || is != also)) fail($sformatf("the report's row %0d has '%s' at column %0d, not '%s'", row, is, col, want));
    endfunction
    function automatic string us(input int t); return $sformatf("%3d.%02d", t / 100, t % 100); endfunction
    function automatic string hex(input logic [31:0] v, input int digits);
        string s;
        s = $sformatf("%08h", v);
        s = s.toupper();
        return s.substr(8 - digits, 7);
    endfunction
    logic [31:0] template [0:32767];
    initial $readmemh("gfx_page.hex", template);
    int c_rounds, c_wrong, c_sec;
    task automatic report(input string when);           // have it written now, and look at it
        string t0;
        @(negedge clk);
        dut.u_report.frames = 4'd15;
        while (!dut.vblank_start) @(posedge clk);
        while (dut.u_report.state != 4'd7) @(posedge clk);
        c_rounds = dut.rounds;
        c_sec    = dut.u_report.hours * 3600 + dut.u_report.minutes * 60 + dut.u_report.seconds;
        @(posedge clk); #1;
        while (dut.u_report.writing) @(posedge clk);
        #1;
        if (dut.ddr_ready) expect_text(2, 19, $sformatf("%8d us", (ready_at + 500) / 1000), $sformatf("%8d us", (ready_at - 500) / 1000));
        else               expect_text(2, 19, "       - us");
        expect_text(2, 57, $sformatf("%3d C, at most %3d C", degrees, hottest));
        t0 = $sformatf("%4d:%02d:%02d", c_sec / 3600, (c_sec / 60) % 60, c_sec % 60);
        c_sec = dut.u_report.hours * 3600 + dut.u_report.minutes * 60 + dut.u_report.seconds;
        expect_text(3, 19, t0, $sformatf("%4d:%02d:%02d", c_sec / 3600, (c_sec / 60) % 60, c_sec % 60));
        expect_text(5, 19, $sformatf("%10d rounds", c_rounds), $sformatf("%10d rounds", dut.rounds));
        expect_text(6, 19, $sformatf("%10d wrong longwords", wrongs));
        if (wrongs == 0) expect_text(7, 4, "The first: at 50     - it read        -, not        -");
        else             expect_text(7, 4, {"The first: at 50", hex(first_at, 6), " it read ", hex(first_got, 8), ", not ", hex(first_want, 8)});
        for (int s = 0; s < 7; s++) begin
            if (t_frames[s] == 0) begin
                expect_text(11 + s, 31, "     -");  expect_text(11 + s, 44, "     -");
                expect_text(11 + s, 53, "         -");  expect_text(11 + s, 66, "         -");
            end else begin
                if (s != 0) expect_text(11 + s, 31, us(t_fetch[s]));
                expect_text(11 + s, 44, us(t_read[s]));
                expect_text(11 + s, 53, $sformatf("%10d", t_frames[s]));
                if (s != 0) expect_text(11 + s, 66, $sformatf("%10d", t_late[s]));
            end
        end
        // the rest of the page is as it was
        for (int i = 0; i < 3200; i++) begin
            if (dut.u_card.u_text.u_ram_text.mem[i][31:8] !== template[i][31:8]) begin fail($sformatf("%s: the colours of cell %0d changed", when, i)); break; end
            if (template[i][7:0] != " " && dut.u_card.u_text.u_ram_text.mem[i][7:0] !== template[i][7:0]) begin fail($sformatf("%s: the words in cell %0d changed", when, i)); break; end
        end
        reports++;
    endtask

    // ---- The memory test: does it go everywhere, and in both orders? ----------------------------------------------------------------
    logic [3:0]  covered [int];                         // which bytes have been written in this round
    int  tested = 0, pieces = 0, jumps = 0, steps = 0, last_at, whole_rounds = 0, orders [4], blit_rounds = 0;
    logic [31:0] whole;
    bit  was_reading = 0, in_round = 0, jumpy_w = 0;
    initial for (int i = 0; i < 4; i++) orders[i] = 0;
    function automatic bit testing(); return dut.shown && dut.u_main.state >= 4'd5 && !dut.u_main.restart; endfunction
    always @(posedge clk) begin
        if (!testing() || !dut.shown) begin
            in_round = 0;
        end else if ((dut.mem_wr || dut.mem_rd) && dut.u_bus.who == 2'd2 && !dut.u_main.blitting) begin
            int a;
            a = {dut.mem_addr, 2'b00};
            if (dut.mem_wr) begin
                if (was_reading || !in_round) begin     // a new round
                    covered.delete();  tested = 0;  pieces = 0;  jumps = 0;  steps = 0;
                    in_round = 1;  was_reading = 0;
                end
                if (!covered.exists(a)) covered[a] = 4'd0;
                if ((covered[a] & dut.mem_be) != 4'd0) fail("the memory test writes a byte twice");
                covered[a] = covered[a] | dut.mem_be;
                // a byte that isn't written has the wrong data on its lines: if it's written after all, the test finds it
                whole = mix({10'd0, dut.mem_addr} ^ {dut.u_main.seed[15:0], dut.u_main.seed[15:0]});
                if (dut.mem_be != 4'b1111) pieces++;
                for (int k = 0; k < 4; k++)
                    if (!dut.mem_be[k] && dut.mem_wdata[8 * k +: 8] !== ~whole[8 * k +: 8]) fail($sformatf("a byte of %h that isn't written could be, and nobody would notice", a));
            end else if (in_round) begin
                if (!was_reading) begin
                    was_reading = 1;
                    jumpy_w = jumps > steps;
                    jumps = 0;  steps = 0;
                    if (covered.num() != (dut.screen == 0 ? 7 : 5) * (1 << CHUNK)) fail($sformatf("a round wrote %0d longwords", covered.num()));
                    if (pieces < covered.num() / 8) fail($sformatf("only %0d writes of a round aren't whole longwords", pieces));
                end
                if (!covered.exists(a))          fail($sformatf("the memory test reads %h, which it hasn't written", a));
                else if (covered[a] !== 4'b1111) fail($sformatf("the memory test reads %h, which it hasn't written whole", a));
                if (a >= 'hE00000 || (dut.screen != 0 && a < 'h400000)) fail($sformatf("the memory test is at %h", a));
                covered[a] = 4'd0;
                tested++;
                if (tested == covered.num()) begin
                    whole_rounds++;
                    orders[{jumpy_w, jumps > steps}]++;
                    if (dut.u_main.inverted) blit_rounds++;
                end
            end
            if ((a ^ last_at) >= 2048) jumps++; else steps++;
            last_at = a;
        end
    end

    // the first wrong longword since the results were forgotten
    bit          wrong_seen = 0;
    logic [23:0] read_at;
    logic [31:0] belongs;
    function automatic logic [31:0] mix(input logic [31:0] seed);       // Marsaglia's xorshift, 13-17-5
        logic [31:0] s;
        s = seed;
        s = s ^ {s[18:0], 13'd0};
        s = s ^ {17'd0, s[31:17]};
        return s ^ {s[26:0], 5'd0};
    endfunction
    always @(posedge clk) if (dut.u_bus.who == 2'd2 && !dut.u_main.blitting) begin
        if (dut.mem_rd) read_at = {dut.mem_addr, 2'b00};
        if (dut.mem_valid) begin                        // the blitter may have turned it over
            belongs = mix({10'd0, read_at[23:2]} ^ {dut.u_main.seed[15:0], dut.u_main.seed[15:0]}) ^ {32{dut.u_main.inverted}};
            if (dut.mem_rdata !== belongs && !wrong_seen) begin
                wrong_seen = 1;
                first_at = read_at;  first_got = dut.mem_rdata;  first_want = belongs;
            end
        end
    end

    // the bus: when more than one part of the player wants it, the report goes first, then the serial port
    int contests = 0;
    logic [1:0] first_one;
    bit contest = 0;
    always @(posedge clk) begin
        logic [2:0] w;
        if (contest && dut.u_bus.who !== first_one) fail($sformatf("the bus went to %0d, not to %0d", dut.u_bus.who, first_one));
        w = dut.u_bus.go & ~dut.u_bus.done;
        contest = dut.rst !== 1'b1 && dut.u_bus.state == 2'd0 && dut.u_bus.pause == 6'd0 && $countones(w) > 1;
        if (contest) begin
            contests++;
            first_one = w[0] ? 2'd0 : w[1] ? 2'd1 : 2'd2;
        end
    end

    // a write waits for room in the queue; and the queue does fill up at times
    int full = 0;
    always @(posedge clk) begin
        if (dut.mem_wr && !dut.mem_room) fail("a write without room in the queue");
        if (dut.u_bus.state == 2'd1 && dut.u_bus.is_write && !dut.u_bus.to_regs && !dut.mem_room) full++;
    end

    // scrolling stays between pictures A and B
    always @(posedge clk)
        if (dut.u_report.scrolling && now_screen != 0 && dut.u_card.u_regs.r_start > 20'(high(now_screen) * 128))
            fail($sformatf("scrolling goes on past picture B, to line %0d", dut.u_card.u_regs.r_start / 128));

    // while the pictures are drawn, the display is blank
    bit drew = 0;
    always @(posedge clk) begin
        if (drew && dut.u_main.state == 4'd3 && dut.u_card.blank !== 1'b1) fail("the display isn't blank when the pictures are finished");
        drew = dut.u_main.state == 4'd2;
    end

    // ---- The serial port ----------------------------------------------------------------------------------------------------------------
    logic [7:0] answers [$];
    int         rx_bytes = 0;
    always @(negedge usb_tx) begin
        logic [7:0] b;
        #(BIT * 15);
        for (int i = 0; i < 8; i++) begin b[i] = usb_tx; #(BIT * 10); end
        if (usb_tx !== 1'b1) fail("a byte from the serial port has no stop bit");
        answers.push_back(b);
        rx_bytes++;
    end
    task automatic send(input logic [7:0] b);
        usb_rx = 1'b0;
        #(BIT * 10);
        for (int i = 0; i < 8; i++) begin usb_rx = b[i]; #(BIT * 10); end
        usb_rx = 1'b1;
        #(BIT * 10);
    endtask
    task automatic answer(input logic [7:0] want);
        int t;
        t = 0;
        while (answers.size() == 0) begin
            @(posedge clk);
            t++;
            if (t > 40_000_000) begin fail($sformatf("no answer, instead of %h", want)); return; end
        end
        if (answers[0] !== want) fail($sformatf("the answer is %h, not %h", answers[0], want));
        void'(answers.pop_front());
    endtask
    task automatic command(input logic [7:0] code, input logic [23:0] at, input logic [23:0] n);
        send(code);
        send(at[23:16]); send(at[15:8]); send(at[7:0]);
        send(n[23:16]);  send(n[15:8]);  send(n[7:0]);
    endtask
    task automatic pick(input int s);                   // a screen, by its key
        send("0" + s);
        answer("0" + s);
        now_screen = s;
        check_leds("a key");
    endtask
    task automatic press;                               // the button. It bounces.
        repeat (3) begin btn_n = 1'b0; #700; btn_n = 1'b1; #1100; end
        btn_n = 1'b0;
        #12000;
        repeat (3) begin btn_n = 1'b1; #900; btn_n = 1'b0; #600; end
        btn_n = 1'b1;
        #12000;
        now_screen = (now_screen + 1) % 7;
        if (dut.screen !== 3'(now_screen)) fail("the button doesn't go to the next screen");
        while (!dut.shown) @(posedge clk);
        while (!(dut.stable && !dut.rst_pix)) @(posedge clk);
        check_leds("the button");
    endtask
    task automatic check_leds(input string after);
        while (!(dut.stable && !dut.rst_pix)) @(posedge clk);
        repeat (10) @(posedge clk);
        if (led[2:0] !== 3'(1 << ((now_screen == 0) ? 0 : (now_screen - 1) / 2)) || led[3] !== 1'b1 || led[4] !== hpd || led[5] !== dut.ddr_ready)
            fail($sformatf("the LEDs are %b after %s", led, after));
    endtask

    // ---- The test --------------------------------------------------------------------------------------------------------------------------------
    int          n0, k, at;
    logic [7:0] bytes [0:299], page [0:3199];
    logic [31:0] l;
    always @(posedge dut.ddr_ready) ready_at = $realtime;
    function automatic int place(input logic [23:0] a); return ddr_place(dut.u_card.u_mem.place(a[23:4])); endfunction
    function automatic int ddr_place(input logic [27:0] a); return dut.u_ddr3.place(a); endfunction
    task automatic rounds(input int n);                 // until the memory test has done n whole rounds more
        int until_then, t;
        until_then = whole_rounds + n;
        t = 0;
        while (whole_rounds < until_then) begin
            @(posedge clk);
            t++;
            if (t > 10_000_000) begin fail("the memory test doesn't go on"); return; end
        end
        repeat (200) @(posedge clk);
    endtask
    task automatic set_temperature(input int code, input int want);
        dut.u_ddr3.device_temp = code;
        degrees = want;
        repeat (5) @(posedge clk);
        if (degrees > hottest) hottest = degrees;
    endtask
    task automatic ticks(input int n);
        repeat (n) begin while (!dut.vblank_start) @(posedge clk); @(posedge clk); end
        #20000;
    endtask

    initial begin
        dut.u_ddr3.start_clocks = 1_800_000;            // 18 ms, a little more than a frame
        dut.u_ddr3.busy = 10;
        #100;
        set_temperature(2500, 34);                      // 2500 * 503.975 / 4096 - 273.15 = 34.4
        while (!(dut.stable && !dut.rst_pix)) @(posedge clk);

        // before the DDR3 is ready: the report is there, and it says so
        see("gfx_power_up.ppm");
        if (dut.ddr_ready) fail("the bench's start is too short");
        check_leds("power-up");
        if (led[6] !== 1'b0) fail("LED 6 is on from the start");
        $display("  %0.3f ms: the first frame", $realtime / 1.0e6);
        while (!dut.ddr_ready) @(posedge clk);
        $display("  %0.3f ms: the DDR3 is ready", $realtime / 1.0e6);
        report("DDR3 ready");
        set_temperature(2700, 59);
        set_temperature(2600, 46);
        rounds(4);
        for (int i = 0; i < 4; i++) if (orders[i] == 0) fail("the memory test doesn't use all its orders in four rounds");
        report("four rounds");
        $display("  %0.3f ms: four rounds of the memory test", $realtime / 1.0e6);
        hpd = 1'b1;
        #100;
        check_leds("plugging in");

        // all seven screens by the button, and a look at each
        for (int s = 1; s < 7; s++) begin
            press();
            $display("  %0.3f ms: screen %0d", $realtime / 1.0e6, s);
            see($sformatf("gfx_%0da.ppm", s));
            report($sformatf("screen %0d", s));
            // scrolling: the last steps down to picture B, and back up again
            send("s");  answer("s");
            ticks(2);
            k = dut.u_card.u_regs.r_start;
            ticks(1);
            if (dut.u_card.u_regs.r_start - k != 128) fail("scrolling doesn't go down by a line a frame");
            @(posedge clk);
            dut.u_report.line = high(s) - 2;
            ticks(2);
            send("s");  answer("s");
            ticks(2);
            if (dut.u_card.u_regs.r_start !== 20'(high(s) * 128)) fail("picture B doesn't start where A ends");
            see($sformatf("gfx_%0db.ppm", s));
            send("s");  answer("s");
            ticks(1);
            k = dut.u_card.u_regs.r_start;
            ticks(1);
            if (k - dut.u_card.u_regs.r_start != 128) fail("scrolling doesn't go up by a line a frame");
            if (s == 4) begin                           // a frame with half of each
                @(posedge clk);
                dut.u_report.line = high(s) / 2;
                send("s");  answer("s");
                ticks(2);
                see("");
                send("s");  answer("s");
                @(posedge clk);
                dut.u_report.line = 2;                  // at the top it turns round
                ticks(6);
                if (dut.u_card.u_regs.r_start !== 20'd512) fail($sformatf("scrolling doesn't turn round at the top: %0d", dut.u_card.u_regs.r_start / 128));
            end
        end
        press();
        if (now_screen != 0) fail("the button doesn't go round");
        see("gfx_0.ppm");
        report("the button's round");
        $display("  seven screens: %0d whole frames, %0d pixels compared", frames, pixels);

        // the memory test finds what's wrong
        if (dut.wrong !== 32'd0) fail("the memory test found something in a good memory");
        rounds(1);
        while (!(dut.u_main.reading && dut.u_main.state == 4'd5)) @(posedge clk);       // it has just begun to read
        for (int i = 0; i < 3; i++) begin
            at = {3'(1 + 2 * i), 1'(i), 9'd0, 9'($urandom), 2'b00};
            if (!covered.exists(at) || covered[at] == 4'd0) begin i--; continue; end
            k = $urandom_range(31);
            dut.u_ddr3.mem[place(at)][32 * at[3:2] + k] = !dut.u_ddr3.mem[place(at)][32 * at[3:2] + k];
            wrongs++;
        end
        rounds(1);
        if (dut.wrong !== 32'd3) fail($sformatf("the memory test found %0d wrong longwords, not 3", dut.wrong));
        l = dut.bad_read ^ dut.bad_want;
        if ($countones(l) != 1) fail("the first wrong longword hasn't one wrong bit");
        if (dut.bad_addr !== first_at || dut.bad_read !== first_got || dut.bad_want !== first_want) fail("that isn't the first wrong longword");
        if (led[6] !== 1'b1) fail("LED 6 is off, though the memory was wrong");
        report("three wrong");
        send("c");  answer("c");                        // forget it
        forget();
        rounds(2);
        if (dut.wrong !== 32'd0 || led[6] !== 1'b0) fail("c doesn't clear the results");
        report("cleared");
        send("e");  answer("e");                        // a planted mistake
        rounds(2);
        wrongs = 1;
        if (dut.wrong !== 32'd1) fail($sformatf("a planted mistake gives %0d wrong longwords", dut.wrong));
        if ((dut.bad_read ^ dut.bad_want) !== 32'd1) fail("the planted mistake isn't bit 0");
        report("planted");
        for (int kind = 1; kind < 6; kind++) begin      // a memory with a fault in its wires
            rounds(1);
            send("c");  answer("c");
            forget();
            dut.u_ddr3.fault = kind;
            rounds(3);
            dut.u_ddr3.fault = 0;
            if (dut.wrong < 32'd100) fail($sformatf("fault %0d of the memory: only %0d wrong longwords", kind, dut.wrong));
        end
        rounds(1);
        send("c");  answer("c");
        forget();
        rounds(2);
        if (dut.wrong !== 32'd0) fail("the faults have gone, but not the errors");
        $display("  the memory test: %0d whole rounds, %0d of them with the blitter, and it found all that was wrong", whole_rounds, blit_rounds);
        if (blit_rounds < 4) fail($sformatf("only %0d rounds of the memory test used the blitter", blit_rounds));

        // late lines: they're counted, and the report says which screen
        pick(6);
        ticks(4);
        while (dut.u_main.reading || dut.u_main.state < 4'd5) @(posedge clk);      // while it writes, the queue fills
        dut.u_ddr3.stall = 2000;
        ticks(3);
        n0 = t_late[6];
        while (!dut.de) @(posedge clk);
        dut.u_ddr3.stall = 9000;                        // 90 us: four lines
        ticks(2);
        if (t_late[6] == n0) fail("the stall made no line late");
        if (led[6] !== 1'b1) fail("LED 6 is off, though a line came late");
        ticks(3);
        report("late lines");
        see("");                                        // all is well again

        // the keys
        send("S"); answer("S");  send("s"); answer("s");
        send("x"); answer("?");  send(8'h0D); send(8'h0A);  send(8'h05); answer("?");  send("7"); answer("?");
        for (int i = 0; i < 3; i++) begin
            k = (i == 0) ? 3 : (i == 1) ? 2 : 5;
            pick(k);
            ticks(1);
            see("");
        end
        pick(0);
        ticks(3);

        // the mouse pointer: the key p shows it, over graphics and over text. It goes to the edges, where the screen
        // cuts it off. The PC changes its picture and a colour, and p hides it again.
        pick(5);
        send("p");  answer("p");
        @(negedge clk);                                 // in the middle, where all of it shows
        dut.u_report.ptr_u = 12'd500;  dut.u_report.ptr_v = 12'd300;
        ticks(2);
        if (dut.u_card.u_ptr.on !== 1'b1) fail("the key p doesn't show the pointer");
        see("gfx_pointer.ppm");
        if (ptr_values !== 16'hFFFF) fail($sformatf("the pointer's picture shows only some values: %b", ptr_values));
        @(negedge clk);                                 // near the top left corner, and going there
        dut.u_report.ptr_u = 12'd9;  dut.u_report.ptr_v = 12'd6;  dut.u_report.ptr_left = 1'b1;  dut.u_report.ptr_up = 1'b1;
        ticks(1);
        see("");
        if (p_x >= 0 || p_y >= 0) fail($sformatf("the pointer is at %0d, %0d, not at the top left", p_x, p_y));
        ticks(2);
        @(negedge clk);                                 // and near the bottom right
        dut.u_report.ptr_u = 12'd983;  dut.u_report.ptr_v = 12'd730;  dut.u_report.ptr_left = 1'b0;  dut.u_report.ptr_up = 1'b0;
        ticks(1);
        see("gfx_pointer_edge.ppm");
        if (p_x <= 1024 - 64 || p_y <= 768 - 64) fail($sformatf("the pointer is at %0d, %0d, not at the bottom right", p_x, p_y));
        ticks(2);
        if (edges !== 4'b1111) fail($sformatf("the pointer doesn't bounce off all four edges: %b", edges));
        pick(2);                                        // 16 bits per pixel, and a smaller screen than before
        ticks(1);
        see("");
        for (int j = 0; j < 32; j++) bytes[j] = (j < 16) ? 8'h33 : 8'hF3;
        command(8'h01, 24'hE60000 + 24'd640, 32);       // row 20 of its picture: colour 3, then inverting
        for (int j = 0; j < 32; j++) send(bytes[j]);
        answer("K");
        for (int j = 0; j < 8; j++) ptr_image[160 + j] = {bytes[4 * j], bytes[4 * j + 1], bytes[4 * j + 2], bytes[4 * j + 3]};
        command(8'h02, 24'hE60000 + 24'd640, 32);
        for (int j = 0; j < 32; j++) answer(bytes[j]);
        command(8'h01, 24'hE5014C, 4);  send(8'hAB); send(8'h12); send(8'h34); send(8'h56);  answer("K");     // colour 3
        ptr_colours[3] = 32'h00123456;
        command(8'h02, 24'hE5014C, 4);  answer(8'h00); answer(8'h12); answer(8'h34); answer(8'h56);
        ticks(1);
        see("");
        pick(0);                                        // over text
        @(negedge clk);
        dut.u_report.ptr_u = 12'd300;  dut.u_report.ptr_v = 12'd200;
        ticks(2);
        see("gfx_pointer_text.ppm");
        send("p");  answer("p");
        ticks(2);
        if (dut.u_card.u_ptr.on !== 1'b0) fail("the key p doesn't hide the pointer");
        see("");
        $display("  the mouse pointer: %0d of its pixels compared", ptr_pixels);

        // the report over the serial port. It's the page as it was at the start, though new numbers are due.
        answers.delete();
        send("r");
        while (!dut.u_serial.hold || dut.u_report.writing) @(posedge clk);
        for (int i = 0; i < 3200; i++) page[i] = dut.u_card.u_text.u_ram_text.mem[i][7:0];
        @(negedge clk);
        dut.u_report.frames = 4'd15;
        for (int row = 0; row < 25; row++) begin
            for (int col = 0; col < 80; col++) begin
                while (answers.size() == 0) @(posedge clk);
                if (answers[0] !== page[128 * row + col]) begin
                    fail($sformatf("the report's row %0d column %0d comes as %h", row, col, answers[0]));
                end
                void'(answers.pop_front());
            end
            answer(8'h0D);
            answer(8'h0A);
        end
        $display("  the keys, and the report over the serial port");

        // the PC's commands: bytes into graphics memory, the palette, text and the registers, and back
        pick(1);
        for (int i = 0; i < 8; i++) begin
            case (i)
                0: begin at = 24'h000000;  n0 = 64;  end
                1: begin at = 24'h123456;  n0 = 37;  end
                2: begin at = 24'hDFFFF1;  n0 = 15;  end
                3: begin at = 24'hE30000;  n0 = 299; end
                4: begin at = 24'hE05003;  n0 = 50;  end
                5: begin at = 24'h234567;  n0 = 1;   end
                6: begin at = 24'h345678;  n0 = 0;   end
                default: begin at = 24'h0FFFFD; n0 = 9; end
            endcase
            for (int j = 0; j < n0; j++) bytes[j] = $urandom;
            command(8'h01, at, n0);
            for (int j = 0; j < n0; j++) send(bytes[j]);
            answer("K");
            command(8'h02, at, n0);
            for (int j = 0; j < n0; j++) answer(bytes[j]);
        end
        command(8'h03, 24'h18, 4);  send(8'd70); send(8'd20); send(8'd3); send(8'd9);  answer("K");
        command(8'h04, 24'h16, 8);
        answer(0); answer(0); answer(8'd70); answer(8'd20); answer(8'd3); answer(8'd9); answer(0); answer(8'hCE);
        command(8'h03, 24'h18, 4);  send(8'd80); send(8'd25); send(8'd0); send(8'd20); answer("K");
        // a picture from the PC: one line of it in another place, with another PITCH
        command(8'h03, 24'h0C, 6);  send(8'h00); send(8'h10); send(8'h00); send(8'h00); send(8'h02); send(8'h80);  answer("K");
        if (dut.u_card.u_regs.r_start !== 20'h10000 || dut.u_card.u_regs.r_pitch !== 12'h028) fail("START and PITCH from the PC");
        pick(1);                                        // it all goes back, the palette too
        if (dut.u_card.u_regs.r_start !== 20'd0 || dut.u_card.u_regs.r_pitch !== 12'h080) fail("a new screen doesn't set START and PITCH");
        ticks(1);
        see("");
        // a command that breaks off is over after a second
        send(8'h01); send(8'h00); send(8'h00);
        #(SECOND * 10 + 100000);
        send("x");  answer("?");
        command(8'h01, 24'h200000, 4);  send(8'h11); send(8'h22);
        #(SECOND * 10 + 100000);
        send("x");  answer("?");
        command(8'h02, 24'h200000, 2);  answer(8'h11); answer(8'h22);
        // a burst while the report has the bus
        @(negedge clk);
        dut.u_report.frames = 4'd14;
        command(8'h01, 24'h210000, 250);
        for (int j = 0; j < 250; j++) send(8'(j * 7));
        answer("K");
        command(8'h02, 24'h210000, 250);
        for (int j = 0; j < 250; j++) answer(8'(j * 7));
        // a burst while the DDR3 stands still: the queue takes 16 bytes, and at least 30 more wait in the serial port
        command(8'h01, 24'h220000, 48);
        @(negedge clk);
        dut.u_ddr3.stall = 25000;                       // 250 us; the 48 bytes take 96
        for (int j = 0; j < 48; j++) send(8'(j * 5 + 1));
        if (dut.u_ddr3.stall == 0) fail("the DDR3 didn't stand still for the whole burst");
        for (int t = 0; answers.size() == 0 && t < 100_000; t++) @(posedge clk);
        if (answers.size() == 0) fail("no answer to a burst while the DDR3 stood still: bytes were lost");
        else begin
            answer("K");
            command(8'h02, 24'h220000, 48);
            for (int j = 0; j < 48; j++) answer(8'(j * 5 + 1));
        end
        $display("  the PC's commands: %0d bytes came back in all", rx_bytes);

        // time: hours, and the frame counter's LED
        @(negedge clk);
        dut.u_report.hours = 10'd123;  dut.u_report.minutes = 6'd59;  dut.u_report.seconds = 6'd59;
        dut.u_report.second_t = SECOND - 1;
        pick(0);
        report("124 hours");
        if (row_text(3, 19, 7) != " 124:00") fail($sformatf("after 123:59:59 comes %s", row_text(3, 19, 10)));
        k = led[7];
        ticks(32);
        if (led[7] === k[0]) fail("LED 7 doesn't change in 32 frames");

        // a new screen at any moment
        for (int i = 0; i < 12; i++) begin
            k = $urandom_range(6);
            send("0" + k);
            #($urandom_range(400_000));
            answers.delete();
            while (!dut.u_serial.shown || dut.u_serial.state != 4'd0) @(posedge clk);
            #(BIT * 110);
            answers.delete();
            now_screen = k;
        end
        ticks(2);
        see("");

        if (dut.wrong !== 32'd0) fail("the memory test found something in the end");
        errors += dut.u_ddr3.errors;
        $display("  %0d whole frames, %0d pixels; %0d reports; %0d rounds of the memory test", frames, pixels, reports, whole_rounds);
        $display("  %0d times, more than one part of the player wanted the bus at once; %0d clocks a write waited for room", contests, full);
        if (full == 0) fail("the write queue was never full");
        if (contests < 100) fail("the bus is hardly ever wanted by two at once, so its order isn't tested");
        if (errors == 0) $display("TB PASS (tb_gfx_test)");
        else             $display("TB FAIL (tb_gfx_test): %0d errors", errors);
        $finish;
    end
    function automatic void forget();
        wrongs = 0;
        wrong_seen = 0;
        hottest = degrees;
        for (int i = 0; i < 7; i++) begin t_fetch[i] = 0; t_read[i] = 0; t_late[i] = 0; t_frames[i] = 0; end
    endfunction

    initial begin
        #2s;
        $display("TB FAIL (tb_gfx_test): it never finished");
        $finish;
    end

endmodule

// ---- A stand-in for the one of Vivado's clock primitives that gfx_test_top.v still uses here ----
module BUFG (input wire I, output wire O);
    assign O = I;
endmodule
