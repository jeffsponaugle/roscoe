// tb_gfxmem.sv - checks graphics memory (gfxmem.v): the 68030 and the screen at the DDR3 together
//
// Revision 2, 18 Dec 2026. It prints TB PASS or TB FAIL. check-video.ps1 runs it.
//   Revision 2: for gfxmem.v's revision 2. Its port for the blitter is tied off here; tb_blit.sv uses it.
//   Revision 1, 17 Dec 2026.
//
// ddr3_standin.sv takes the place of AMD's controller. The bench keeps its own copy of the memory, and first finds
// out where in the DDR3 each block goes, by reading a few and watching the controller's port. Then it checks:
//   * that nothing happens before the DDR3 is ready: reads give 0 at once, and writes are dropped;
//   * that each block has a place of its own;
//   * the 68030's reads and writes, of any bytes, at any pace, and in the read buffer too;
//   * the screen's lines, of any length, into either buffer;
//   * who goes first. A lower one may only go when no higher one has been waiting for a few clocks;
//   * a controller that stalls: the queue takes 16 writes and then says so, a line that has waited for 10 us
//     overtakes them all, and a line that isn't complete when the next one is asked for counts as late;
//   * a controller that takes 200 reads before it answers one: 64 of them can be on their way, and no more;
//   * the two times it measures, against the bench's own count. They stop at 65,535;
//   * a reset in the middle of a line, with the queue full, and in the middle of a read.

`timescale 1ns / 1ps

module tb_gfxmem;

    localparam int URGENT = 1000;

    // ---- Clocks, the controller and the design ---------------------------------------------------------------
    logic clk100 = 1'b0, clk_pix = 1'b0, sys_rst = 1'b1;
    always #5 clk100 = ~clk100;
    always #7.692 clk_pix = ~clk_pix;

    wire         clk, rst, ready;
    wire         app_en, app_rdy, app_wdf_wren, app_wdf_rdy, app_rd_data_valid;
    wire [2:0]   app_cmd;
    wire [27:0]  app_addr;
    wire [127:0] app_wdf_data, app_rd_data;
    wire [15:0]  app_wdf_mask;
    wire [15:0]  dq;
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

    logic         rd = 1'b0, wr = 1'b0, line_req = 1'b0, line_buf = 1'b0;
    logic [23:2]  addr = '0;
    logic [3:0]   be = '0;
    logic [31:0]  wdata = '0;
    wire          room, valid, writes_done, line_late;
    wire  [31:0]  rdata;
    wire  [15:0]  wait_time, fetch_time;
    logic [23:4]  line_addr = '0;
    logic [7:0]   line_len = '0, buf_addr = '0;
    wire  [127:0] buf_data;
    gfxmem #(.URGENT(URGENT)) dut (
        .clk(clk), .rst(rst), .ready(ready), .rd(rd), .wr(wr), .addr(addr), .be(be), .wdata(wdata), .room(room),
        .valid(valid), .rdata(rdata), .writes_done(writes_done), .wait_time(wait_time),
        .b_rd_req(1'b0), .b_rd_addr(20'd0), .b_rd_tag(10'd0), .b_rd_take(), .b_rd_valid(), .b_rd_vtag(),
        .b_wr_req(1'b0), .b_wr_addr(20'd0), .b_wr_data(128'd0), .b_wr_mask(16'hFFFF), .b_wr_take(),
        .clk_pix(clk_pix), .line_req(line_req), .line_addr(line_addr), .line_len(line_len), .line_buf(line_buf),
        .buf_addr(buf_addr), .buf_data(buf_data), .line_late(line_late), .fetch_time(fetch_time),
        .app_en(app_en), .app_cmd(app_cmd), .app_addr(app_addr), .app_rdy(app_rdy), .app_wdf_wren(app_wdf_wren),
        .app_wdf_data(app_wdf_data), .app_wdf_mask(app_wdf_mask), .app_wdf_rdy(app_wdf_rdy),
        .app_rd_data_valid(app_rd_data_valid), .app_rd_data(app_rd_data));

    int errors = 0;
    function automatic void fail(input string what);
        errors++;
        if (errors <= 40) $display("FAIL at %0.3f us: %s", $realtime / 1000.0, what);
        if (errors == 40) begin                         // that's enough to go on
            $display("TB FAIL (tb_gfxmem): stopped after 40 errors");
            $finish;
        end
    endfunction

    // ---- The bench's copy of the memory, and where each block is ----------------------------------------------
    logic [31:0] m [0:4194303];
    logic [19:0] block_at [0:1048575];                  // by the stand-in's place()
    bit          known = 0;
    logic [27:0] base, image [20];                      // a block's place in the DDR3 is an XOR of these
    function automatic logic [31:0] first_value(input int a);
        return (a * 32'h9E3779B1) ^ (a >> 5);
    endfunction
    function automatic logic [31:0] merge(input logic [31:0] old, input logic [3:0] bytes, input logic [31:0] data);
        for (int i = 0; i < 4; i++) if (bytes[i]) old[8*i +: 8] = data[8*i +: 8];
        return old;
    endfunction

    // ---- Watching the controller's port -------------------------------------------------------------------------
    int  now = 0;
    int  w_pushed [$];                                  // the clock of each write that has no command yet
    logic [19:0] w_block [$];
    int  w_handed = 0;                                  // how many of those have handed over their data,
    int  w_handed_at = 0;                               // and when the last one did
    int  r_at = -1;                                     // the clock of a read that has no command yet
    logic [19:0] r_block;
    int  l_at = -1;                                     // the clock of a line that has blocks to go
    logic [19:0] l_block;
    int  l_left = 0, l_cmds = 0, w_cmds = 0, r_cmds = 0, l_late = 0;
    logic [19:0] o_block;                               // the same for the line before, for a few clocks
    int  o_left = 0, o_until = 0;
    bit  order = 0;                                     // the 68030 and the lines use different halves: check the order
    bit  en_was = 0, rdy_was = 0, wren_was = 0, wrdy_was = 0, req_was = 0;
    logic [27:0] last_read;
    logic [19:0] blk;
    always @(posedge clk) begin
        now++;
        if (line_late) l_late++;
        if (rst) begin
            w_pushed.delete(); w_block.delete(); w_handed = 0;
            r_at = -1; l_at = -1; l_left = 0;
            en_was = 0; wren_was = 0;
        end else begin
            // data that has been handed over
            if (app_wdf_wren && (!wren_was || wrdy_was)) begin w_handed++; w_handed_at = now; end
            // a new command. It was chosen a clock ago.
            if (app_en && (!en_was || rdy_was) && known) begin
                blk = block_at[ddr.place(app_addr)];
                if (app_cmd == 3'd0) begin
                    w_cmds++;
                    if (w_block.size() == 0) fail("a write nobody asked for");
                    else begin
                        if (w_block[0] !== blk) fail($sformatf("a write to block %h, not %h", blk, w_block[0]));
                        if (order && l_left != 0 && now - l_at > URGENT + 8 && w_handed_at > l_at + URGENT + 6)
                            fail("a write goes before a line that has waited for 10 us");
                        void'(w_block.pop_front());
                        void'(w_pushed.pop_front());
                        w_handed--;
                    end
                end else if (r_at >= 0 && blk === r_block && !(order && blk[19])) begin
                    r_cmds++;
                    r_at = -1;
                    if (w_block.size() != 0) fail("a read goes before a write that was there first");
                    if (order && l_left != 0 && now - l_at > URGENT + 8) fail("a read goes before a line that has waited for 10 us");
                end else if (l_left != 0 && blk === l_block) begin
                    l_cmds++;
                    l_left--;
                    l_block++;
                    if (order && now - l_at < URGENT - 2) begin
                        if (w_pushed.size() != 0 && now - w_pushed[0] > 4) fail("a line goes before a write");
                        if (r_at >= 0 && now - r_at > 4)                   fail("a line goes before a read");
                    end
                end else if (o_left != 0 && blk === o_block && now <= o_until) begin
                    l_cmds++;                           // the old line, until the design has seen the new one
                    o_left--;
                    o_block++;
                end else fail($sformatf("a read of block %h, which nobody asked for", blk));
            end
            if (app_en && app_rdy && app_cmd == 3'd1) last_read = app_addr;
            en_was = app_en;  rdy_was = app_rdy;  wren_was = app_wdf_wren;  wrdy_was = app_wdf_rdy;
            // what has just been asked for
            if (wr && ready) begin
                if (!room) fail("the bench writes without room");
                w_pushed.push_back(now);
                w_block.push_back(addr[23:4]);
            end
            if (writes_done && w_block.size() != 0 && !(wr && w_block.size() == 1)) fail("writes_done while a write has no command");
        end
        if (line_req !== req_was) begin                 // a new line takes over, whatever is left of the old one
            req_was = line_req;
            if (ready && !rst) begin
                o_block = l_block;  o_left = l_left;  o_until = now + 5;
                l_block = line_addr;
                l_left  = line_len;
                l_at    = now + 2;
            end
        end
    end

    // ---- The 68030 ------------------------------------------------------------------------------------------------------
    int cpu_reads = 0, cpu_writes = 0, hits = 0, longest_read = 0, full_waits = 0;
    task automatic write(input logic [23:2] a, input logic [3:0] bytes, input logic [31:0] data);
        #0.5;
        while (!room) begin full_waits++; @(posedge clk); #0.5; end
        wr = 1'b1;  addr = a;  be = bytes;  wdata = data;
        if (ready) m[a] = merge(m[a], bytes, data);
        @(posedge clk); #0.5;
        wr = 1'b0;  addr = $urandom;  be = $urandom;  wdata = $urandom;
        cpu_writes++;
    endtask
    task automatic read(input logic [23:2] a);
        logic [31:0] want;
        int started, n;
        #0.5;
        want = ready ? m[a] : 32'd0;
        started = r_cmds;
        rd = 1'b1;  addr = a;
        r_block = a[23:4];
        if (ready && !(dut.b_full && dut.b_block == a[23:4])) r_at = now + 1;
        @(posedge clk); #0.5;
        rd = 1'b0;  addr = $urandom;
        n = 1;
        while (!valid) begin
            @(posedge clk); #0.5;
            n++;
            if (n > 100000) begin fail("a read is never answered"); return; end
        end
        if (rdata !== want) fail($sformatf("address %h reads %h, not %h", {a, 2'b00}, rdata, want));
        if (wait_time !== ((n > 65535) ? 16'hFFFF : 16'(n))) fail($sformatf("wait_time is %0d after a read of %0d clocks", wait_time, n));
        if (n == 1) hits++;
        if (n > longest_read) longest_read = n;
        cpu_reads++;
        @(posedge clk); #0.5;
        if (valid !== 1'b0) fail("valid is more than one clock long");
        if (rdata !== want) fail("the answer doesn't stay");
        if (wait_time !== 16'd0) fail("wait_time doesn't go back to 0");
    endtask

    // ---- The screen -----------------------------------------------------------------------------------------------------------
    int lines = 0, longest_line = 0;
    task automatic ask(input logic [19:0] block, input int len, input bit which);
        @(posedge clk_pix); #0.5;
        line_addr = block;  line_len = len;  line_buf = which;  line_req = !line_req;
        repeat (6) @(posedge clk);                      // by now the design has seen it
    endtask
    task automatic complete;                            // until the last line is there, and its time is right
        int t0, n, took;
        t0 = now;
        n  = 0;
        while (fetch_time === 16'd0 && now - t0 < 10) begin @(posedge clk); #0.5; end
        while (fetch_time !== 16'd0) begin
            n = fetch_time;
            @(posedge clk); #0.5;
            if (now - t0 > 200000) begin fail("a line is never complete"); return; end
        end
        took = (now - 1 - l_at > 65535) ? 65535 : now - 1 - l_at;
        if (n - took > 2 || n - took < -2) fail($sformatf("fetch_time was %0d for a line of %0d clocks", n, now - 1 - l_at));
        if (n > longest_line) longest_line = n;
        if (l_left != 0) fail("a line counts as complete before all of it was asked for");
        lines++;
    endtask
    task automatic compare(input logic [19:0] block, input int len, input bit which);
        logic [127:0] want;
        logic [21:0]  a;
        for (int i = 0; i < len; i++) begin
            @(posedge clk_pix); #0.5 buf_addr = {which, 7'(i)};
            @(posedge clk_pix); #0.5;
            a = {20'(block + i), 2'b00};
            want = {m[a + 3], m[a + 2], m[a + 1], m[a]};
            if (buf_data !== want) begin
                fail($sformatf("block %0d of the line at %h is %h, not %h", i, {block, 4'h0}, buf_data, want));
                return;
            end
        end
    endtask

    // ---- The test ---------------------------------------------------------------------------------------------------------------
    logic [21:0] a, near;
    logic [19:0] l0, l1;
    int          n0, n1, t, taken, w0, r0, c0, late0;
    bit          done;
    logic [27:0] im;
    bit          seen [0:1048575];
    initial begin
        for (int i = 0; i < 4194304; i++) m[i] = first_value(i);

        // before the DDR3 is ready, and during the reset
        #200 sys_rst = 1'b0;
        wait (rst === 1'b0);
        repeat (5) @(posedge clk);
        if (ready !== 1'b0) fail("the bench's start is too late");
        for (int i = 0; i < 20; i++) begin
            write($urandom, $urandom, $urandom);
            if (room !== 1'b1 || writes_done !== 1'b1) fail("a write before the start isn't dropped");
        end
        n0 = hits;
        for (int i = 0; i < 20; i++) read($urandom);
        if (hits != n0 + 20) fail("a read before the start isn't answered at once");
        ask(20'h12345, 40, 0);
        repeat (20) @(posedge clk);
        if (fetch_time !== 16'd0) fail("a line before the start isn't ignored");
        wait (ready === 1'b1);
        repeat (20) @(posedge clk);
        if (l_late != 0 || fetch_time !== 16'd0 || ddr.writes != 0 || ddr.reads != 0) fail("something is left from before the start");

        // where each block goes
        for (int k = -1; k < 20; k++) begin
            @(posedge clk); #0.5;
            rd = 1'b1;  addr = (k < 0) ? 22'd0 : 22'd4 << k;
            @(posedge clk); #0.5 rd = 1'b0;
            while (!valid) begin @(posedge clk); #0.5; end
            if (k < 0) base = last_read;
            else       image[k] = last_read ^ base;
            @(posedge clk);
        end
        im = base;
        for (int i = 0; i < 1048576; i++) begin         // all blocks, in Gray code's order: one bit changes each time
            l0 = i ^ (i >> 1);
            if (i != 0) for (int k = 0; k < 20; k++) if (i[k]) begin im = im ^ image[k]; break; end
            if (seen[ddr.place(im)]) begin fail($sformatf("block %h shares its place with another", l0)); break; end
            seen[ddr.place(im)]     = 1;
            block_at[ddr.place(im)] = l0;
            ddr.mem[ddr.place(im)]  = {m[{l0, 2'd3}], m[{l0, 2'd2}], m[{l0, 2'd1}], m[{l0, 2'd0}]};
        end
        known = 1;
        @(posedge clk); #0.5;                           // the read buffer still has what was there before
        write(22'h200000, 4'hF, m[22'h200000]);
        repeat (50) @(posedge clk);
        $display("  1,048,576 blocks, each in a place of its own");

        // the 68030 alone: any bytes, often near the last one
        near = $urandom;
        for (int i = 0; i < 12000; i++) begin
            if ($urandom_range(7) == 0) near = $urandom;
            a = ($urandom_range(3) == 0) ? $urandom : near + $urandom_range(12);
            if ($urandom_range(1)) write(a, $urandom, $urandom);
            else                   read(a);
            if ($urandom_range(3) == 0) repeat ($urandom_range(40)) @(posedge clk);
        end
        if (hits < 500) fail("the read buffer is hardly ever used");
        $display("  the 68030 alone: %0d writes, %0d reads, %0d of them from the read buffer", cpu_writes, cpu_reads, hits);

        // the screen alone: each length, some at the very top of the memory
        for (int i = 0; i < 260; i++) begin
            n0 = (i < 6) ? ((i < 3) ? 40 + 10*i + 4*(i == 2) : 80 + 20*(i - 3) + 8*(i == 5)) : $urandom_range(1, 128);
            l0 = (i % 10 == 9) ? 20'hFFFFF - $urandom_range(130) : $urandom;
            ask(l0, n0, i[0]);
            complete();
            compare(l0, n0, i[0]);
        end
        if (l_late != 0) fail("a line counts as late, with nothing else going on");
        $display("  the screen alone: %0d lines, the longest took %0d clocks", lines, longest_line);

        // both together, the 68030 in the lower half and the lines in the upper one, at any pace
        order = 1;
        w0 = cpu_writes; r0 = cpu_reads; c0 = lines;
        done = 0;
        longest_line = 0;
        fork
            begin
                for (int p = 0; p < 60; p++) begin
                    n0 = $urandom_range(3);             // flat out, like the slot, or slower
                    t  = $urandom_range(3);             // mostly reads, or mostly writes
                    near = {1'b0, 21'($urandom)};
                    for (int i = 0; i < 250; i++) begin
                        a = {1'b0, 21'(($urandom_range(5) == 0) ? $urandom : near + i)};
                        if ($urandom_range(3) < t) write(a, ($urandom_range(2) == 0) ? $urandom : 4'hF, $urandom);
                        else                       read(a);
                        if (n0 != 0) repeat (n0 * 15) @(posedge clk);
                    end
                end
                done = 1;
            end
            begin
                bit which;
                which = 0;
                while (!done) begin
                    l0 = {1'b1, 19'($urandom)};
                    if (l0 > 20'hFFF7F) l0 = 20'hFFF00;
                    n1 = $urandom_range(1, 128);
                    ask(l0, n1, which);
                    complete();
                    compare(l0, n1, which);
                    which = !which;
                    repeat ($urandom_range(300)) @(posedge clk);
                end
            end
        join
        if (l_late != 0) fail("a line counts as late that wasn't");
        $display("  together: %0d writes, %0d reads and %0d lines; the longest line took %0d clocks, the longest read %0d",
                 cpu_writes - w0, cpu_reads - r0, lines - c0, longest_line, longest_read);

        // A controller that stalls, with a line, writes and a read waiting
        for (int round = 0; round < 12; round++) begin
            ddr.busy  = (round % 3) * 30;
            c0 = l_cmds; w0 = w_cmds;
            @(posedge clk); #0.5;
            ddr.stall = 1400;
            l0 = {1'b1, 11'($urandom), 8'h00};
            n1 = (round < 6) ? 128 : $urandom_range(1, 128);
            repeat (round) @(posedge clk);
            ask(l0, n1, round[0]);
            taken = 0;
            while (room) begin
                write(22'h1000 + 4 * taken, 4'hF, $urandom);
                taken++;
                if (taken > 30) break;
            end
            if (taken < 16 || taken > 18) fail($sformatf("the queue took %0d writes", taken));
            repeat (20) @(posedge clk);
            if (writes_done !== 1'b0) fail("writes_done while the queue is full");
            fork
                begin
                    for (int i = 0; i < 12; i++) write(22'h2000 + i, 4'hF, $urandom);   // they wait for room
                    read(22'h1000);
                end
                begin
                    complete();
                    if (l_cmds - c0 != n1) fail($sformatf("%0d blocks were read for a line of %0d", l_cmds - c0, n1));
                    compare(l0, n1, round[0]);
                end
            join
            repeat (100) @(posedge clk);
            if (writes_done !== 1'b1) fail("writes_done stays low");
            for (int i = 0; i < taken; i++) read(22'h1000 + 4 * i);
            for (int i = 0; i < 12; i++)    read(22'h2000 + i);
        end
        if (longest_line < 1400) fail("the stall didn't hold the line up");
        if (full_waits == 0) fail("no write ever had to wait for room");
        if (l_late != 0) fail("a line counts as late, though nobody had asked for the next one");
        $display("  a controller that stalls: the queue took %0d writes; a line took %0d clocks, a read %0d", taken, longest_line, longest_read);

        // a controller that takes 200 reads before it answers one
        ddr.busy    = 10;
        ddr.latency = 300;
        ddr.most    = 200;
        for (int i = 0; i < 4; i++) begin
            c0 = l_cmds;
            l0 = {1'b1, 11'($urandom), 8'h00};
            ask(l0, 128, i[0]);
            repeat (250) @(posedge clk);
            if (l_cmds - c0 != 64) fail($sformatf("%0d reads are on their way, not 64", l_cmds - c0));
            complete();
            compare(l0, 128, i[0]);
        end
        ddr.latency = 20;
        ddr.most    = 60;

        // a read and a line that take longer than 0.65 ms
        ddr.stall = 70000;
        l0 = {1'b1, 11'($urandom), 8'h00};
        ask(l0, 10, 0);
        fork
            read(22'h1234);
            complete();
        join
        compare(l0, 10, 0);
        if (longest_line != 65535 || longest_read < 70000) fail("that stall was too short");

        // the 68030 flat out all the time: the lines still come
        ddr.busy = 10;
        longest_line = 0;
        done = 0;
        fork
            begin
                for (int i = 0; i < 30000; i++) write({1'b0, 21'($urandom)}, 4'hF, $urandom);
                done = 1;
            end
            while (!done) begin
                l0 = {1'b1, 11'($urandom), 8'h00};
                ask(l0, 128, 0);
                complete();
                compare(l0, 128, 0);
            end
        join
        if (longest_line > URGENT + 400) fail("a line had to wait for too long");
        $display("  writes without a pause: the longest line took %0d clocks", longest_line);

        // lines that come too late
        for (int round = 0; round < 40; round++) begin
            late0 = l_late;
            l0 = {1'b1, 11'($urandom), 8'h00};
            l1 = {1'b1, 11'($urandom), 8'h80};
            n0 = $urandom_range(20, 128);
            n1 = $urandom_range(1, 128);
            c0 = l_cmds;
            ask(l0, n0, 1'b0);
            case (round % 4)
                0: repeat ($urandom_range(4, 30)) @(posedge clk);       // before all of it has been asked for
                1: while (l_left != 0) @(posedge clk);                  // when all has, but not all has come
                2: begin ddr.stall = 3000; repeat (2100) @(posedge clk); end
                3: begin repeat ($urandom_range(6, 20)) @(posedge clk); ddr.stall = 300; repeat (200) @(posedge clk); end
            endcase
            taken = (l_cmds - c0 < n0) || fetch_time !== 16'd0;
            ask(l1, n1, 1'b1);
            complete();
            repeat (3) @(posedge clk);
            if (taken && l_late != late0 + 1) fail($sformatf("round %0d: %0d lines count as late", round, l_late - late0));
            compare(l1, n1, 1'b1);
            if (round % 4 == 0 && l_cmds - c0 >= n0 + n1 && n0 > 60) fail("the rest of a late line is still fetched");
            repeat ($urandom_range(60)) @(posedge clk);
        end
        $display("  late lines: %0d, and each time the next one was right", l_late);

        // a reset in the middle of it all. What was on its way is gone.
        order = 0;
        for (int round = 0; round < 12; round++) begin
            near = 22'h310000 + 64 * round;
            read(near);                                 // this one stays in the read buffer
            case (round % 3)
                0: begin                                // a line's blocks are on their way
                    ask($urandom, 128, 0);
                    while (ddr.due.size() < 5) @(posedge clk);
                end
                1: begin                                // the queue is full, and a line waits as well
                    ddr.stall = 400;
                    ask($urandom, 128, 0);
                    for (int i = 0; i < 30 && room; i++) write(22'h300000 + i, 4'hF, $urandom);
                    if (room) fail("the queue isn't full");
                end
                2: begin                                // a read, which may have gone to the controller
                    ddr.stall = round[0] ? 400 : 0;
                    @(posedge clk); #0.5;
                    rd = 1'b1;  addr = 22'h320000 + round;
                    r_block = addr[23:4];  r_at = now + 1;
                    @(posedge clk); #0.5 rd = 1'b0;
                    repeat ($urandom_range(1, 12)) @(posedge clk);
                end
            endcase
            sys_rst = 1'b1;
            wait (rst === 1'b1);
            repeat (4) @(posedge clk); #0.5;
            if (app_en !== 1'b0 || app_wdf_wren !== 1'b0 || fetch_time !== 16'd0 || wait_time !== 16'd0 || writes_done !== 1'b1 || room !== 1'b1)
                fail("a reset doesn't stop everything");
            ddr.stall = 0;
            sys_rst = 1'b0;
            wait (rst === 1'b0);
            while (ready !== 1'b1) begin
                @(posedge clk); #0.5;
                if (valid !== 1'b0) fail("a read from before a reset is answered after it");
            end
            repeat (5) @(posedge clk);
            n0 = hits;
            read(near);
            if (hits != n0) fail("the read buffer is still full after a reset");
            for (int i = 0; i < 40; i++) write(22'h300000 + i, 4'hF, $urandom);
            for (int i = 0; i < 40; i++) read(22'h300000 + i);
            l0 = {1'b1, 11'($urandom), 8'h00};
            ask(l0, 100, 1);
            complete();
            compare(l0, 100, 1);
        end
        $display("  12 resets in the middle of it all");
        repeat (200) @(posedge clk);
        if (w_block.size() != 0 || l_left != 0) fail("something is left over");
        errors += ddr.errors;
        if (errors == 0) $display("TB PASS (tb_gfxmem)");
        else             $display("TB FAIL (tb_gfxmem): %0d errors", errors);
        $finish;
    end

    initial begin
        #200_000_000;
        $display("TB FAIL (tb_gfxmem): it never finished");
        $finish;
    end

endmodule
