// tb_blit_ddr3.sv - phase 3: how fast the blitter is with AMD's real DDR3 controller
//
// Revision 1, 18 Dec 2026. check-video.ps1 runs it (phase 3), with the controller and the DDR3's model that it makes
// for tb_ddr3.sv from ddr3_pt.prj. docs/VideoAccel.md has the design and the times.
//
// The times here are what the card would see: refresh, the DDR3's banks and rows, and the turns between reads and
// writes are all in them. tb_blit.sv checks the blits themselves; this one checks one copy, whose result depends on
// the order of the reads and writes, and times the rest.
//   A. without the screen (text mode, which doesn't use the DDR3)
//   B. with the screen showing 1024 x 768 at 16 bits per pixel, the most it can take; no line may come late
// The DDR3's model keeps only what's written, in a list it searches, so the blits stay within 128 KB.

`timescale 1ns / 1ps

module tb_blit_ddr3;
    logic clk100 = 1'b0, clk200 = 1'b0, clk_pix = 1'b0, sys_rst = 1'b1;
    realtime half = 7.692;                              // 65 MHz
    always #5   clk100 = ~clk100;
    always #2.5 clk200 = ~clk200;
    initial forever begin #(half); clk_pix = ~clk_pix; end

    // the FPGA's temperature, for Vivado's model of the sensor that the controller reads
    function automatic bit write_temperature();
        int f;
        f = $fopen("design.txt", "w");
        $fwrite(f, "TIME TEMP\n0 51.5\n");
        $fclose(f);
        return 1'b1;
    endfunction
    bit written = write_temperature();

    wire         clk, rst, ready;
    wire         app_en, app_rdy, app_wdf_wren, app_wdf_rdy, app_rd_data_valid;
    wire [2:0]   app_cmd;
    wire [27:0]  app_addr;
    wire [127:0] app_wdf_data, app_rd_data;
    wire [15:0]  app_wdf_mask, dq;
    wire [1:0]   dqs_p, dqs_n, dm;
    wire [13:0]  ma;
    wire [2:0]   ba;
    wire         ras_n, cas_n, we_n, reset_n;
    wire [0:0]   dck_p, dck_n, cke, cs_n, odt;
    ddr3_pt u_ddr3 (
        .ddr3_dq(dq), .ddr3_dqs_p(dqs_p), .ddr3_dqs_n(dqs_n), .ddr3_addr(ma), .ddr3_ba(ba), .ddr3_ras_n(ras_n),
        .ddr3_cas_n(cas_n), .ddr3_we_n(we_n), .ddr3_reset_n(reset_n), .ddr3_ck_p(dck_p), .ddr3_ck_n(dck_n),
        .ddr3_cke(cke), .ddr3_cs_n(cs_n), .ddr3_dm(dm), .ddr3_odt(odt),
        .sys_clk_i(clk100), .clk_ref_i(clk200), .sys_rst(sys_rst),
        .ui_clk(clk), .ui_clk_sync_rst(rst), .init_calib_complete(ready), .device_temp(),
        .app_addr(app_addr), .app_cmd(app_cmd), .app_en(app_en), .app_rdy(app_rdy),
        .app_wdf_data(app_wdf_data), .app_wdf_end(app_wdf_wren), .app_wdf_mask(app_wdf_mask),
        .app_wdf_wren(app_wdf_wren), .app_wdf_rdy(app_wdf_rdy),
        .app_rd_data(app_rd_data), .app_rd_data_end(), .app_rd_data_valid(app_rd_data_valid),
        .app_sr_req(1'b0), .app_ref_req(1'b0), .app_zq_req(1'b0), .app_sr_active(), .app_ref_ack(), .app_zq_ack());
    ddr3_model #(.DEBUG(0), .MEM_BITS(13)) u_chip (
        .rst_n(reset_n), .ck(dck_p[0]), .ck_n(dck_n[0]), .cke(cke[0]), .cs_n(cs_n[0]), .ras_n(ras_n), .cas_n(cas_n),
        .we_n(we_n), .dm_tdqs(dm), .ba(ba), .addr(ma), .dq(dq), .dqs(dqs_p), .dqs_n(dqs_n), .tdqs_n(), .odt(odt[0]));

    logic        mem_rd = 1'b0, mem_wr = 1'b0, reg_we = 1'b0;
    logic [23:2] mem_addr = '0;
    logic [3:0]  mem_be = '0;
    logic [31:0] mem_wdata = '0;
    logic [7:0]  reg_addr = '0, reg_wdata = '0;
    wire         mem_room, mem_valid, line_late, blit_done;
    wire  [31:0] mem_rdata;
    logic        rst_pix = 1'b1;
    logic [1:0]  res_pix = 2'd0;
    videocard dut (
        .clk(clk), .rst(rst), .ddr_ready(ready), .mem_rd(mem_rd), .mem_wr(mem_wr), .mem_addr(mem_addr), .mem_be(mem_be),
        .mem_wdata(mem_wdata), .mem_room(mem_room), .mem_valid(mem_valid), .mem_rdata(mem_rdata),
        .reg_rst(1'b0), .reg_we(reg_we), .reg_re(1'b0), .reg_addr(reg_addr), .reg_wdata(reg_wdata), .reg_rdata(),
        .pix_stable(1'b1), .display(1'b1), .res(), .vblank_start(), .line_late(line_late), .blit_done(blit_done),
        .app_en(app_en), .app_cmd(app_cmd), .app_addr(app_addr), .app_rdy(app_rdy), .app_wdf_wren(app_wdf_wren),
        .app_wdf_data(app_wdf_data), .app_wdf_mask(app_wdf_mask), .app_wdf_rdy(app_wdf_rdy),
        .app_rd_data_valid(app_rd_data_valid), .app_rd_data(app_rd_data),
        .clk_pix(clk_pix), .rst_pix(rst_pix), .res_pix(res_pix), .red(), .green(), .blue(), .de(), .hsync(), .vsync());

    int errors = 0;
    function automatic void fail(input string what);
        errors++;
        if (errors <= 20) $display("FAIL at %0.3f us: %s", $realtime / 1000.0, what);
    endfunction

    int clocks = 0, late = 0, fetch_max = 0, lines_b = 0;
    bit in_b = 0;
    always @(posedge clk_pix) if (in_b && dut.u_timing.de && dut.u_timing.x == 11'd0) lines_b++;
    int cmds = 0, writes = 0, reads = 0, busy_clocks = 0;           // the controller's port, while a blit is timed
    bit timing = 0;
    always @(posedge clk) begin
        clocks++;
        if (line_late) late++;
        if (dut.fetch_time > fetch_max) fetch_max = dut.fetch_time;
        if (timing) begin
            if (app_en && app_rdy) begin cmds++; if (app_cmd == 3'd0) writes++; else reads++; end
            if (app_en && !app_rdy) busy_clocks++;
        end
    end

    // ---- The 68030, as in tb_blit.sv -------------------------------------------------------------------------------------
    int pace = 38, last = 0;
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
        reg_we = 1'b0;
        bus.put();
    endtask
    task automatic wr_mem(input int at, input logic [3:0] bytes, input logic [31:0] data);
        turn();
        mem_addr = at[23:2];
        #0.1;
        while (!mem_room) begin @(posedge clk); #0.5; end
        mem_wr = 1'b1;  mem_be = bytes;  mem_wdata = data;
        @(posedge clk); #0.5;
        mem_wr = 1'b0;
        bus.put();
    endtask
    task automatic rd_mem(input int at, output logic [31:0] data);
        int n;
        turn();
        mem_rd = 1'b1;  mem_addr = at[23:2];
        @(posedge clk); #0.5;
        mem_rd = 1'b0;
        n = 1;
        while (!mem_valid) begin
            @(posedge clk); #0.5;
            n++;
            if (n > 200000) begin fail("a read is never answered"); break; end
        end
        data = mem_rdata;
        @(posedge clk); #0.5;
        last = clocks;
        bus.put();
    endtask

    localparam int BLT = 'hE50000;
    localparam int SRC = 0, SPITCH = 1, DST = 2, DPITCH = 3, SIZE = 4, FG = 5, BG = 6, KEY = 7, GO = 8, STATUS = 9;
    task automatic blt_wr(input int r, input logic [31:0] v); wr_mem(BLT + 4 * r, 4'hF, v); endtask
    task automatic blt_rd(input int r, output logic [31:0] v); rd_mem(BLT + 4 * r, v); endtask
    int credit = 0;
    task automatic go(input logic [31:0] v);
        logic [31:0] st;
        while (credit == 0) begin blt_rd(STATUS, st); credit = st[4:0]; end
        blt_wr(GO, v);
        credit--;
    endtask
    function automatic logic [31:0] go_word(input int op, input int rop, input bit deep);
        return {23'd0, deep, rop[3:0], 2'b00, op[1:0]};
    endfunction
    task automatic setup(input int src, input int spitch, input int dst, input int dpitch, input int w, input int h,
                         input int fg, input int bg);
        blt_wr(SRC, src);  blt_wr(SPITCH, spitch & 'hFFFFFF);  blt_wr(DST, dst);  blt_wr(DPITCH, dpitch & 'hFFFFFF);
        blt_wr(SIZE, {h[15:0], w[15:0]});  blt_wr(FG, fg);  blt_wr(BG, bg);
    endtask

    function automatic string pad(input string s, input int n);
        string t = s;
        while (t.len() < n) t = {t, " "};
        return t;
    endfunction
    // one blit, from GO until the last write has gone to the controller
    task automatic timed(input logic [31:0] gw, input string what, input int bytes_moved);
        int t0, t1;
        cmds = 0;  writes = 0;  reads = 0;  busy_clocks = 0;
        go(gw);
        t0 = clocks;
        timing = 1;
        while (dut.u_blit.busy !== 1'b0) @(posedge clk);
        while (dut.u_mem.writes_done !== 1'b1) @(posedge clk);
        t1 = clocks;
        timing = 0;
        $display("TIME  %s %7d clocks, %6.1f us, %5.0f MB/s; the controller took %0d reads, %0d writes, and wasn't ready for %0d clocks",
                 pad(what, 46), t1 - t0, (t1 - t0) / 100.0, bytes_moved / ((t1 - t0) * 10.0e-9) / 1.0e6,
                 reads, writes, busy_clocks);
    endtask

    localparam int A = 'h000000, B = 'h010000, SCREEN = 'h200000;
    task automatic the_blits(input string when);
        $display("---- %s", when);
        setup(0, 0, A, 2048, 1024, 32, 'h5A5A, 0);
        timed(go_word(0, 3, 1), "FILL 64 KB (1024 x 32 at 16 bits)", 65536);
        setup(A, 2048, B, 2048, 1024, 32, 0, 0);
        timed(go_word(1, 3, 1), "COPY 64 KB to another place", 2 * 65536);
        setup(B + 2048, 2048, B, 2048, 1024, 31, 0, 0);
        timed(go_word(1, 3, 1), "COPY: scroll it up a line", 2 * 63488);
        setup(B, 2048, B + 2048, 2048, 1024, 31, 0, 0);
        timed(go_word(1, 3, 1), "COPY: scroll it down a line", 2 * 63488);
        setup(B + 2, 2048, B, 2048, 1023, 32, 0, 0);
        timed(go_word(1, 3, 1), "COPY: scroll it left a pixel", 2 * 65472);
        setup(0, 0, A, 2048, 1024, 32, 'hFFFF, 0);
        timed(go_word(0, 6, 1), "FILL with XOR, 64 KB read and written", 2 * 65536);
        setup(A, 128, B, 2048, 1024, 32, 'hFFFF, 'h0010);
        timed(go_word(2, 3, 1), "EXPAND 1 bit to 16, 64 KB written", 65536);
        // small things, one after another, as fast as the 68030 can send them
        begin
            int t0, t1;
            setup(0, 0, B, 2048, 16, 16, 'h1234, 0);
            t0 = clocks;
            for (int i = 0; i < 32; i++) begin
                blt_wr(DST, B + 32 * (i % 32) + 2048 * 16 * (i / 32));
                go(go_word(0, 3, 1));
            end
            while (dut.u_blit.busy !== 1'b0) @(posedge clk);
            t1 = clocks;
            $display("TIME  %s %7d clocks, %6.2f us each (DST and GO for each)", pad("32 FILLs of 16 x 16 at 16 bits", 46), t1 - t0, (t1 - t0) / 100.0 / 32);
            setup(A, 1, B, 2048, 8, 16, 'hFFFF, 0);
            t0 = clocks;
            for (int i = 0; i < 64; i++) begin
                blt_wr(SRC, A + 16 * i);
                blt_wr(DST, B + 16 * (i % 64));
                go(go_word(2, 3, 1));
            end
            while (dut.u_blit.busy !== 1'b0) @(posedge clk);
            t1 = clocks;
            $display("TIME  %s %7d clocks, %6.2f us each (SRC, DST and GO for each)", pad("64 characters, 8 x 16 at 16 bits", 46), t1 - t0, (t1 - t0) / 100.0 / 64);
        end
    endtask

    // ---- The run ---------------------------------------------------------------------------------------------------------
    logic [31:0] got, want;
    int xs [8] = '{0, 504, 505, 506, 507, 508, 996, 1000};
    int checked = 0;
    initial begin
        #2000 sys_rst = 1'b0;
        wait (ready === 1'b1);
        $display("---- the controller is ready after %0.1f us", $realtime / 1000.0);
        repeat (100) @(posedge clk);

        // a copy whose result depends on the order of reads and writes: the left and right halves of 16 rows filled with
        // two colours each, then copied 5 bytes to the left, over themselves, at 8 bits per pixel
        for (int r = 0; r < 16; r++) begin
            setup(0, 0, A + 1024 * r, 1024, 512, 1, r * 16 + 1, 0);
            go(go_word(0, 3, 0));
            blt_wr(DST, A + 1024 * r + 512);  blt_wr(FG, r * 16 + 2);
            go(go_word(0, 3, 0));
        end
        setup(A + 5, 1024, A, 1024, 1000, 16, 0, 0);
        go(go_word(1, 3, 0));
        while (dut.u_blit.busy !== 1'b0) @(posedge clk);
        for (int r = 0; r < 16; r += 3) foreach (xs[i]) begin
            rd_mem(A + 1024 * r + (xs[i] & ~3), got);
            for (int k = 0; k < 4; k++)                 // what was 5 bytes to the right; from 1,000 on, as it was
                want[31 - 8 * k -: 8] = (((xs[i] & ~3) + k) < 507) ? r * 16 + 1 : r * 16 + 2;
            if (got !== want) fail($sformatf("row %0d, byte %0d: %h, not %h", r, xs[i] & ~3, got, want));
            checked++;
        end
        $display("---- a copy over itself, 5 bytes to the left: %0d longwords read back, %0d wrong", checked, errors);

        the_blits("A. without the screen");

        // the screen: 1024 x 768 at 16 bits per pixel, from SCREEN
        wr_reg(8'h08, 8'h22);
        wr_reg(8'h0D, 8'h20);  wr_reg(8'h0E, 8'h00);  wr_reg(8'h0F, 8'h00);
        wr_reg(8'h10, 8'h08);  wr_reg(8'h11, 8'h00);
        rst_pix = 1'b1;  #100;  res_pix = 2'd2;  #700;
        @(posedge clk_pix); #1;
        rst_pix = 1'b0;
        wait (dut.u_gfx.graphics === 1'b1);
        // A frame starts with 35 blank lines, 0.7 ms, which would cover all of section B: skip to the line before
        // the first visible one, so that the screen fetches its lines all through it
        @(negedge clk_pix);
        while (dut.u_timing.h != 11'd20) @(negedge clk_pix);
        dut.u_timing.v = dut.u_timing.v_start - 10'd2;
        repeat (4000) @(posedge clk);
        in_b = 1;
        the_blits("B. with the screen at 1024 x 768 x 16: a FILL's reads are the screen's");
        in_b = 0;

        $display("---- the screen: %0d lines shown in section B, %0d came late; the longest line fetch took %0d clocks",
                 lines_b, late, fetch_max);
        if (lines_b < 20) fail($sformatf("only %0d lines were shown in section B", lines_b));
        if (late != 0) fail($sformatf("%0d lines came late", late));
        if (errors == 0) $display("TB PASS (tb_blit_ddr3)");
        else             $display("TB FAIL (tb_blit_ddr3): %0d errors", errors);
        $finish;
    end

    initial begin
        #100ms;
        $display("TB FAIL (tb_blit_ddr3): out of time");
        $finish;
    end

endmodule
