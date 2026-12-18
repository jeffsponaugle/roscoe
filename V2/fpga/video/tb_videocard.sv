// tb_videocard.sv - checks the video card's logic (videocard.v and everything in it) from the 68030 to the pixels
//
// Revision 2, 18 Dec 2026. It prints TB PASS or TB FAIL. check-video.ps1 runs it.
//   Revision 2: for videocard.v's revision 2. The picture comes a clock later, through pointer.v, and the accesses
//   keep out of the blitter's and the pointer's places, which tb_blit.sv and tb_pointer.sv check.
//   Revision 1, 17 Dec 2026.
//
// The clocks run at their real speeds, with ddr3_standin.sv in the place of AMD's controller. Every visible pixel
// is compared with card_model.sv, and every sync with video_timing.v's. Each line has to be asked for a whole line
// before it's due, and text may ask for none. It checks, in this order:
//   * the time before the DDR3 is ready: text works, graphics memory reads 0 and drops writes, and graphics are
//     black. Then it becomes ready in the middle of a frame;
//   * the registers: each reads back, a reset puts them back, START takes its four bytes together, and the two
//     longest times hold their low byte and can be cleared;
//   * the memory: any bytes, all over the 16 MB window and at the edges of each part;
//   * whole frames in all three resolutions and all modes, at both depths, with any START and PITCH and at the
//     ends of their ranges. Meanwhile the 68030 reads and writes at the slot's full speed, and sets up the
//     registers for the next frame;
//   * longwords written to the registers around the start of the vertical blank: they're never split;
//   * registers written without a pause: they wait, and don't act in the middle of a picture;
//   * a DDR3 that stalls: STATUS says that a line came late, and the picture is right again two lines later.
// It writes a few frames to card_*.ppm, to look at.

`timescale 1ns / 1ps

module tb_videocard;
    import text_types::*;
    import card_types::*;
    card_model m ();

    // ---- Clocks, the controller and the design ---------------------------------------------------------------
    logic clk100 = 1'b0, clk_pix = 1'b0, sys_rst = 1'b1;
    realtime half = 19.853;                             // 25.185, 40 or 65 MHz
    always #5 clk100 = ~clk100;
    initial forever begin #(half); clk_pix = ~clk_pix; end

    wire         clk, rst, ready;
    wire         app_en, app_rdy, app_wdf_wren, app_wdf_rdy, app_rd_data_valid;
    wire [2:0]   app_cmd;
    wire [27:0]  app_addr;
    wire [127:0] app_wdf_data, app_rd_data;
    wire [15:0]  app_wdf_mask, dq;
    wire [1:0]   dqs_p, dqs_n;
    ddr3_pt ddr (
        .ddr3_dq(dq), .ddr3_dqs_p(dqs_p), .ddr3_dqs_n(dqs_n), .ddr3_addr(), .ddr3_ba(), .ddr3_ras_n(), .ddr3_cas_n(),
        .ddr3_we_n(), .ddr3_reset_n(), .ddr3_ck_p(), .ddr3_ck_n(), .ddr3_cke(), .ddr3_cs_n(), .ddr3_dm(), .ddr3_odt(),
        .app_rd_data_end(), .app_sr_active(), .app_ref_ack(), .app_zq_ack(), .device_temp(), .clk_ref_i(1'b0),
        .app_sr_req(1'b0), .app_ref_req(1'b0), .app_zq_req(1'b0),
        .sys_clk_i(clk100), .sys_rst(sys_rst), .ui_clk(clk), .ui_clk_sync_rst(rst), .init_calib_complete(ready),
        .app_addr(app_addr), .app_cmd(app_cmd), .app_en(app_en), .app_rdy(app_rdy),
        .app_wdf_data(app_wdf_data), .app_wdf_end(app_wdf_wren), .app_wdf_mask(app_wdf_mask),
        .app_wdf_wren(app_wdf_wren), .app_wdf_rdy(app_wdf_rdy),
        .app_rd_data(app_rd_data), .app_rd_data_valid(app_rd_data_valid));

    logic        mem_rd = 1'b0, mem_wr = 1'b0, reg_rst = 1'b0, reg_we = 1'b0, reg_re = 1'b0;
    logic [23:2] mem_addr = '0;
    logic [3:0]  mem_be = '0;
    logic [31:0] mem_wdata = '0;
    logic [7:0]  reg_addr = '0, reg_wdata = '0;
    wire         mem_room, mem_valid, vblank_start, line_late;
    wire  [31:0] mem_rdata;
    wire  [7:0]  reg_rdata;
    logic        pix_stable = 1'b0, display = 1'b0, rst_pix = 1'b1;
    logic [1:0]  res_pix = 2'd0;
    wire  [1:0]  res;
    wire  [7:0]  red, green, blue;
    wire         de, hsync, vsync;
    videocard #(.TEXT_FILE("text_page.hex"), .FONT_FILE("text_font.hex"), .PALETTE_FILE("palette.hex")) dut (
        .clk(clk), .rst(rst), .ddr_ready(ready), .mem_rd(mem_rd), .mem_wr(mem_wr), .mem_addr(mem_addr), .mem_be(mem_be),
        .mem_wdata(mem_wdata), .mem_room(mem_room), .mem_valid(mem_valid), .mem_rdata(mem_rdata),
        .reg_rst(reg_rst), .reg_we(reg_we), .reg_re(reg_re), .reg_addr(reg_addr), .reg_wdata(reg_wdata), .reg_rdata(reg_rdata),
        .pix_stable(pix_stable), .display(display), .res(res), .vblank_start(vblank_start), .line_late(line_late),
        .blit_done(),
        .app_en(app_en), .app_cmd(app_cmd), .app_addr(app_addr), .app_rdy(app_rdy), .app_wdf_wren(app_wdf_wren),
        .app_wdf_data(app_wdf_data), .app_wdf_mask(app_wdf_mask), .app_wdf_rdy(app_wdf_rdy),
        .app_rd_data_valid(app_rd_data_valid), .app_rd_data(app_rd_data),
        .clk_pix(clk_pix), .rst_pix(rst_pix), .res_pix(res_pix), .red(red), .green(green), .blue(blue), .de(de),
        .hsync(hsync), .vsync(vsync));

    int errors = 0;
    function automatic void fail(input string what);
        errors++;
        if (errors <= 40) $display("FAIL at %0.3f us: %s", $realtime / 1000.0, what);
        if (errors == 40) begin                         // that's enough to go on
            $display("TB FAIL (tb_videocard): stopped after 40 errors");
            $finish;
        end
    endfunction

    // ---- The display ---------------------------------------------------------------------------------------------
    card_regs_t now = CARD_AFTER_RESET, shown = CARD_AFTER_RESET;       // as written; as this frame has to show them
    int   width, height, px = 0, py = 0, pixels = 0, frames_seen = 0, frame = 0, cursor_age = 0;
    bit   compare = 1'b0, de_q = 1'b0, black = 1'b0, quick = 1'b0;
    int   skip_until = 0;                               // lines before this one aren't compared
    int   ppm = 0, late = 0, blanks = 0;
    always_comb case (res_pix)
        2'd1:    begin width = 800;  height = 600; end
        2'd2:    begin width = 1024; height = 768; end
        default: begin width = 640;  height = 480; end
    endcase
    always @(posedge clk) begin
        if (line_late)    late++;
        if (vblank_start) blanks++;
    end

    realtime     asked_at [2];                          // when the last line for each buffer was asked for
    logic        req_q = 1'b0;
    logic [23:0] want;
    logic [2:0]  in_d [8];                              // de, hsync and vsync as the timing gave them, eight clocks ago
    int          filled = 0;
    always @(negedge clk_pix) begin
        if (!rst_pix && filled >= 8 && {de, hsync, vsync} !== in_d[7]) fail("DE or a sync isn't eight clocks behind the timing");
        for (int i = 7; i > 0; i--) in_d[i] = in_d[i-1];
        in_d[0] = {dut.u_timing.de, dut.u_timing.hsync, dut.u_timing.vsync};
        filled  = rst_pix ? 0 : filled + 1;
        if (dut.line_req !== req_q) begin
            req_q = dut.line_req;
            asked_at[dut.line_buf] = $realtime;
            if (dut.graphics !== 1'b1) fail("text asks for a line");
        end
        if (compare) begin
            if (de) begin
                if (!de_q && !quick && dut.graphics && $realtime - asked_at[py % 2] < ((res_pix == 1) ? 1056 : (res_pix == 2) ? 1344 : 800) * 2.0 * half)
                    fail($sformatf("line %0d was asked for only %0.1f us before its first pixel", py, ($realtime - asked_at[py % 2]) / 1000.0));
                if (py >= skip_until) begin
                    want = black ? 24'd0 : m.pixel(shown, px, py, (frame / 16) % 2, (cursor_age / 16) % 2);
                    if ({red, green, blue} !== want)
                        fail($sformatf("column %0d, line %0d of frame %0d is %h, not %h", px, py, frame, {red, green, blue}, want));
                    pixels++;
                end
                if (ppm != 0) $fwrite(ppm, "%c%c%c", red, green, blue);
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
        de_q = de;
    end

    // The frame has ended: what the next one shows is decided now.
    always @(posedge clk_pix) if (dut.u_timing.vblank && !rst_pix) begin
        repeat (10) @(negedge clk_pix);                 // until the last pixel is out
        if (compare && !quick && py != height) fail($sformatf("a frame has %0d lines", py));
        if (ppm != 0) begin $fclose(ppm); ppm = 0; end
        py = 0;  px = 0;
        skip_until = 0;
        frame++;
        frames_seen++;
        cursor_age = ({now.t.shape[5], now.t.crow, now.t.ccol} != {shown.t.shape[5], shown.t.crow, shown.t.ccol}) ? 0 : cursor_age + 1;
        shown = now;
    end

    // Quick frames: one visible line, then straight to the last one
    always @(negedge clk_pix) if (quick && !rst_pix && dut.u_timing.h == 11'd20) begin
        if (dut.u_timing.v == dut.u_timing.v_start + 10'd1)    dut.u_timing.v = dut.u_timing.v_end - 10'd1;
        else if (dut.u_timing.v == dut.u_timing.v_sync + 10'd2) dut.u_timing.v = dut.u_timing.v_start - 10'd3;
    end

    // ---- The 68030 ------------------------------------------------------------------------------------------------
    // pace: clocks of 10 ns from the start of one access to the next, at least. The slot's fastest is 31.
    int  pace = 1, last = 0, clocks = 0, longest = 0;
    logic [7:0] start_byte [3];
    always @(posedge clk) clocks++;
    semaphore bus = new(1);                             // one access at a time
    task automatic turn;
        bus.get();
        while (clocks - last < pace) @(posedge clk);
        #0.5;
        last = clocks;
    endtask
    task automatic wr_reg(input logic [7:0] at, input logic [7:0] data);
        turn();
        reg_we = 1'b1;  reg_addr = at;  reg_wdata = data;
        @(posedge clk); #0.5;
        reg_we = 1'b0;  reg_addr = $urandom;  reg_wdata = $urandom;
        case (at)
            8'h08: now.t.mode   = data;    8'h09: now.t.border = data;
            8'h0D: start_byte[0] = data;   8'h0E: start_byte[1] = data;
            8'h0F: now.start    = kept_start({8'h00, start_byte[0], start_byte[1], data});
            8'h10: now.pitch    = kept_pitch({data, now.pitch[7:0]});
            8'h11: now.pitch    = kept_pitch({now.pitch[15:8], data});
            8'h18: now.t.cols   = data;    8'h19: now.t.rows   = data;
            8'h1A: now.t.left   = data;    8'h1B: now.t.top    = data;
            8'h1C: now.t.first  = data;    8'h1D: now.t.shape  = data;
            8'h1E: now.t.crow   = data;    8'h1F: now.t.ccol   = data;
            8'h20: now.t.height = data;    8'h21: now.t.status = data;
            default: ;
        endcase
        bus.put();
    endtask
    task automatic get_reg(input logic [7:0] at, output logic [7:0] data);
        turn();
        reg_re = 1'b1;  reg_addr = at;
        @(posedge clk); #0.5;
        data = reg_rdata;
        reg_re = 1'b0;
        if ($urandom_range(1)) reg_addr = $urandom;     // or it stays
        bus.put();
    endtask
    task automatic rd_reg(input logic [7:0] at, input logic [7:0] expected);
        logic [7:0] got;
        get_reg(at, got);
        if (got !== expected) fail($sformatf("register %h reads %h, not %h", at, got, expected));
    endtask
    task automatic all_regs(input card_regs_t r);
        wr_reg(8'h08, r.t.mode);  wr_reg(8'h09, r.t.border);
        wr_reg(8'h0C, r.start[31:24]); wr_reg(8'h0D, r.start[23:16]); wr_reg(8'h0E, r.start[15:8]); wr_reg(8'h0F, r.start[7:0]);
        wr_reg(8'h10, r.pitch[15:8]);  wr_reg(8'h11, r.pitch[7:0]);
        wr_reg(8'h18, r.t.cols);  wr_reg(8'h19, r.t.rows);  wr_reg(8'h1A, r.t.left);   wr_reg(8'h1B, r.t.top);
        wr_reg(8'h1C, r.t.first); wr_reg(8'h1D, r.t.shape); wr_reg(8'h1E, r.t.crow);   wr_reg(8'h1F, r.t.ccol);
        wr_reg(8'h20, r.t.height); wr_reg(8'h21, r.t.status);
    endtask

    // Out of the blitter's and the pointer's places, 0xE50000-0xE6FFFF: card_model.sv knows nothing of them. A write
    // there could show the pointer, or start a blit.
    function automatic logic [23:2] away(input logic [23:2] at);
        return (at >= 22'h394000 && at < 22'h39C000) ? at ^ 22'h010000 : at;
    endfunction

    int writes = 0, reads = 0;
    task automatic wr_mem(input logic [23:2] at, input logic [3:0] bytes, input logic [31:0] data);
        turn();
        mem_addr = at;
        #0.1;
        while (!mem_room) begin @(posedge clk); #0.5; end
        mem_wr = 1'b1;  mem_be = bytes;  mem_wdata = data;
        m.write(at, bytes, data, ready);
        @(posedge clk); #0.5;
        mem_wr = 1'b0;  mem_addr = $urandom;  mem_be = $urandom;  mem_wdata = $urandom;
        writes++;
        bus.put();
    endtask
    task automatic rd_mem(input logic [23:2] at);
        logic [31:0] expected;
        int n;
        turn();
        mem_rd = 1'b1;  mem_addr = at;
        expected = m.read(at, ready);
        @(posedge clk); #0.5;
        mem_rd = 1'b0;  mem_addr = $urandom;
        n = 1;
        while (!mem_valid) begin
            @(posedge clk); #0.5;
            n++;
            if (n > 10000) begin fail("a read is never answered"); bus.put(); return; end
        end
        if (mem_rdata !== expected) fail($sformatf("address %h reads %h, not %h", {at, 2'b00}, mem_rdata, expected));
        if (at[23:21] == 3'b111 && n != 2) fail($sformatf("a read outside graphics memory takes %0d clocks", n));
        if (n > longest) longest = n;
        reads++;
        @(posedge clk); #0.5;
        if (mem_valid !== 1'b0) fail("mem_valid is more than one clock long");
        last = clocks;
        bus.put();
    endtask

    // ---- Helpers -------------------------------------------------------------------------------------------------------
    task automatic new_resolution(input int r);         // as pixclk.v does it: reset, and the new speed
        compare = 1'b0;
        rst_pix = 1'b1;
        #100;
        res_pix = r;
        half = (r == 1) ? 12.5 : (r == 2) ? 7.692 : 19.853;
        #700;
        @(posedge clk_pix); #1;
        px = 0; py = 0; frame = 0; cursor_age = 0; skip_until = 0;
        rst_pix = 1'b0;
        shown   = now;
        compare = 1'b1;
    endtask
    task automatic frames(input int n);                 // until n more frames have ended
        int until_then;
        until_then = frames_seen + n;
        while (frames_seen < until_then) @(negedge clk_pix);
    endtask
    task automatic at_line(input int line);
        while (!(de && py >= line)) @(negedge clk_pix);
    endtask
    function automatic card_regs_t any_regs(input int mode);
        card_regs_t r;
        r.t = AFTER_RESET;
        r.t.mode   = {($urandom_range(19) == 0), 1'b0, res_pix, 2'b00, 2'(mode)};
        r.t.border = $urandom;
        r.t.first  = $urandom;
        r.t.cols   = width / 8;
        r.t.rows   = height / 16 - 1;
        r.t.top    = 0;
        r.t.status = 1;
        r.t.crow   = r.t.first + $urandom_range(0, 24);
        r.t.ccol   = $urandom_range(0, 79);
        r.start    = kept_start($urandom);
        case ($urandom_range(3))
            0:       r.pitch = 2048;
            1:       r.pitch = width * ((mode == 2) ? 2 : 1);
            default: r.pitch = kept_pitch($urandom);
        endcase
        return r;
    endfunction
    task automatic picture(input string name);          // the next whole frame goes to a file
        while (ppm != 0 || py != 0 || de) @(negedge clk_pix);
        ppm = $fopen(name, "wb");
        $fwrite(ppm, "P6\n%0d %0d\n255\n", width, height);
    endtask

    // ---- Filling the DDR3 through the back door: first find out where each block is --------------------------------------
    logic [27:0] last_read, base, image [20], im;
    always @(posedge clk) if (app_en && app_rdy && app_cmd == 3'd1) last_read = app_addr;
    task automatic fill;
        int b;
        for (int k = -1; k < 20; k++) begin
            logic [21:0] a;
            a = (k < 0) ? 22'd0 : 22'd4 << k;
            turn();
            mem_rd = 1'b1;  mem_addr = a;
            @(posedge clk); #0.5 mem_rd = 1'b0;
            while (!mem_valid) begin @(posedge clk); #0.5; end
            if (k < 0) base = last_read;
            else       image[k] = last_read ^ base;
            bus.put();
        end
        im = base;
        for (int i = 0; i < 1048576; i++) begin
            b = i ^ (i >> 1);
            if (i != 0) for (int k = 0; k < 20; k++) if (i[k]) begin im = im ^ image[k]; break; end
            ddr.mem[ddr.place(im)] = {m.gfx[4*b + 3], m.gfx[4*b + 2], m.gfx[4*b + 1], m.gfx[4*b]};
        end
        wr_mem(22'h200000, 4'hF, m.gfx[22'h200000]);    // so the read buffer doesn't keep what was there before
    endtask

    // ---- The test --------------------------------------------------------------------------------------------------------------
    int          total = 0, n, at, old_ones = 0, new_ones = 0, late0;
    logic [7:0]  k, b0, b1;
    logic [15:0] v0, v1;
    logic [47:0] whole;
    card_regs_t  r;
    bit          done;
    initial begin
        for (int i = 0; i < 4194304; i++) m.gfx[i] = (i * 32'h9E3779B1) ^ (i >> 3);

        // ---- before the DDR3 is ready
        ddr.start_clocks = 4_200_000;                   // 42 ms: two and a half frames
        ddr.busy = 10;
        #200 sys_rst = 1'b0;
        wait (rst === 1'b0);
        pix_stable = 1'b1;
        new_resolution(0);
        picture("card_power_up.ppm");
        for (int i = 0; i < 200; i++) begin wr_mem($urandom_range(22'h37FFFF), 4'hF, $urandom); rd_mem($urandom_range(22'h37FFFF)); end
        rd_reg(8'h05, 8'h0E);                           // stable, in the vertical blank, nothing queued
        at_line(100);
        rd_reg(8'h05, 8'h0A);
        wr_reg(8'h08, 8'h01);                           // 8 bits per pixel: black, as there's nothing yet
        frames(1);
        black = 1;
        frames(1);
        if (ready !== 1'b0) fail("the bench's start is too short");
        at_line(200);
        wait (ready === 1'b1);
        compare = 1'b0;
        fill();
        repeat (200) @(posedge clk);
        rd_reg(8'h05, 8'h0B);
        if (late != 0) fail("a line counts as late at the start");
        frames(1);
        black = 0;
        compare = 1'b1;
        px = 0; py = 0;
        frames(1);
        $display("  before and after the DDR3 is ready: %0d pixels compared", pixels);
        total = pixels;

        // ---- the registers
        compare = 1'b0;
        wr_reg(8'h30, 8'h00);
        wr_reg(8'h08, 8'h00);
        frames(1);
        wr_reg(8'h31, 8'h00);  wr_reg(8'h33, 8'h00);
        for (int i = 0; i < 256; i++) begin
            case (i)
                8'h05: b0 = 8'h0B;  8'h10: b0 = 8'h08;
                8'h18: b0 = 80;  8'h19: b0 = 25;  8'h1B: b0 = 20;  8'h1D: b0 = 8'hCE;  8'h20: b0 = 16;
                default: b0 = 0;
            endcase
            get_reg(i, b1);
            if (i == 5) b1[2] = 1'b0;                   // it may be in the vertical blank
            if (b1 !== ((i == 5) ? 8'h0B : b0)) fail($sformatf("register %h is %h, not %h", i, b1, b0));
        end
        if (res !== 2'd0) fail("the resolution isn't 0 after power-up");
        for (int i = 0; i < 256; i++) wr_reg(i, 8'(i * 37 + 91));
        for (int i = 0; i < 256; i++) begin
            b0 = i * 37 + 91;
            case (i)
                8'h08, 8'h09, 8'h0D, 8'h0E, 8'h10, 8'h18, 8'h19, 8'h1A, 8'h1B, 8'h1C, 8'h1D, 8'h1E, 8'h1F, 8'h20, 8'h21: ;
                8'h0F, 8'h11: b0 = b0 & 8'hF0;
                default:      b0 = 0;
            endcase
            if (i != 5 && !(i >= 8'h30 && i <= 8'h33)) rd_reg(i, b0);
        end
        if (res !== 2'(8'(8 * 37 + 91) >> 4)) fail("the resolution isn't MODE's bits 5-4");
        wr_reg(8'h0C, 8'hFF);  wr_reg(8'h0D, 8'h12);  wr_reg(8'h0E, 8'h34);     // START waits for its last byte
        rd_reg(8'h0D, 8'(13 * 37 + 91));  rd_reg(8'h0E, 8'(14 * 37 + 91));
        wr_reg(8'h0F, 8'h5F);
        rd_reg(8'h0C, 8'h00);  rd_reg(8'h0D, 8'h12);  rd_reg(8'h0E, 8'h34);  rd_reg(8'h0F, 8'h50);
        display = 1'b1;  pix_stable = 1'b0;
        repeat (2) @(posedge clk);
        get_reg(8'h05, b1);
        if ((b1 & 8'hFB) !== 8'h19) fail($sformatf("STATUS is %h with a display and no clock", b1));
        display = 1'b0;  pix_stable = 1'b1;
        @(posedge clk); #0.5 reg_rst = 1'b1;
        @(posedge clk); #0.5 reg_rst = 1'b0;
        now = CARD_AFTER_RESET;
        start_byte = '{8'h00, 8'h00, 8'h00};
        rd_reg(8'h08, 0);  rd_reg(8'h09, 0);  rd_reg(8'h0D, 0);  rd_reg(8'h0E, 0);  rd_reg(8'h0F, 0);
        rd_reg(8'h10, 8);  rd_reg(8'h11, 0);  rd_reg(8'h18, 80); rd_reg(8'h19, 25); rd_reg(8'h1A, 0);  rd_reg(8'h1B, 20);
        rd_reg(8'h1C, 0);  rd_reg(8'h1D, 8'hCE); rd_reg(8'h1E, 0); rd_reg(8'h1F, 0); rd_reg(8'h20, 16); rd_reg(8'h21, 0);
        wr_reg(8'h0F, 8'h70);                           // a reset clears the bytes that wait as well
        rd_reg(8'h0D, 0);  rd_reg(8'h0E, 0);  rd_reg(8'h0F, 8'h70);

        // the longest read: exactly, and its two bytes belong together
        for (int i = 0; i < 12; i++) begin
            longest = 0;
            repeat (3) @(posedge clk);
            wr_reg((i % 2) ? 8'h32 : 8'h33, $urandom);
            if (i % 3 == 0) ddr.stall = 300 + 211 * i;
            repeat ($urandom_range(30)) @(posedge clk);
            rd_mem($urandom_range(22'h37FFFF));
            rd_mem(22'h380000 + $urandom_range(32767)); // text doesn't count
            get_reg(8'h32, b0);
            n = longest;
            ddr.stall = 2500;                           // a longer one, between the two bytes
            if (i % 2) rd_mem($urandom_range(22'h37FFFF));
            get_reg(8'h33, b1);
            if ({b0, b1} !== 16'(n)) fail($sformatf("WAIT_MAX is %0d, not %0d", {b0, b1}, n));
            if (i % 2) begin
                get_reg(8'h32, b0);  get_reg(8'h33, b1);
                if ({b0, b1} !== 16'(longest) || longest < 2000) fail($sformatf("WAIT_MAX is %0d, not %0d", {b0, b1}, longest));
            end else begin ddr.stall = 0; end
        end
        wr_reg(8'h32, 8'h00);
        rd_reg(8'h32, 0);  rd_reg(8'h33, 0);

        // ---- the memory: any bytes, all over the window
        pace = 1;
        for (int i = 0; i < 30000; i++) begin
            logic [21:0] a;
            case ($urandom_range(11))
                0, 1, 2: a = $urandom_range(22'h37FFFF);
                3:       a = 22'h380000 + $urandom_range(32767);        // text
                4:       a = 22'h388000 + $urandom_range(8191);         // fonts
                5, 6:    a = 22'h38C000 + $urandom_range(255);          // the palette
                7:       a = 22'h390000 + $urandom_range(1023);         // the status line
                8:       a = $urandom;
                9:       a = 22'h380000 + $urandom_range(524287);
                default: case ($urandom_range(9))                       // on both sides of each edge
                             0: a = 22'h37FFFF;  1: a = 22'h380000;  2: a = 22'h38BFFF;  3: a = 22'h38C000;  4: a = 22'h38C0FF;
                             5: a = 22'h38C100;  6: a = 22'h390400;  7: a = 22'h39FFFF;  8: a = 22'h3A0000;  9: a = 22'h3B8C00;
                         endcase
            endcase
            wr_mem(away(a), $urandom, $urandom);
            if ($urandom_range(1)) rd_mem(away(($urandom_range(3) == 0) ? a : (i % 5 == 0) ? $urandom : a ^ (1 << $urandom_range(21))));
        end
        for (int i = 0; i < 256; i++)  rd_mem(22'h38C000 + i);
        $display("  memory: %0d writes and %0d reads", writes, reads);

        // ---- whole frames
        for (int q = 0; q < 3; q++) begin
            pixels = 0;
            longest = 0;
            n = 0;
            pace = 31;
            new_resolution(q);
            all_regs(any_regs(1));
            shown = now;                                // in good time for the first frame
            done  = 0;
            fork
                begin                                   // the 68030 goes on all the time, outside what's shown
                    logic [21:0] a;
                    logic [23:0] low, high;
                    while (!done) begin
                        a = $urandom_range(22'h37FFFF);
                        if ($urandom_range(2) != 0) begin
                            // a write must not fall into the picture that's on the screen, or the next one
                            if (outside(a, shown) && outside(a, now)) wr_mem(a, $urandom, $urandom);
                        end else rd_mem(a);
                    end
                end
                begin
                    for (int f = 0; f < 13; f++) begin
                        r = any_regs((f % 7 == 2) ? 0 : (f % 7 == 5) ? 3 : 1 + (f % 2));
                        case (f)
                            0: begin r.start = 0;          r.pitch = 2048;  end
                            1: begin r.start = 24'hFFFFF0; r.pitch = 2048;  end
                            3: begin r.start = 24'h123450; r.pitch = 0;     end
                            4: begin r.start = 24'h800000; r.pitch = 16'hFFF0; end
                            6: begin r.start = 24'h0007F0; r.pitch = 16;    end
                            7: begin r.start = 24'h7FF800; r.pitch = 4096;  end
                            default: ;
                        endcase
                        if (f < 8) r.t.mode[7] = 1'b0;
                        if (f == 11) r.t.mode[7] = 1'b1;
                        at_line($urandom_range(height / 4, height - 60));
                        all_regs(r);
                        if (res !== res_pix) fail("the resolution isn't MODE's bits 5-4");
                        if (f == 2 || f == 7) begin frames(1); picture($sformatf("card_%0d_%0d.ppm", width, f)); end
                        else frames(1);
                        // new colours and new text, while nothing is drawn
                        for (int i = 0; i < 40; i++) wr_mem(22'h38C000 + $urandom_range(255), 4'hF, $urandom);
                        for (int i = 0; i < 10; i++) wr_mem(22'h380000 + $urandom_range(32767), $urandom, $urandom);
                    end
                    frames(1);
                    done = 1;
                end
            join
            if (pixels != 14 * width * height) fail($sformatf("%0d pixels compared, not %0d", pixels, 14 * width * height));
            if (late != 0) fail("a line came late");
            get_reg(8'h30, b0);  get_reg(8'h31, b1);
            $display("  %0d x %0d: 14 frames, %0d pixels compared; the longest line took %0d clocks, the longest read %0d",
                     width, height, pixels, {b0, b1}, longest);
            wr_reg(8'h30, 8'h00);  wr_reg(8'h32, 8'h00);
            total += pixels;
        end

        // ---- The longest line: its two bytes belong together too, though a longer one comes between them
        pace = 31;
        r = any_regs(1);
        r.t.mode[7] = 1'b0;
        at_line(100);
        all_regs(r);
        frames(1);
        wr_reg(8'h30, 8'h00);
        for (int i = 0; i < 6; i++) begin
            frames(1);                                  // no line is fetched in the blank
            get_reg(8'h30, b0);  get_reg(8'h31, b1);
            v0 = {b0, b1};
            get_reg(8'h30, b0);
            at_line(20);
            while (dut.fetch_time === 16'd0) @(posedge clk);
            ddr.stall = 700 + 211 * i;
            while (dut.fetch_time !== 16'd0) @(posedge clk);
            get_reg(8'h31, b1);
            if ({b0, b1} !== v0) fail($sformatf("FETCH_MAX is %0d, not %0d", {b0, b1}, v0));
            get_reg(8'h30, b0);  get_reg(8'h31, b1);
            v1 = {b0, b1};
            if (v1 <= v0 || v1 < 700 + 211 * i || v1 > 1100 + 211 * i) fail($sformatf("FETCH_MAX is %0d after a stall of %0d clocks", v1, 700 + 211 * i));
        end
        if (late != 0) fail("a line came late");

        // ---- A DDR3 that stalls in the middle of a picture: lines come late, and then all is well again
        for (int round = 0; round < 6; round++) begin
            r = any_regs(1 + round % 2);
            r.t.mode[7] = 1'b0;
            at_line(100);
            all_regs(r);
            frames(1);
            wr_reg(8'h05, 8'h80);
            wr_reg(8'h31, 8'h00);
            get_reg(8'h05, b1);
            if (b1[7] !== 1'b0) fail("STATUS bit 7 can't be cleared");
            late0 = late;
            at_line($urandom_range(60, 400));
            n = 200 + $urandom_range(6000);
            if (round == 5) n = 70000;                  // 0.7 ms: 34 lines
            skip_until = 100000;
            ddr.stall = n;
            while (ddr.stall != 0) @(posedge clk);
            skip_until = py + 2;
            at_line(skip_until);
            get_reg(8'h05, b1);
            if (b1[7] !== (late != late0)) fail("STATUS bit 7 isn't what happened");
            if (n > 4200 && late == late0) fail("a stall of two lines, and none came late");
            get_reg(8'h30, b0);  get_reg(8'h31, k);
            if (n > 4200 && {b0, k} < 2000) fail($sformatf("FETCH_MAX is %0d after a stall of %0d clocks", {b0, k}, n));
            if (b1[7]) begin
                wr_reg(8'h05, 8'h7F);  get_reg(8'h05, b1);
                if (b1[7] !== 1'b1) fail("STATUS bit 7 goes with a 0");
                wr_reg(8'h05, 8'h80);  get_reg(8'h05, b1);
                if (b1[7] !== 1'b0) fail("STATUS bit 7 doesn't go with a 1");
            end
            frames(1);
        end
        at_line(60);                                    // a line that's late in the very clock of the clearing counts
        skip_until = 100000;
        ddr.stall  = 20000;
        for (int i = 0; i < 4; i++) begin
            while (!(dut.u_mem.asked && dut.u_mem.f_busy)) begin @(posedge clk); #0.5; end
            @(posedge clk); #0.5;                       // line_late is high now
            reg_we = 1'b1;  reg_addr = 8'h05;  reg_wdata = 8'h80;
            @(posedge clk); #0.5;
            reg_we = 1'b0;
            get_reg(8'h05, b1);
            if (b1[7] !== 1'b1) fail("a late line is forgotten when STATUS bit 7 is cleared in the same clock");
        end
        while (ddr.stall != 0) @(posedge clk);
        frames(1);
        if (late < 30) fail("the long stall didn't make many lines late");
        $display("  stalls: %0d lines came late", late);

        // a resolution change in the middle of a line fetch, again and again
        late0 = late;
        for (int round = 0; round < 12; round++) begin
            at_line(3);
            repeat ($urandom_range(3000)) @(posedge clk_pix);
            r = any_regs(2);
            r.t.mode = {2'b00, 2'(round % 3), 4'd2};
            compare = 0;
            all_regs(r);
            new_resolution(round % 3);
            at_line(8);
        end
        if (late != late0) fail("a line counts as late after a new resolution");
        frames(1);

        // ---- Longwords across the start of the vertical blank: four bytes, 0.35 to 0.40 us apart
        compare = 1'b0;
        quick = 1'b1;
        pace  = 1;
        new_resolution(0);
        compare = 1'b0;
        all_regs(CARD_AFTER_RESET);
        n = blanks;
        at = frames_seen;
        frames(2);
        for (int i = 0; i < 900; i++) begin
            logic [7:0] first;
            real        gap;
            k     = 8'((i + 1) * 16);
            b0    = 8'(i * 16);
            first = (i % 3 == 0) ? 8'h0C : (i % 3 == 1) ? 8'h10 : 8'h18;
            gap   = 350.0 + $urandom_range(50);
            for (int j = 0; j < 4; j++) if (first + j != 8'h12 && first + j != 8'h13) wr_reg(first + j, b0);     // all old
            frames(1);
            while (!(dut.u_timing.v == dut.u_timing.v_end - 10'd1 && dut.u_timing.h == 11'd700)) @(negedge clk_pix);
            // the blank starts 3.3 us from here
            #($urandom_range(4500));
            for (int j = 0; j < 4; j++) begin
                if (first + j != 8'h12 && first + j != 8'h13) wr_reg(first + j, k);
                #(gap - 11.0);
            end
            while (!dut.u_timing.de) @(negedge clk_pix);
            case (i % 3)
                0: whole = {dut.start, 4'h0, dut.start[23:16]};
                1: whole = {dut.pitch, 4'h0, dut.pitch, 4'h0};
                2: whole = {dut.t_cols, dut.t_rows, dut.t_left, dut.t_top};
            endcase
            if (whole == {4{k}})       new_ones++;
            else if (whole == {4{b0}}) old_ones++;
            else fail($sformatf("a longword was split between two frames: %h", whole));
        end
        if (old_ones < 80 || new_ones < 80) fail("the longwords didn't fall on both sides of the blank");
        repeat (20) @(posedge clk);
        if (blanks - n != frames_seen - at) fail($sformatf("%0d pulses for %0d vertical blanks", blanks - n, frames_seen - at));
        $display("  900 longwords written across the start of the blank: %0d acted in that frame, %0d in the next", new_ones, old_ones);

        // ---- Registers written without a pause through a whole vertical blank
        quick = 1'b0;
        all_regs(CARD_AFTER_RESET);
        frames(1);
        wr_reg(8'h0D, 8'h11);  wr_reg(8'h0F, 8'h20);
        while (!dut.u_timing.vblank) @(negedge clk_pix);
        while (!dut.u_timing.de) begin wr_reg(8'h09, 8'h55); #500; end
        if (dut.start !== 20'd0) fail("the registers acted without a pause");
        while (!dut.u_timing.vblank) begin
            @(negedge clk_pix);
            if (dut.start !== 20'd0) begin fail("the registers acted in the middle of a picture"); break; end
        end
        while (!dut.u_timing.de) @(negedge clk_pix);
        if (dut.start !== 20'h11002 || dut.border !== 8'h55) fail("the registers didn't act at the next blank");

        $display("  %0d pixels compared in all", total);
        errors += ddr.errors;
        if (errors == 0) $display("TB PASS (tb_videocard)");
        else             $display("TB FAIL (tb_videocard): %0d errors", errors);
        $finish;
    end

    // Is this longword outside the picture these registers show?
    function automatic bit outside(input logic [21:0] a, input card_regs_t g);
        int offset, bytes, line;
        if (g.t.mode[1:0] == 2'd0 || g.t.mode[1:0] == 2'd3) return 1;
        bytes = width * ((g.t.mode[1:0] == 2'd2) ? 2 : 1);
        offset = ({a, 2'b00} - g.start + 'h1000000) % 'h1000000;
        if (g.pitch == 0) return offset >= bytes;
        for (int turns = 0; turns < 4; turns++) begin   // a large PITCH goes round the memory more than once
            line = offset / int'(g.pitch);
            for (int l = line; l >= 0 && l > line - 200; l--) begin
                if (offset - l * int'(g.pitch) >= bytes) break;
                if (l < height) return 0;
            end
            offset += 'h1000000;
        end
        return 1;
    endfunction

    initial begin
        #2_100_000_000;
        $display("TB FAIL (tb_videocard): it never finished");
        $finish;
    end

endmodule
