// tb_blit.sv - phase 3: the blitter (blitter.v), in videocard.v, against a model of its blits
//
// Revision 1, 18 Dec 2026. check-video.ps1 runs it (phase 3). docs/VideoAccel.md has the design.
//
// It has ddr3_standin.sv for the DDR3 controller, and the screen showing 1024 x 768 at 16 bits per pixel all along,
// from 0x200000. The 68030 sets up blits through the memory window, as software would, at 38 clocks a longword (6 of
// the slot's clocks at 16 MHz). Another part of the 68030's time writes and reads graphics memory of its own, at
// 0x3F0000 and up, and checks what it reads.
//   1. directed blits, timed, with the stand-in as quick as the real controller could be: a fill and copies of the
//      whole screen, scrolls both ways, characters drawn from a font, small rectangles
//   2. hundreds of random blits, with the stand-in at its most awkward: all three operations, both depths, all 16
//      raster operations, the key, see-through characters, negative pitches, copies over themselves, batches
//   3. the queue: more GOs than it holds; blits it refuses; the interrupt; GO written a byte at a time; what reads 0;
//      the 68030's read buffer after a blit
//   4. V4's reset in the middle of a blit: the registers, STATUS and DONE start again
// The graphics memory is compared with the model after every group of blits: the rows written, and now and then all
// 4 MB that the blits may touch. No line of the screen may come late.

`timescale 1ns / 1ps

module tb_blit;

    // ---- Clocks, the stand-in and the design -----------------------------------------------------------------------
    logic clk100 = 1'b0, clk_pix = 1'b0, sys_rst = 1'b1;
    realtime half = 19.853;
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
    wire         mem_room, mem_valid, vblank_start, line_late, blit_done;
    wire  [31:0] mem_rdata;
    wire  [7:0]  reg_rdata;
    logic        rst_pix = 1'b1;
    logic [1:0]  res_pix = 2'd0;
    wire  [1:0]  res;
    wire  [7:0]  red, green, blue;
    wire         de, hsync, vsync;
    videocard dut (
        .clk(clk), .rst(rst), .ddr_ready(ready), .mem_rd(mem_rd), .mem_wr(mem_wr), .mem_addr(mem_addr), .mem_be(mem_be),
        .mem_wdata(mem_wdata), .mem_room(mem_room), .mem_valid(mem_valid), .mem_rdata(mem_rdata),
        .reg_rst(reg_rst), .reg_we(reg_we), .reg_re(reg_re), .reg_addr(reg_addr), .reg_wdata(reg_wdata), .reg_rdata(reg_rdata),
        .pix_stable(1'b1), .display(1'b1), .res(res), .vblank_start(vblank_start), .line_late(line_late),
        .blit_done(blit_done),
        .app_en(app_en), .app_cmd(app_cmd), .app_addr(app_addr), .app_rdy(app_rdy), .app_wdf_wren(app_wdf_wren),
        .app_wdf_data(app_wdf_data), .app_wdf_mask(app_wdf_mask), .app_wdf_rdy(app_wdf_rdy),
        .app_rd_data_valid(app_rd_data_valid), .app_rd_data(app_rd_data),
        .clk_pix(clk_pix), .rst_pix(rst_pix), .res_pix(res_pix), .red(red), .green(green), .blue(blue), .de(de),
        .hsync(hsync), .vsync(vsync));

    int errors = 0;
    function automatic void fail(input string what);
        errors++;
        if (errors <= 40) $display("FAIL at %0.3f us: %s", $realtime / 1000.0, what);
        if (errors == 40) begin
            $display("TB FAIL (tb_blit): stopped after 40 errors");
            $finish;
        end
    endfunction

    // ---- What the bench watches all along ----------------------------------------------------------------------------
    int clocks = 0, late = 0, irqs = 0, fetch_max = 0, wait_max = 0;
    always @(posedge clk) begin
        clocks++;
        if (line_late) late++;
        if (blit_done) irqs++;
        if (dut.fetch_time > fetch_max) fetch_max = dut.fetch_time;
        if (dut.wait_time > wait_max)   wait_max  = dut.wait_time;
    end

    // ---- The 68030 -----------------------------------------------------------------------------------------------------
    int pace = 38, last = 0;                            // clocks from one access to the next, at least
    semaphore bus = new(1);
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
        bus.put();
    endtask
    task automatic wr_mem(input int at, input logic [3:0] bytes, input logic [31:0] data);
        turn();
        mem_addr = at[23:2];
        #0.1;
        while (!mem_room) begin @(posedge clk); #0.5; end
        mem_wr = 1'b1;  mem_be = bytes;  mem_wdata = data;
        @(posedge clk); #0.5;
        mem_wr = 1'b0;  mem_addr = $urandom;  mem_be = $urandom;  mem_wdata = $urandom;
        bus.put();
    endtask
    task automatic rd_mem(input int at, output logic [31:0] data);
        int n;
        turn();
        mem_rd = 1'b1;  mem_addr = at[23:2];
        @(posedge clk); #0.5;
        mem_rd = 1'b0;  mem_addr = $urandom;
        n = 1;
        while (!mem_valid) begin
            @(posedge clk); #0.5;
            n++;
            if (n > 200000) begin fail($sformatf("a read of %h is never answered", at)); break; end
        end
        data = mem_rdata;
        @(posedge clk); #0.5;
        last = clocks;
        bus.put();
    endtask

    // the blitter's registers
    localparam int BLT = 'hE50000;
    localparam int SRC = 0, SPITCH = 1, DST = 2, DPITCH = 3, SIZE = 4, FG = 5, BG = 6, KEY = 7, GO = 8, STATUS = 9, DONE = 10;
    logic [31:0] shadow [0:7];
    bit          known  [0:7];
    task automatic blt_wr(input int r, input logic [31:0] v);
        wr_mem(BLT + 4 * r, 4'hF, v);
        if (r < 8) begin shadow[r] = v; known[r] = 1; end
    endtask
    task automatic blt_rd(input int r, output logic [31:0] v);
        rd_mem(BLT + 4 * r, v);
    endtask

    // ---- The model of graphics memory: the first 4 MB, as the stand-in keeps it (a block's index is its address/16) ----
    localparam int REGION = 'h400000, LIMIT = 'h3F0000, OWN = 'h3F0000;     // blits stay below LIMIT
    bit [127:0] refb [0:REGION/16-1];
    function automatic int bpos(input int a);           // where a byte is in its block, as the controller has it
        return 32 * ((a & 15) >> 2) + 8 * (3 - (a & 3));
    endfunction
    function automatic bit [7:0] getb(input int a);
        return refb[a >> 4][bpos(a) +: 8];
    endfunction
    function automatic void putb(input int a, input bit [7:0] v);
        refb[a >> 4][bpos(a) +: 8] = v;
    endfunction
    // the writes have all reached the stand-in's memory
    task automatic settle;
        int n = 0;
        while (!(dut.u_mem.writes_done === 1'b1 && ddr.cmds.size() == 0 && dut.u_blit.busy === 1'b0)) begin
            @(posedge clk);
            n++;
            if (n == 2000000) begin fail("the writes never settle"); return; end
        end
        repeat (2) @(posedge clk);
    endtask
    function automatic string pad(input string s, input int n);
        string t = s;
        while (t.len() < n) t = {t, " "};
        return t;
    endfunction
    function automatic int compare_blocks(input int from, input int to, input string what);   // block indexes
        int bad = 0;
        for (int i = from; i <= to; i++) begin
            if (i < 0 || i >= REGION / 16) continue;
            if (ddr.mem[i] !== refb[i]) begin
                bad++;
                if (bad <= 3) fail($sformatf("%s: block at %h is %h, not %h", what, i * 16, ddr.mem[i], refb[i]));
            end
        end
        return bad;
    endfunction

    // ---- Blits, and their model -------------------------------------------------------------------------------------------
    typedef struct {
        int op, rop, deep, keyed, clear0, irq;
        int src, fb, spitch, dst, dpitch, w, h;
        int fg, bg, key;
    } blit_t;

    function automatic bit refused(input blit_t b);
        int wb = b.w * (b.deep ? 2 : 1);
        if (b.w <= 0 || b.h <= 0 || wb > 4096 || b.op == 3) return 1;
        if (b.deep && ((b.dst & 1) || (b.dpitch & 1) || (b.op == 1 && ((b.src & 1) || (b.spitch & 1))))) return 1;
        return 0;
    endfunction

    function automatic bit [7:0] rop8(input int rop, input bit [7:0] s, input bit [7:0] d);
        return ({8{rop[0]}} & s & d) | ({8{rop[1]}} & s & ~d) | ({8{rop[2]}} & ~s & d) | ({8{rop[3]}} & ~s & ~d);
    endfunction

    // As the blitter promises: every row is read before any is written, so it's as if the source were copied elsewhere
    // first (when the two overlap, they have the same pitch). The destination is what it was before the blit.
    function automatic void model(input blit_t b);
        int bpp, wb;
        bit [7:0] s [], d [];
        bit on [];
        if (refused(b)) return;
        bpp = b.deep ? 2 : 1;
        wb  = b.w * bpp;
        s  = new[b.h * wb];
        d  = new[b.h * wb];
        on = new[b.h * b.w];
        for (int r = 0; r < b.h; r++) begin
            int sr = b.src + r * b.spitch, dr = b.dst + r * b.dpitch;
            for (int j = 0; j < wb; j++) begin
                d[r * wb + j] = getb(dr + j);
                case (b.op)
                    0: s[r * wb + j] = (bpp == 2 && j % 2 == 0) ? b.fg[15:8] : b.fg[7:0];
                    1: s[r * wb + j] = getb(sr + j);
                    default: begin
                        int k  = j / bpp;
                        int bi = b.fb + k;
                        bit [7:0] sb = getb(sr + bi / 8);
                        bit       v  = sb[7 - bi % 8];
                        on[r * b.w + k] = v;
                        if (v) s[r * wb + j] = (bpp == 2 && j % 2 == 0) ? b.fg[15:8] : b.fg[7:0];
                        else   s[r * wb + j] = (bpp == 2 && j % 2 == 0) ? b.bg[15:8] : b.bg[7:0];
                    end
                endcase
            end
        end
        for (int r = 0; r < b.h; r++) begin
            int dr = b.dst + r * b.dpitch;
            for (int k = 0; k < b.w; k++) begin
                bit skip = 0;
                if (b.op == 1 && b.keyed) begin
                    if (bpp == 1) skip = s[r * wb + k] == b.key[7:0];
                    else          skip = {s[r * wb + 2 * k], s[r * wb + 2 * k + 1]} == b.key[15:0];
                end
                if (b.op == 2 && b.clear0) skip = !on[r * b.w + k];
                if (!skip) for (int i = 0; i < bpp; i++)
                    putb(dr + k * bpp + i, rop8(b.rop, s[r * wb + k * bpp + i], d[r * wb + k * bpp + i]));
            end
        end
    endfunction

    // what GO gets
    function automatic logic [31:0] go_word(input blit_t b);
        return {20'd0, b.irq[0], b.clear0[0], b.keyed[0], b.deep[0], b.rop[3:0], 2'b00, b.op[1:0]};
    endfunction

    // GO, as software would: only with a place free in the queue. STATUS says how many there are, and the number
    // only grows until this side takes one.
    int credit = 0, status_reads = 0;
    task automatic go(input logic [31:0] v);
        logic [31:0] st;
        while (credit == 0) begin
            blt_rd(STATUS, st);
            credit = st[4:0];
            status_reads++;
        end
        blt_wr(GO, v);
        credit--;
    endtask

    // Sends a blit: the registers that have changed, and some that haven't, then GO.
    int sent = 0, irq_wanted = 0;
    task automatic send(input blit_t b, input bit all = 0);
        logic [31:0] v [0:7];
        v[SRC]    = {5'd0, b.fb[2:0], b.src[23:0]};
        v[SPITCH] = {8'd0, b.spitch[23:0]};
        v[DST]    = {8'd0, b.dst[23:0]};
        v[DPITCH] = {8'd0, b.dpitch[23:0]};
        v[SIZE]   = {b.h[15:0], 3'd0, b.w[12:0]};
        v[FG]     = b.fg;
        v[BG]     = b.bg;
        v[KEY]    = b.key;
        for (int r = 0; r < 8; r++)
            if (all || !known[r] || shadow[r] !== v[r] || $urandom_range(7) == 0) blt_wr(r, v[r]);
        go(go_word(b));
        sent++;
        if (b.irq) irq_wanted++;
    endtask

    // Waits until the blitter is idle, by reading STATUS as software would, and the writes have settled.
    task automatic wait_idle(input int most = 4000000);
        logic [31:0] st;
        int since = clocks;
        do begin
            blt_rd(STATUS, st);
            if (clocks - since > most) begin fail("the blitter stays busy"); return; end
        end while (st[8]);
        settle();
    endtask

    // the rows a blit writes, with a block either side, against the model
    task automatic check_blit(input blit_t b, input string what);
        int wb = b.w * (b.deep ? 2 : 1);
        int bad = 0;
        if (refused(b)) return;
        for (int r = 0; r < b.h && bad == 0; r++) begin
            int dr = b.dst + r * b.dpitch;
            bad += compare_blocks((dr >> 4) - 1, ((dr + wb - 1) >> 4) + 1, what);
        end
    endtask
    task automatic check_all(input string what, input int below = REGION);
        void'(compare_blocks(0, below / 16 - 1, what));
    endtask

    // ---- Random blits -----------------------------------------------------------------------------------------------------
    function automatic int lo_of(input int start, input int pitch, input int h);
        return (pitch >= 0) ? start : start + (h - 1) * pitch;
    endfunction
    function automatic int hi_of(input int start, input int pitch, input int h, input int bytes);     // one past
        return ((pitch >= 0) ? start + (h - 1) * pitch : start) + bytes;
    endfunction
    function automatic bit fits(input int start, input int pitch, input int h, input int bytes);
        return lo_of(start, pitch, h) >= 0 && hi_of(start, pitch, h, bytes) <= LIMIT;
    endfunction
    // somewhere for h rows of the bytes, the pitch given; -1 if they don't fit
    function automatic int place_rows(input int pitch, input int h, input int bytes, input bit even);
        int span = (h - 1) * ((pitch < 0) ? -pitch : pitch) + bytes;
        int at;
        if (span > LIMIT) return -1;
        at = $urandom_range(LIMIT - span);
        if (pitch < 0) at += (h - 1) * -pitch;
        if (even) at &= ~1;
        return at;
    endfunction
    function automatic int a_pitch(input int bytes, input bit even, input bit maybe_small);
        int p;
        case ($urandom_range(9))
            0:       p = maybe_small ? 0 : bytes;
            1:       p = maybe_small ? $urandom_range(1, bytes) : bytes;
            2, 3:    p = bytes;
            4:       p = 2048;
            5:       p = 1024;
            default: p = bytes + $urandom_range(300);
        endcase
        if (p < bytes && !maybe_small) p = bytes;
        if (even) p = (p + 1) & ~1;
        if ($urandom_range(3) == 0) p = -p;
        return p;
    endfunction

    function automatic blit_t random_blit(input bit big);
        blit_t b;
        int bpp, wb, sb;
        for (int tries = 0; tries < 1000; tries++) begin
            int pick = $urandom_range(9);
            b.op     = (pick < 4) ? 1 : (pick < 7) ? 0 : 2;
            b.deep   = $urandom_range(1);
            bpp      = b.deep ? 2 : 1;
            b.rop    = ($urandom_range(2) == 0) ? $urandom_range(15) : 3;
            b.keyed  = $urandom_range(3) == 0;
            b.clear0 = $urandom_range(2) == 0;
            b.irq    = $urandom_range(5) == 0;
            b.fb     = (b.op == 2) ? $urandom_range(7) : 0;
            if (big) begin
                b.w = $urandom_range(200, 4096 / bpp);
                b.h = $urandom_range(6, 40);
            end else begin
                b.w = ($urandom_range(3) == 0) ? $urandom_range(1, 12) : $urandom_range(1, 260);
                b.h = ($urandom_range(3) == 0) ? $urandom_range(1, 3)  : $urandom_range(1, 32);
            end
            wb = b.w * bpp;
            sb = (b.op == 2) ? (b.fb + b.w + 7) / 8 : wb;
            b.dpitch = a_pitch(wb, b.deep, 0);
            b.dst    = place_rows(b.dpitch, b.h, wb, b.deep);
            if (b.dst < 0) continue;
            if (b.op == 1 && $urandom_range(3) == 0) begin              // over itself, with the same pitch
                int bytes = $urandom_range(80) - 40;
                if (b.deep) bytes &= ~1;
                b.spitch = b.dpitch;
                b.src    = b.dst + ($urandom_range(6) - 3) * b.dpitch + bytes;
                if (!fits(b.src, b.spitch, b.h, sb)) continue;
            end else if (b.op == 0) begin
                b.spitch = $urandom;  b.src = $urandom & 'hFFFFFF;  b.fb = 0;
            end else begin
                b.spitch = a_pitch(sb, b.op == 1 && b.deep, 1);
                b.src    = place_rows(b.spitch, b.h, sb, b.op == 1 && b.deep);
                if (b.src < 0) continue;
                if (lo_of(b.src, b.spitch, b.h) < hi_of(b.dst, b.dpitch, b.h, wb) &&
                    lo_of(b.dst, b.dpitch, b.h) < hi_of(b.src, b.spitch, b.h, sb)) continue;   // they overlap
            end
            b.fg  = $urandom;
            b.bg  = $urandom;
            b.key = $urandom;
            if (b.op == 1 && b.keyed)                                   // a key that's there: the first pixel's
                b.key = b.deep ? {getb(b.src), getb(b.src + 1)} : getb(b.src);
            return b;
        end
        $fatal(1, "no random blit fits");
    endfunction

    function automatic string describe(input blit_t b);
        string ops [3] = '{"FILL", "COPY", "EXPAND"};
        return $sformatf("%s%s rop %0d %0dx%0d src %h bit %0d pitch %0d dst %h pitch %0d%s%s",
                         (b.op <= 2) ? ops[b.op] : "op 3", b.deep ? "/16" : "/8", b.rop, b.w, b.h, b.src,
                         b.fb, b.spitch, b.dst, b.dpitch, (b.op == 1 && b.keyed) ? " keyed" : "",
                         (b.op == 2 && b.clear0) ? " clear" : "");
    endfunction

    // ---- The 68030's own traffic, at OWN and up: writes and reads, checked against the model ----------------------------
    bit busy_68030 = 0, stop_68030 = 0;
    int own_writes = 0, own_reads = 0;
    task automatic own_traffic;
        logic [31:0] got, want;
        busy_68030 = 1;
        while (!stop_68030) begin
            int a = OWN + ($urandom_range((REGION - OWN) / 4 - 1) * 4);
            if ($urandom_range(1)) begin
                logic [3:0]  be = $urandom_range(1, 15);
                logic [31:0] v  = $urandom;
                wr_mem(a, be, v);
                for (int i = 0; i < 4; i++) if (be[3 - i]) putb(a + i, v[31 - 8 * i -: 8]);
                own_writes++;
            end else begin
                rd_mem(a, got);
                want = {getb(a), getb(a + 1), getb(a + 2), getb(a + 3)};
                if (got !== want) fail($sformatf("the 68030 reads %h at %h, not %h", got, a, want));
                own_reads++;
            end
            repeat ($urandom_range(400)) @(posedge clk);
        end
        busy_68030 = 0;
    endtask

    // ---- The display ---------------------------------------------------------------------------------------------------------
    localparam int SCREEN = 'h200000, PITCH = 2048;
    task automatic start_screen;
        wr_reg(8'h08, 8'h22);                           // 1024 x 768, 16 bits per pixel
        wr_reg(8'h0D, SCREEN[23:16]);  wr_reg(8'h0E, SCREEN[15:8]);  wr_reg(8'h0F, SCREEN[7:0]);
        wr_reg(8'h10, PITCH[15:8]);    wr_reg(8'h11, PITCH[7:0]);
        // as pixclk.v does it: reset, and the new speed
        rst_pix = 1'b1;
        #100;
        res_pix = 2'd2;
        half    = 7.692;
        #700;
        @(posedge clk_pix); #1;
        rst_pix = 1'b0;
    endtask

    // ---- Timed blits -----------------------------------------------------------------------------------------------------------
    task automatic timed(input blit_t b, input string what, input int bytes_moved);
        int t0, t1;
        send(b, 1);
        t0 = clocks;
        model(b);
        while (dut.u_blit.busy !== 1'b0) @(posedge clk);
        t1 = clocks;
        settle();
        check_blit(b, what);
        $display("TIME  %s %8d clocks, %7.1f us, %6.0f MB/s", pad(what, 50), t1 - t0, (t1 - t0) / 100.0,
                 bytes_moved / ((t1 - t0) * 10.0e-9) / 1.0e6);
    endtask

    // ---- The run -------------------------------------------------------------------------------------------------------------
    blit_t b, group [$];
    logic [31:0] st, v32, done_was, got, want;
    int big = 0, n_groups = 0, counts [3] = '{0, 0, 0}, overlaps = 0, negatives = 0;

    initial begin
        for (int i = 0; i < 8; i++) known[i] = 0;
        // the memory starts with random contents, in the stand-in and the model alike
        for (int i = 0; i < REGION / 16; i++) begin
            refb[i]    = {$urandom, $urandom, $urandom, $urandom};
            ddr.mem[i] = refb[i];
        end
        ddr.busy = 0;  ddr.latency = 20;
        #100 sys_rst = 1'b0;
        wait (ready === 1'b1);
        repeat (10) @(posedge clk);
        start_screen();
        repeat (3000) @(posedge clk);

        // ---- 1. directed blits, timed, with the stand-in as quick as the real controller could be
        $display("---- timed, with the screen running at 1024 x 768 x 16 (about 6%% of the DDR3's time)");
        b = '{op: 0, rop: 3, deep: 1, keyed: 0, clear0: 0, irq: 0, src: 0, fb: 0, spitch: 0, dst: SCREEN, dpitch: PITCH,
              w: 1024, h: 768, fg: 'h1234, bg: 0, key: 0};
        timed(b, "FILL the whole screen, 1.5 MB", 1024 * 768 * 2);
        b.op = 1; b.src = SCREEN + 16 * PITCH; b.spitch = PITCH; b.h = 752;
        timed(b, "COPY: scroll the screen up by 16 lines", 1024 * 752 * 2 * 2);
        b.src = SCREEN; b.dst = SCREEN + 16 * PITCH;
        timed(b, "COPY: scroll it down by 16 lines", 1024 * 752 * 2 * 2);
        b.src = SCREEN + 2; b.dst = SCREEN; b.h = 768; b.w = 1023;
        timed(b, "COPY: scroll it left by a pixel", 1023 * 768 * 2 * 2);
        b.src = 'h000000; b.spitch = 128; b.dst = SCREEN; b.dpitch = PITCH; b.w = 1024; b.h = 768; b.rop = 3;
        b.op = 2; b.fb = 0; b.fg = 'hFFFF; b.bg = 'h0010;
        timed(b, "EXPAND a 1-bit picture to the whole screen", 1024 * 768 * 2);
        b.op = 0; b.rop = 6; b.w = 1024; b.h = 768; b.fg = 'hFFFF;
        timed(b, "FILL with XOR: a whole screen, read and written", 1024 * 768 * 2 * 2);
        b.op = 0; b.rop = 3; b.deep = 0; b.dst = 'h100000; b.dpitch = 1024; b.w = 16; b.h = 16; b.fg = 'h55;
        timed(b, "FILL a 16 x 16 square at 8 bits", 256);
        b.op = 1; b.deep = 1; b.src = 'h120000; b.spitch = 64; b.dst = 'h110000; b.dpitch = PITCH; b.w = 32; b.h = 32;
        b.keyed = 1; b.key = {getb(b.src), getb(b.src + 1)};
        timed(b, "COPY a 32 x 32 sprite at 16 bits, keyed", 32 * 32 * 2 * 2);
        b.keyed = 0;
        settle();
        // characters: 8 x 16, from a font of 16 bytes a character, one blit each, as a console would draw them
        begin
            int t0, t1, n, reads_was;
            n = 128;
            b = '{op: 2, rop: 3, deep: 1, keyed: 0, clear0: 0, irq: 0, src: 'h130000, fb: 0, spitch: 1, dst: SCREEN,
                  dpitch: PITCH, w: 8, h: 16, fg: 'hFFFF, bg: 'h0000, key: 0};
            send(b, 1);
            model(b);
            t0 = clocks;
            reads_was = status_reads;
            for (int c = 1; c < n; c++) begin
                b.src = 'h130000 + 16 * ($urandom_range(255));
                b.dst = SCREEN + 16 * (c % 64) + PITCH * 16 * (c / 64);
                blt_wr(SRC, b.src);  blt_wr(DST, b.dst);  go(go_word(b));
                model(b);
            end
            while (dut.u_blit.busy !== 1'b0) @(posedge clk);
            t1 = clocks;
            settle();
            check_all("characters");
            $display("TIME  %s %8d clocks, %7.1f us, %6.2f us a character (3 longword writes each, and %0d reads of STATUS in all)",
                     pad("128 characters, 8 x 16, from a font", 50), t1 - t0, (t1 - t0) / 100.0, (t1 - t0) / 100.0 / (n - 1),
                     status_reads - reads_was);
        end
        check_all("after the timed blits");

        // ---- 2. random blits, with the stand-in at its most awkward, and the 68030 busy elsewhere
        $display("---- random blits");
        ddr.busy = 20;  ddr.latency = 20;
        fork own_traffic(); join_none
        for (int g = 0; g < 260; g++) begin
            int n;
            n = $urandom_range(1, 4);
            group.delete();
            for (int i = 0; i < n; i++) begin
                b = random_blit(g % 20 == 7);
                if (g % 20 == 7) big++;
                counts[b.op]++;
                if (b.op == 1 && b.spitch == b.dpitch &&
                    lo_of(b.src, b.spitch, b.h) < hi_of(b.dst, b.dpitch, b.h, b.w * (b.deep ? 2 : 1)) &&
                    lo_of(b.dst, b.dpitch, b.h) < hi_of(b.src, b.spitch, b.h, b.w * (b.deep ? 2 : 1))) overlaps++;
                if (b.dpitch < 0 || (b.op != 0 && b.spitch < 0)) negatives++;
                send(b);
                model(b);
                group.push_back(b);
            end
            // now and then, the 68030 reads where the blits write, while they're under way (for the read buffer)
            if ($urandom_range(2) == 0) rd_mem(group[0].dst & ~3, got);
            if (g % 37 == 0) ddr.stall = 300;
            wait_idle();
            foreach (group[i]) check_blit(group[i], describe(group[i]));
            // and after: what it reads has to be new
            rd_mem(group[0].dst & ~3, got);
            want = {getb(group[0].dst & ~3), getb((group[0].dst & ~3) + 1), getb((group[0].dst & ~3) + 2), getb((group[0].dst & ~3) + 3)};
            if (got !== want) fail($sformatf("after a blit, the 68030 reads %h at %h, not %h", got, group[0].dst & ~3, want));
            n_groups++;
            if (g % 50 == 49) check_all($sformatf("after group %0d", g), LIMIT);
        end
        stop_68030 = 1;
        wait (busy_68030 == 0);
        settle();
        check_all("after the random blits");
        $display("      %0d random blits in %0d groups: %0d FILL, %0d COPY (%0d over themselves), %0d EXPAND; %0d with a negative pitch, %0d big",
                 counts[0] + counts[1] + counts[2], n_groups, counts[0], counts[1], overlaps, counts[2], negatives, big);
        $display("      the 68030's own: %0d writes, %0d reads", own_writes, own_reads);
        if (irqs != irq_wanted) fail($sformatf("%0d interrupts, for %0d blits that asked for one", irqs, irq_wanted));

        // ---- 3. the queue, refusals, the interrupt, GO a byte at a time, and what reads 0
        $display("---- the queue, refusals, the interrupt, GO a byte at a time");
        ddr.busy = 0;
        blt_rd(DONE, done_was);
        b = '{op: 0, rop: 6, deep: 0, keyed: 0, clear0: 0, irq: 0, src: 0, fb: 0, spitch: 0, dst: 'h080000, dpitch: 4096,
              w: 4096, h: 16, fg: 'h5A, bg: 0, key: 0};
        send(b, 1);
        for (int i = 1; i < 20; i++) blt_wr(GO, go_word(b));               // 20 in all: one starts, 16 wait, 3 are lost
        blt_rd(STATUS, st);
        if (st[4:0] !== 5'd0 || st[9] !== 1'b1) fail($sformatf("with the queue full, STATUS is %h", st));
        wait_idle();
        blt_rd(DONE, v32);
        if (v32 - done_was !== 17) fail($sformatf("%0d blits were done of 17", v32 - done_was));
        for (int i = 0; i < 17; i++) model(b);                              // an odd number of XORs: the area changes
        check_blit(b, "the queue's XORs");
        blt_wr(STATUS, 32'h0000_0600);
        blt_rd(STATUS, st);
        if (st !== 32'h0000_0010) fail($sformatf("STATUS is %h, not 00000010, after it was cleared", st));
        credit = 0;                                     // those GOs went round go()

        // refused: odd addresses at 16 bits, no rows, too wide, operation 3
        begin
            blit_t r [4];
            r[0] = '{op: 1, rop: 3, deep: 1, keyed: 0, clear0: 0, irq: 1, src: 'h010001, fb: 0, spitch: 64, dst: 'h020000,
                     dpitch: 64, w: 8, h: 8, fg: 0, bg: 0, key: 0};
            r[1] = r[0];  r[1].src = 'h010000;  r[1].h = 0;
            r[2] = r[1];  r[2].h = 4;  r[2].w = 2049;  r[2].dpitch = 8192;  r[2].spitch = 8192;
            r[3] = r[1];  r[3].h = 4;  r[3].op = 3;
            blt_rd(DONE, done_was);
            irqs = 0;
            foreach (r[i]) begin
                send(r[i], 1);
                wait_idle();
                blt_rd(STATUS, st);
                if (st[10] !== 1'b1) fail($sformatf("refused blit %0d: STATUS is %h", i, st));
                blt_wr(STATUS, 32'h0000_0400);
            end
            blt_rd(DONE, v32);
            if (v32 - done_was !== 4) fail($sformatf("DONE counts %0d refused blits of 4", v32 - done_was));
            if (irqs !== 4) fail($sformatf("%0d interrupts for 4 refused blits that asked for one", irqs));
            check_all("after the refused blits");
        end

        // the interrupt, through STATUS, and a register read back
        irqs = 0;
        b = '{op: 0, rop: 3, deep: 0, keyed: 0, clear0: 0, irq: 1, src: 0, fb: 0, spitch: 0, dst: 'h090000, dpitch: 512,
              w: 300, h: 3, fg: 'h11, bg: 0, key: 0};
        send(b, 1);  model(b);
        b.irq = 0;   b.fg = 'h22;
        send(b, 1);  model(b);
        wait_idle();
        if (irqs !== 1) fail($sformatf("%0d interrupts, not 1", irqs));
        blt_rd(SIZE, v32);
        if (v32 !== {16'd3, 16'd300}) fail($sformatf("SIZE reads %h", v32));
        blt_rd(GO, v32);
        if (v32 !== go_word(b)) fail($sformatf("GO reads %h, not %h", v32, go_word(b)));
        check_blit(b, "the interrupt's fills");

        // GO a byte at a time, as a 68030 might write it: bits 15-8 alone queue nothing, bits 7-0 then queue the blit
        // with them. A word at 0x22 queues it at once.
        irqs = 0;
        blt_rd(DONE, done_was);
        b = '{op: 0, rop: 3, deep: 0, keyed: 0, clear0: 0, irq: 1, src: 0, fb: 0, spitch: 0, dst: 'h0A0000, dpitch: 256,
              w: 40, h: 2, fg: 'h33, bg: 0, key: 0};
        send(b, 1);  model(b);
        wait_idle();
        blt_wr(FG, 'h44);  b.fg = 'h44;
        wr_mem(BLT + 4 * GO, 4'b0010, {4{8'h08}});      // bit 11: an interrupt when it's done
        repeat (400) @(posedge clk);
        blt_rd(DONE, v32);
        if (v32 - done_was !== 1 || dut.u_blit.busy !== 1'b0) fail("GO's bits 15-8, written alone, started a blit");
        wr_mem(BLT + 4 * GO, 4'b0001, {4{8'h30}});      // FILL, put down
        model(b);
        wait_idle();
        blt_rd(DONE, v32);
        if (v32 - done_was !== 2) fail($sformatf("GO, written a byte at a time: DONE counts %0d blits of 2", v32 - done_was));
        if (irqs !== 2) fail($sformatf("GO, written a byte at a time: %0d interrupts, not 2", irqs));
        blt_rd(GO, v32);
        if (v32 !== 32'h0000_0830) fail($sformatf("GO reads %h, not 00000830, after its bytes", v32));
        blt_wr(FG, 'h55);  b.fg = 'h55;  b.irq = 0;
        wr_mem(BLT + 4 * GO, 4'b0011, {2{16'h0030}});   // a word at 0x22
        model(b);
        wait_idle();
        if (irqs !== 2) fail("a word written to GO kept bit 11 from before");
        check_blit(b, "fills, GO a byte at a time");
        credit = 0;
        // nothing past DONE: 0x2C-0xFF read 0, and writing them changes nothing
        for (int a = 'h2C; a < 'h100; a += 4) begin
            wr_mem(BLT + a, 4'hF, 32'hFFFF_FFFF);
            rd_mem(BLT + a, v32);
            if (v32 !== 32'd0) fail($sformatf("the blitter's 0x%h reads %h", a, v32));
        end
        blt_rd(STATUS, st);
        if (st !== 32'h0000_0010) fail($sformatf("STATUS is %h after writes past DONE", st));
        blt_rd(SIZE, v32);
        if (v32 !== {16'd2, 16'd40}) fail($sformatf("SIZE reads %h after writes past DONE", v32));

        // ---- 4. V4's reset in the middle of a blit
        $display("---- V4's reset during a blit");
        b = '{op: 1, rop: 3, deep: 1, keyed: 0, clear0: 0, irq: 0, src: 'h000000, fb: 0, spitch: 4096, dst: 'h100000,
              dpitch: 4096, w: 2048, h: 64, fg: 0, bg: 0, key: 0};
        send(b, 1);
        blt_wr(GO, go_word(b));                         // and another in the queue
        repeat (3000) @(posedge clk);
        if (dut.u_blit.busy !== 1'b1) fail("the long blit is already over");
        @(posedge clk); #0.5;
        reg_rst = 1'b1;
        repeat (4) @(posedge clk); #0.5;
        reg_rst = 1'b0;
        credit = 0;
        begin
            int n;
            n = 0;
            while (dut.u_blit.busy !== 1'b0 && n < 2000) begin @(posedge clk); n++; end
            if (n >= 2000) fail("the blitter doesn't stop after V4's reset");
            else $display("      it stopped %0d clocks after the reset", n);
        end
        settle();
        blt_rd(STATUS, st);
        if (st !== 32'h0000_0010) fail($sformatf("after the reset, STATUS is %h", st));
        for (int r = 0; r <= DONE; r++) if (r != STATUS) begin
            blt_rd(r, v32);
            if (v32 !== 32'd0) fail($sformatf("after the reset, the blitter's register %0d is %h", r, v32));
        end
        // what was written is unknown: the model takes it from the memory, and a new blit must work
        for (int i = 'h100000 / 16; i < ('h100000 + 64 * 4096) / 16; i++) refb[i] = ddr.mem[i];
        for (int i = 0; i < 8; i++) known[i] = 0;
        start_screen();                                 // the reset put the screen's registers back too
        b.h = 8;
        send(b, 1);  model(b);
        wait_idle();
        check_blit(b, "a blit after the reset");
        blt_rd(DONE, v32);
        if (v32 !== 32'd1) fail($sformatf("DONE is %0d after the reset and one blit", v32));
        check_all("at the end");

        // ---- The screen
        $display("---- the screen: %0d lines came late; the longest line fetch took %0d clocks, the longest read by the 68030 %0d",
                 late, fetch_max, wait_max);
        if (late != 0) fail($sformatf("%0d lines came late", late));
        if (errors == 0) $display("TB PASS (tb_blit): %0d blits sent", sent);
        else             $display("TB FAIL (tb_blit): %0d errors", errors);
        $finish;
    end

    initial begin
        #500ms;
        $display("TB FAIL (tb_blit): out of time");
        $finish;
    end

endmodule
