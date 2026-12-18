// tb_testcard.v - checks video_timing.v and testcard.v: every pixel of whole frames, and every sync
//
// Revision 1, 17 Dec 2026. It prints TB PASS or TB FAIL. check-video.ps1 runs it.
//
// For each resolution it runs two frames and a bit, with a plain clock (no clock generator, no HDMI).
//   * The syncs are measured from the outside, as a display would, and compared with VESA's table.
//   * Every pixel is compared with a model that works out its colour from its position, by division.
//   * The first frame is also written to testcard_<width>.ppm, to look at.

`timescale 1ns / 1ps

module tb_testcard;

    reg clk = 1'b0;
    always #5 clk = ~clk;

    reg        rst = 1'b1;
    reg  [1:0] res = 2'd0;
    wire [10:0] x;
    wire [9:0]  y;
    wire        de, hsync, vsync, vblank, de_o, hs_o, vs_o;
    wire [7:0]  r, g, b;
    video_timing u_timing (.clk_pix(clk), .rst_pix(rst), .res(res), .x(x), .y(y), .de(de),
                           .hsync(hsync), .vsync(vsync), .vblank(vblank));
    testcard u_card (.clk_pix(clk), .rst_pix(rst), .res(res), .x(x), .y(y), .de(de), .hsync(hsync), .vsync(vsync),
                     .vblank(vblank), .red(r), .green(g), .blue(b), .de_out(de_o), .hsync_out(hs_o), .vsync_out(vs_o));

    integer px = 0, py = 0, frame = 0;                  // where a pixel belongs, counted from DE and the syncs only
    integer errors = 0;
    task fail(input [8*80:1] what, input integer got, input integer want);
        begin
            errors = errors + 1;
            if (errors <= 40) $display("FAIL, res %0d: %0s is %0d, not %0d (column %0d, line %0d, frame %0d)", res, what, got, want, px, py, frame);
        end
    endtask

    // ---- VESA's table ------------------------------------------------------------------------------------
    integer hv, hf, hs, hb, vv, vf, vs, vb, pol;       // visible, front porch, sync, back porch; sync level
    task table_for(input [1:0] which);
        case (which)
            2'd1:    begin hv = 800;  hf = 40; hs = 128; hb = 88;  vv = 600; vf = 1;  vs = 4; vb = 23; pol = 1; end
            2'd2:    begin hv = 1024; hf = 24; hs = 136; hb = 160; vv = 768; vf = 3;  vs = 6; vb = 29; pol = 0; end
            default: begin hv = 640;  hf = 16; hs = 96;  hb = 48;  vv = 480; vf = 10; vs = 2; vb = 33; pol = 0; end
        endcase
    endtask

    // ---- The picture, worked out from the position -----------------------------------------------------------
    // The ramps climb by a rounded slope, so now and then a level comes a pixel early: "ahead" is 1 for that.
    function [23:0] model(input integer mx, input integer my, input integer f, input integer ahead);
        integer band, line, bar, lvl, at;
        begin
            band = my * 8 / vv;
            line = my - band * vv / 8;
            bar  = mx * 8 / hv;
            lvl  = mx * 256 / hv + ahead;               // it would reach 256 just past the right edge
            if (lvl > 255) lvl = 255;
            at   = hv / 2 + (f % 256);
            if (mx == 0 || my == 0 || mx == hv - 1 || my == vv - 1) model = 24'hFFFFFF;
            else case (band)
                0, 1, 2: case (bar)
                    0: model = 24'hFFFFFF;  1: model = 24'hFFFF00;  2: model = 24'h00FFFF;  3: model = 24'h00FF00;
                    4: model = 24'hFF00FF;  5: model = 24'hFF0000;  6: model = 24'h0000FF;  default: model = 24'h000000;
                endcase
                3: model = {lvl[7:0], 16'h0000};
                4: model = {8'h00, lvl[7:0], 8'h00};
                5: model = {16'h0000, lvl[7:0]};
                6: model = {lvl[7:0], lvl[7:0], lvl[7:0]};
                default: begin
                    model = 24'h000000;
                    if (line >= 14 && line < 46) begin
                        if (mx >= 32 && mx < 64) model = 24'hFFFFFF;
                        if (mx >= 96 && mx < 128 && hv >= 800) model = 24'hFFFFFF;
                        if (mx >= 160 && mx < 192 && hv >= 1024) model = 24'hFFFFFF;
                        if (mx >= at && mx < at + 8) model = 24'hFFFFFF;
                    end
                end
            endcase
        end
    endfunction

    // ---- The display's side -------------------------------------------------------------------------------------
    integer pixels = 0, early = 0, lines = 0, frames = 0;
    integer t = 0, t_hs = -1, t_hs_end = 0, t_de = 0, t_de_end = -1, t_vs = -1, t_vs_end = 0, hs_since_vs = 0;
    integer t_vs_de = 0, t_last_de_end = 0, vblanks = 0;
    reg     hs_q = 1'b0, vs_q = 1'b0, de_q = 1'b0, first_line = 1'b0, run = 1'b0;
    reg [255:0] levels_r, levels_g, levels_b;           // which of the 256 levels have been seen
    integer file = 0;
    reg [23:0] want;
    wire hs_on = (hs_o == pol[0]);
    wire vs_on = (vs_o == pol[0]);

    always @(negedge clk) if (run) begin
        t = t + 1;
        // horizontal
        if (hs_on && !hs_q) begin
            if (t_hs >= 0 && t - t_hs != hv + hf + hs + hb) fail("a line's length", t - t_hs, hv + hf + hs + hb);
            if (t_de_end >= 0 && t_de_end > t_hs && t - t_de_end != hf) fail("the horizontal front porch", t - t_de_end, hf);
            t_hs = t;
            hs_since_vs = hs_since_vs + 1;
        end
        if (!hs_on && hs_q) begin
            if (t - t_hs != hs) fail("hsync's length", t - t_hs, hs);
            t_hs_end = t;
        end
        // vertical
        if (vs_on && !vs_q) begin
            if (!(hs_on && !hs_q)) fail("vsync's start, from the start of hsync,", 1, 0);
            if (t_vs >= 0) begin
                if (t - t_vs != (hv + hf + hs + hb) * (vv + vf + vs + vb)) fail("a frame's length", t - t_vs, (hv + hf + hs + hb) * (vv + vf + vs + vb));
                if (lines != vv) fail("the number of visible lines", lines, vv);
                // from the start of the last visible line to the start of vsync, less that line
                if ((t - (t_last_de_end - hv - hb - hs)) / (hv + hf + hs + hb) - 1 != vf) fail("the vertical front porch", (t - (t_last_de_end - hv - hb - hs)) / (hv + hf + hs + hb) - 1, vf);
                frames = frames + 1;
                frame = frame + 1;
            end
            t_vs = t;
            hs_since_vs = 0;
            lines = 0;
            py = 0;
            first_line = 1'b1;
        end
        if (!vs_on && vs_q) begin
            if (!(hs_on && !hs_q)) fail("vsync's end, from the start of hsync,", 1, 0);
            if (t - t_vs != vs * (hv + hf + hs + hb)) fail("vsync's length", t - t_vs, vs * (hv + hf + hs + hb));
            t_vs_end = t;
        end
        // visible
        if (de_o && !de_q) begin
            if (t - t_hs_end != hb) fail("the horizontal back porch", t - t_hs_end, hb);
            if (first_line && hs_since_vs != vs + vb) fail("lines from vsync to the picture", hs_since_vs, vs + vb);
            first_line = 1'b0;
            px = 0;
        end
        if (de_o) begin
            want = model(px, py, frame, 0);
            if ({r, g, b} !== want) begin
                if ({r, g, b} === model(px, py, frame, 1)) early = early + 1;
                else fail("a pixel (RGB as a number)", {r, g, b}, want);
            end
            if (py * 8 / vv == 3) levels_r[r] = 1'b1;
            if (py * 8 / vv == 4) levels_g[g] = 1'b1;
            if (py * 8 / vv == 5) levels_b[b] = 1'b1;
            if (frames == 0 && file != 0) $fwrite(file, "%c%c%c", r, g, b);
            pixels = pixels + 1;
            px = px + 1;
        end else begin
            if ({r, g, b} != 24'd0) fail("the colour outside the picture", {r, g, b}, 0);
            if (de_q) begin
                if (px != hv) fail("a visible line's length", px, hv);
                lines = lines + 1;
                py = py + 1;
                t_de_end = t;
                t_last_de_end = t;
            end
        end
        hs_q = hs_on;
        vs_q = vs_on;
        de_q = de_o;
    end
    always @(negedge clk) if (run && vblank) begin      // one clock, right after a frame's last pixel went in
        vblanks = vblanks + 1;
        if (!(lines == vv - 1 && px >= hv - 1)) fail("the line at which vblank comes", lines, vv - 1);
    end

    integer total = 0, k;
    initial begin
        for (k = 0; k < 3; k = k + 1) begin
            rst = 1'b1; run = 1'b0;
            res = k; table_for(res);
            levels_r = 0; levels_g = 0; levels_b = 0;
            t = 0; t_hs = -1; t_de_end = -1; t_vs = -1; hs_since_vs = 0; lines = 0; frames = 0; frame = 0; py = 0; vblanks = 0; early = 0; pixels = 0;
            hs_q = 1'b0; vs_q = 1'b0; de_q = 1'b0; first_line = 1'b0;
            repeat (20) @(posedge clk);
            if (hs_on || vs_on || de_o) fail("a sync or DE during reset", 1, 0);
            case (k)
                0: file = $fopen("testcard_640.ppm", "wb");
                1: file = $fopen("testcard_800.ppm", "wb");
                2: file = $fopen("testcard_1024.ppm", "wb");
            endcase
            $fwrite(file, "P6\n%0d %0d\n255\n", hv, vv);
            @(negedge clk); #1 rst = 1'b0; run = 1'b1;
            while (frames < 2 && t < 4 * (hv + hf + hs + hb) * (vv + vf + vs + vb)) @(posedge clk);
            repeat (3000) @(posedge clk);
            if (frames != 2) fail("the number of frames", frames, 2);
            if (vblanks != 2) fail("the number of vblank pulses", vblanks, 2);
            if (&levels_r !== 1'b1 || &levels_g !== 1'b1 || &levels_b !== 1'b1) fail("all 256 levels in each ramp", 0, 1);
            $fclose(file); file = 0;
            $display("  %0d x %0d: %0d pixels compared in 2 frames and a bit; on the ramps, %0d came one level early", hv, vv, pixels, early);
            total = total + pixels;
        end
        if (total < 2 * (640 * 480 + 800 * 600 + 1024 * 768)) fail("the number of pixels compared", total, 0);
        if (errors == 0) $display("TB PASS (tb_testcard)");
        else             $display("TB FAIL (tb_testcard): %0d errors", errors);
        $finish;
    end

endmodule
