// tb_textmode.sv - checks the text engine (textmode.v, vram32.v) and its registers (vidregs.v)
//
// Revision 1, 17 Dec 2026. It prints TB PASS or TB FAIL. check-video.ps1 runs it.
//
// Plain clocks, at the real speeds: no clock generator, no HDMI. Every visible pixel is compared with
// text_model.sv, and every sync with video_timing.v's. It checks, in this order:
//   * the memory: reads and writes of any bytes, the built-in font's protection, and the gaps in the map;
//   * the registers: each reads back, and a reset puts them back;
//   * the picture after power-up, before anything has been written: the test page in 80 x 25;
//   * whole frames in all three resolutions, with random text, fonts and registers, and each register at the
//     ends of its range. The registers for the next frame are always written in the middle of this one, which
//     has to finish with the old ones;
//   * blinking, and that a cursor shows at once when it moves;
//   * longwords written to the registers at the start of the vertical blank, byte by byte as the 68030 does
//     it: all four bytes have to act in the same frame;
//   * registers that are written without a pause: they have to wait, and not act in the middle of a picture.
// It writes three of its frames to textmode_*.ppm, to look at.

`timescale 1ns / 1ps

module tb_textmode;
    import text_types::*;
    text_model m ();

    // ---- Clocks and the design ------------------------------------------------------------------------------
    logic clk = 1'b0, clk_pix = 1'b0;
    realtime half = 19.853;                              // 25.185, 40 or 65 MHz
    always #5 clk = ~clk;
    initial forever begin #(half); clk_pix = ~clk_pix; end

    logic       rst = 1'b0, reg_we = 1'b0, rst_pix = 1'b1;
    logic [7:0] reg_addr = 8'd0, reg_wdata = 8'd0, reg_rdata;
    logic [1:0] res = 2'd0, res_out;
    logic [16:0] mem_addr = 17'd0;
    logic [3:0]  mem_we = 4'd0;
    logic [31:0] mem_wdata = 32'd0, mem_rdata;

    wire [10:0] x;
    wire [9:0]  y;
    wire        de, hsync, vsync, vblank, vblank_o, blank, de_o, hs_o, vs_o;
    wire [7:0]  border, t_cols, t_rows, t_left, t_top, t_first, t_height, sl_rows, cur_shape, cur_row, cur_col;
    wire [7:0]  red, green, blue;
    video_timing u_timing (.clk_pix(clk_pix), .rst_pix(rst_pix), .res(res), .x(x), .y(y), .de(de),
                           .hsync(hsync), .vsync(vsync), .vblank(vblank));
    vidregs u_regs (
        .clk(clk), .rst(rst), .we(reg_we), .addr(reg_addr), .wdata(reg_wdata), .rdata(reg_rdata), .res(res_out),
        .clk_pix(clk_pix), .rst_pix(rst_pix), .vblank(vblank_o), .blank(blank), .border(border), .t_cols(t_cols),
        .t_rows(t_rows), .t_left(t_left), .t_top(t_top), .t_first(t_first), .cur_shape(cur_shape), .cur_row(cur_row),
        .cur_col(cur_col), .t_height(t_height), .sl_rows(sl_rows));
    textmode #(.TEXT_FILE("text_page.hex"), .FONT_FILE("text_font.hex")) u_text (
        .clk(clk), .addr(mem_addr), .we(mem_we), .wdata(mem_wdata), .rdata(mem_rdata),
        .clk_pix(clk_pix), .rst_pix(rst_pix), .x(x), .de(de), .hsync(hsync), .vsync(vsync), .vblank(vblank),
        .blank(blank), .border(border), .t_cols(t_cols), .t_rows(t_rows), .t_left(t_left), .t_top(t_top),
        .t_first(t_first), .t_height(t_height), .sl_rows(sl_rows), .cur_shape(cur_shape), .cur_row(cur_row),
        .cur_col(cur_col), .red(red), .green(green), .blue(blue), .de_out(de_o),
        .hsync_out(hs_o), .vsync_out(vs_o), .vblank_out(vblank_o));

    int errors = 0;
    function automatic void fail(input string what);
        errors++;
        if (errors <= 40) $display("FAIL at %0.3f us: %s", $realtime / 1000.0, what);
        if (errors == 40) begin                         // that's enough to go on
            $display("TB FAIL (tb_textmode): stopped after 40 errors");
            $finish;
        end
    endfunction

    // ---- The display --------------------------------------------------------------------------------------------
    // It counts its place from DE and vsync only. "shown" is what the registers have to be for this frame.
    regs_t now = AFTER_RESET, shown = AFTER_RESET;      // as written; as this frame has to show them
    int    width, height, px = 0, py = 0, pixels = 0, frames_seen = 0;
    int    frame = 0, cursor_age = 0;                   // frames since the pixel side's reset, and since the cursor moved
    bit    compare = 1'b0, de_q = 1'b0;
    int    ppm = 0;
    bit    quick = 1'b0;                                // frames of a few lines only
    int    quick_lines = 2;
    always_comb case (res)
        2'd1:    begin width = 800;  height = 600; end
        2'd2:    begin width = 1024; height = 768; end
        default: begin width = 640;  height = 480; end
    endcase

    logic [23:0] want;
    logic [2:0]  in_d [6];                              // de, hsync and vsync as they went in, six clocks ago
    int          filled = 0;
    always @(negedge clk_pix) begin
        if (!rst_pix && filled >= 6 && {de_o, hs_o, vs_o} !== in_d[5]) fail("DE or a sync isn't six clocks behind the timing");
        for (int i = 5; i > 0; i--) in_d[i] = in_d[i-1];
        in_d[0] = {de, hsync, vsync};
        filled  = rst_pix ? 0 : filled + 1;
        if (compare) begin
            if (de_o) begin
                want = m.pixel(shown, px, py, (frame / 16) % 2, (cursor_age / 16) % 2);
                if ({red, green, blue} !== want)
                    fail($sformatf("column %0d, line %0d of frame %0d is %h, not %h", px, py, frame, {red, green, blue}, want));
                if (ppm != 0) $fwrite(ppm, "%c%c%c", red, green, blue);
                pixels++;
                px++;
            end else begin
                if ({red, green, blue} !== 24'h000000) fail("there's a colour outside the picture");
                if (de_q) begin
                    if (px != width) fail($sformatf("line %0d has %0d pixels", py, px));
                    px = 0;
                    py++;
                end
            end
        end
        de_q = de_o;
    end

    // The frame has ended: what the next one shows is decided now. The registers are written well before this,
    // except where the test says otherwise.
    always @(posedge clk_pix) if (vblank && !rst_pix) begin
        repeat (8) @(negedge clk_pix);                  // until the last pixel is out
        if (compare && !quick && py != height) fail($sformatf("a frame has %0d lines", py));
        if (ppm != 0) begin $fclose(ppm); ppm = 0; end
        py = 0;
        px = 0;
        frame++;
        frames_seen++;
        cursor_age = ({now.shape[5], now.crow, now.ccol} != {shown.shape[5], shown.crow, shown.ccol}) ? 0 : cursor_age + 1;
        shown = now;
    end

    // Quick frames: a few visible lines, then straight to the last one. Blank lines are skipped too.
    always @(negedge clk_pix) if (quick && !rst_pix && u_timing.h == 11'd20) begin
        if (u_timing.v == u_timing.v_start + quick_lines) u_timing.v = u_timing.v_end - 10'd1;
        else if (u_timing.v == u_timing.v_sync + 10'd2)   u_timing.v = u_timing.v_start - 10'd1;
    end

    // ---- The 68030 ------------------------------------------------------------------------------------------------
    task automatic wr_reg(input logic [7:0] at, input logic [7:0] data);
        @(posedge clk); #1;
        reg_we = 1'b1; reg_addr = at; reg_wdata = data;
        @(posedge clk); #1;
        reg_we = 1'b0;
        case (at)
            8'h08: now.mode   = data;    8'h09: now.border = data;
            8'h18: now.cols   = data;    8'h19: now.rows   = data;
            8'h1A: now.left   = data;    8'h1B: now.top    = data;
            8'h1C: now.first  = data;    8'h1D: now.shape  = data;
            8'h1E: now.crow   = data;    8'h1F: now.ccol   = data;
            8'h20: now.height = data;    8'h21: now.status = data;
            default: ;
        endcase
    endtask
    task automatic rd_reg(input logic [7:0] at, input logic [7:0] expected);
        @(posedge clk); #1;
        reg_addr = at;
        repeat (2) @(posedge clk);
        if (reg_rdata !== expected) fail($sformatf("register %h reads %h, not %h", at, reg_rdata, expected));
        #1;
    endtask
    task automatic all_regs(input regs_t r);
        wr_reg(8'h08, r.mode);  wr_reg(8'h09, r.border); wr_reg(8'h18, r.cols);  wr_reg(8'h19, r.rows);
        wr_reg(8'h1A, r.left);  wr_reg(8'h1B, r.top);    wr_reg(8'h1C, r.first); wr_reg(8'h1D, r.shape);
        wr_reg(8'h1E, r.crow);  wr_reg(8'h1F, r.ccol);   wr_reg(8'h20, r.height); wr_reg(8'h21, r.status);
    endtask
    task automatic wr_mem(input int at, input logic [3:0] bytes, input logic [31:0] data);
        @(posedge clk); #1;
        mem_we = bytes; mem_addr = at; mem_wdata = data;
        m.write(at, bytes, data);
        @(posedge clk); #1;
        mem_we = 4'd0;
    endtask
    int reads = 0;
    task automatic rd_mem(input int at);
        logic [31:0] expected;
        @(posedge clk); #1;
        mem_addr = at;
        expected = m.read(at);
        repeat (2) @(posedge clk);
        #1;                                             // two clocks after the address
        if (mem_rdata !== expected) fail($sformatf("longword %h reads %h, not %h", at, mem_rdata, expected));
        reads++;
    endtask

    // ---- Helpers -----------------------------------------------------------------------------------------------------
    task automatic new_resolution(input int r);         // as pixclk.v does it: reset, and the new speed
        compare = 1'b0;
        rst_pix = 1'b1;
        #100;
        res  = r;
        half = (r == 1) ? 12.5 : (r == 2) ? 7.692 : 19.853;
        #700;
        @(posedge clk_pix); #1;
        px = 0; py = 0; frame = 0; cursor_age = 0;
        rst_pix = 1'b0;
        shown   = now;
        compare = 1'b1;
    endtask
    task automatic frames(input int n);                 // wait until n more frames have ended
        int until_then;
        until_then = frames_seen + n;
        while (frames_seen < until_then) @(negedge clk_pix);
    endtask
    task automatic middle;                              // somewhere in the visible part of a frame
        int line;
        line = $urandom_range(height / 4, height - 4);
        while (!(de_o && py >= line)) @(negedge clk_pix);
    endtask
    function automatic logic [31:0] any_cell;
        logic [31:0] c;
        c = $urandom;
        if ($urandom_range(3) != 0) c[31] = 1'b0;       // fewer block cursors
        return c;
    endfunction
    function automatic regs_t any_regs;
        regs_t r;
        r.mode   = {($urandom_range(15) == 0), 1'b0, res, 4'd0};
        r.border = $urandom;
        r.height = ($urandom_range(3) == 0) ? $urandom_range(0, 40) : ($urandom_range(1) ? 16 : 8);
        r.left   = ($urandom_range(1) == 0) ? 0 : $urandom_range(0, width / 8);
        r.cols   = ($urandom_range(2) == 0) ? width / 8 : $urandom_range(0, 135);
        r.top    = ($urandom_range(2) == 0) ? 0 : $urandom_range(0, 60);
        r.rows   = ($urandom_range(7) == 0) ? 0 : $urandom_range(1, 64);
        r.status = ($urandom_range(2) == 0) ? 0 : $urandom_range(0, 9);
        r.first  = $urandom;
        r.shape  = {($urandom_range(7) != 0), 7'($urandom)};
        if ($urandom_range(1)) r.shape[4:0] = $urandom_range(0, 15);
        if ($urandom_range(5) == 0) begin               // anything at all
            r.left = $urandom; r.cols = $urandom; r.top = $urandom_range(0, 160); r.rows = $urandom; r.status = $urandom;
        end
        // the cursor: mostly somewhere that shows
        r.ccol   = $urandom_range(0, (r.cols == 0) ? 0 : (r.cols < 128) ? r.cols : 127);
        r.crow   = r.shape[5] ? $urandom_range(0, 8) : 8'(r.first + $urandom_range(0, 24));
        return r;
    endfunction
    function automatic regs_t edges(input int n, input regs_t r);       // registers at the ends of their ranges
        r.mode[7] = 1'b0;
        case (n)
            0: begin r.height = 0;   r.rows = 200; r.status = 8;   r.top = 1;  r.left = 0; r.cols = 80; end
            1: begin r.height = 1;   r.rows = 255; r.status = 255; r.top = 0;  r.left = 0; r.cols = 80; end
            2: begin r.height = 255; r.rows = 1;   r.status = 1;   r.top = 0;  r.left = 0; r.cols = 80; end
            3: begin r.height = 16;  r.rows = 0;   r.status = 8;   r.top = 0;  r.left = 1; r.cols = 78; end
            4: begin r.height = 16;  r.rows = 30;  r.status = 0;   r.top = 0;  r.left = 0; r.cols = 0;  end
            5: begin r.height = 16;  r.rows = 30;  r.status = 0;   r.top = 255; r.left = 0; r.cols = 80; end
            6: begin r.height = 16;  r.rows = 30;  r.status = 0;   r.top = 0;  r.left = 255; r.cols = 255; end
            7: begin r.height = 16;  r.rows = 0;   r.status = 0;   r.top = 0;  r.left = 0; r.cols = 80; end
            8: begin r.height = 16;  r.rows = 1;   r.status = 1;   r.top = 119; r.left = 79; r.cols = 1; end
            default: begin r.height = 17; r.rows = 14; r.status = 2; r.top = 120; r.left = 2; r.cols = 77; r.first = 255; end
        endcase
        return r;
    endfunction
    task automatic picture(input string name);          // the next whole frame goes to a file
        while (ppm != 0 || py != 0 || de_o) @(negedge clk_pix);
        ppm = $fopen(name, "wb");
        $fwrite(ppm, "P6\n%0d %0d\n255\n", width, height);
    endtask

    // ---- The test ----------------------------------------------------------------------------------------------------------
    int total = 0, old_ones = 0, new_ones = 0, at, whole;
    logic [7:0] k;
    regs_t r;
    initial begin

        // the picture after power-up
        new_resolution(0);
        picture("textmode_power_up.ppm");
        frames(1);
        if (pixels != 640 * 480) fail("the first frame isn't whole");
        $display("  after power-up: the test page, %0d pixels compared", pixels);
        total = pixels;

        // the registers: every offset, and a reset
        for (int i = 0; i < 256; i++) begin
            logic [7:0] was;
            case (i)
                8'h18: was = 80;  8'h19: was = 25;  8'h1B: was = 20;  8'h1D: was = 8'hCE;  8'h20: was = 16;
                default: was = 0;
            endcase
            rd_reg(i, was);
        end
        if (res_out !== 2'd0) fail("the resolution isn't 0 after power-up");
        for (int i = 0; i < 256; i++) wr_reg(i, 8'(i * 37 + 91));
        for (int i = 0; i < 256; i++)
            rd_reg(i, (i == 8 || i == 9 || (i >= 8'h18 && i <= 8'h21)) ? 8'(i * 37 + 91) : 8'h00);
        if (res_out !== 2'(8'(8 * 37 + 91) >> 4)) fail("the resolution isn't MODE's bits 5-4");
        @(posedge clk); #1 rst = 1'b1;
        @(posedge clk); #1 rst = 1'b0;
        now = AFTER_RESET;
        rd_reg(8'h08, 0);  rd_reg(8'h09, 0);  rd_reg(8'h18, 80); rd_reg(8'h19, 25); rd_reg(8'h1A, 0);  rd_reg(8'h1B, 20);
        rd_reg(8'h1C, 0);  rd_reg(8'h1D, 8'hCE); rd_reg(8'h1E, 0); rd_reg(8'h1F, 0); rd_reg(8'h20, 16); rd_reg(8'h21, 0);

        // the memory, while the screen is on: any bytes of any longword, in the gaps too
        compare = 1'b0;
        for (int i = 0; i < 20000; i++) begin
            case ($urandom_range(7))
                0, 1, 2: at = $urandom_range(32767);
                3, 4:    at = 32768 + $urandom_range(8191);
                5:       at = 65536 + $urandom_range(1023);
                6:       at = 32768 + $urandom_range(1023);     // font 0
                default: at = $urandom_range(131071);
            endcase
            wr_mem(at, $urandom, $urandom);
            rd_mem(($urandom_range(3) == 0) ? at : (i % 5 == 0) ? $urandom_range(131071) : at ^ (1 << $urandom_range(16)));
        end
        // every longword of all three, and the edges of the gaps
        for (int i = 0; i < 32768; i++) wr_mem(i, 4'hF, any_cell());
        for (int i = 33792; i < 40960; i++) wr_mem(i, 4'hF, $urandom);
        for (int i = 65536; i < 66560; i++) wr_mem(i, 4'hF, any_cell());
        for (int i = 0; i < 41000; i++) rd_mem(i);
        for (int i = 65500; i < 66600; i++) rd_mem(i);
        $display("  memory: %0d longwords read back", reads);

        // whole frames, in each resolution
        for (int q = 0; q < 3; q++) begin
            int n;
            n = (q == 0) ? 20 : (q == 1) ? 10 : 8;
            pixels = 0;
            new_resolution(q);
            all_regs(any_regs());
            shown = now;                                // in good time for the first frame
            for (int f = 0; f < n; f++) begin
                // new text while nothing is drawn, new registers while something is
                for (int i = 0; i < 400; i++) wr_mem($urandom_range(32767), $urandom, any_cell());
                for (int i = 0; i < 40; i++)  wr_mem(65536 + $urandom_range(1023), $urandom, any_cell());
                for (int i = 0; i < 40; i++)  wr_mem(33792 + $urandom_range(7167), $urandom, $urandom);
                r = any_regs();
                if (q == 0 && f < 10) r = edges(f, r);
                if (f == n - 2) begin                   // the last one fills the screen, with a status line if there's room for one
                    r = AFTER_RESET;
                    r.mode = {2'b00, res, 4'd0};
                    r.cols = width / 8;
                    r.rows = height / 16;
                    r.top  = (height % 16) / 4;
                    r.first = 8'd250;
                    r.shape = 8'h80;
                    r.crow  = 8'd2;
                    r.ccol  = width / 8 - 1;
                    if (q != 0) begin r.rows = r.rows - 1; r.status = 1; end
                end
                middle();
                all_regs(r);
                if (f == n - 2) begin
                    frames(1);
                    picture($sformatf("textmode_%0d.ppm", width));
                end else frames(1);
            end
            if (pixels != n * width * height) fail($sformatf("%0d pixels compared, not %0d", pixels, n * width * height));
            $display("  %0d x %0d: %0d frames, %0d pixels compared", width, height, n, pixels);
            total += pixels;
        end

        // blinking: short frames, with the cursor and blinking cells in their 20 lines
        quick = 1'b1;
        quick_lines = 19;
        new_resolution(0);
        r = AFTER_RESET;
        r.top = 0; r.first = 8'd9; r.crow = 8'd9; r.ccol = 8'd5; r.shape = 8'hC2; r.status = 1;
        all_regs(r);
        shown = now;
        for (int i = 0; i < 80; i++) wr_mem(9 * 128 + i, 4'hF, {i[2:0], 5'd0, 8'(i * 41), 8'(i * 77), 8'h5A});
        pixels = 0;
        frames(25);
        wr_reg(8'h1F, 8'd40);                           // it moves while it's off
        frames(40);
        wr_reg(8'h1C, 8'd8);                            // scrolling doesn't move it: it goes on blinking, in the second row
        frames(40);
        wr_reg(8'h1C, 8'd9);
        wr_reg(8'h1D, 8'hE2);                           // into the status line, which isn't in these lines
        frames(5);
        wr_reg(8'h1D, 8'hC2);
        frames(40);
        wr_reg(8'h1D, 8'h82);                           // steady
        frames(40);
        $display("  blinking: %0d frames, %0d pixels compared", frame, pixels);
        total += pixels;

        // Longwords across the start of the vertical blank: four bytes, 0.35 to 0.40 us apart
        compare = 1'b0;
        quick_lines = 1;
        all_regs(AFTER_RESET);
        frames(2);
        for (int i = 0; i < 600; i++) begin
            logic [7:0] base;
            real        gap;
            k    = 8'(i + 1);
            base = (i % 2) ? 8'h1C : 8'h18;
            gap  = 350.0 + $urandom_range(50);
            wr_reg(base, 8'(i));   wr_reg(base + 1, 8'(i));  wr_reg(base + 2, 8'(i)); wr_reg(base + 3, 8'(i));      // all old
            frames(1);
            while (!(u_timing.v == u_timing.v_end - 10'd1 && u_timing.h == 11'd700)) @(negedge clk_pix);
            // the blank starts 3.3 us from here
            #($urandom_range(4500));
            for (int j = 0; j < 4; j++) begin wr_reg(base + j, k); #(gap - 11.0); end
            while (!de) @(negedge clk_pix);
            whole = (i % 2) ? {t_first, cur_shape, cur_row, cur_col} : {t_cols, t_rows, t_left, t_top};
            if (whole == {4{k}})         new_ones++;
            else if (whole == {4{8'(i)}}) old_ones++;
            else fail($sformatf("a longword was split between two frames: %h", whole));
        end
        if (old_ones < 50 || new_ones < 50) fail("the longwords didn't fall on both sides of the blank");
        $display("  600 longwords written across the start of the blank: %0d acted in that frame, %0d in the next", new_ones, old_ones);

        // Registers written without a pause through a whole vertical blank
        quick = 1'b0;
        all_regs(AFTER_RESET);
        frames(1);
        wr_reg(8'h1C, 8'd77);
        while (!vblank) @(negedge clk_pix);
        while (!de) begin wr_reg(8'h09, 8'h55); #500; end
        if (t_first !== 8'd0) fail("the registers acted without a pause");
        while (!vblank) begin
            @(negedge clk_pix);
            if (t_first !== 8'd0) begin fail("the registers acted in the middle of a picture"); break; end
        end
        while (!de) @(negedge clk_pix);
        if (t_first !== 8'd77 || border !== 8'h55) fail("the registers didn't act at the next blank");

        $display("  %0d pixels compared in all", total);
        if (errors == 0) $display("TB PASS (tb_textmode)");
        else             $display("TB FAIL (tb_textmode): %0d errors", errors);
        $finish;
    end

    initial begin
        #2_000_000_000;
        $display("TB FAIL (tb_textmode): it never finished");
        $finish;
    end

endmodule
