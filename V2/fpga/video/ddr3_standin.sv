// ddr3_standin.sv - for the testbenches: stands in for AMD's DDR3 controller and the DDR3 behind it
//
// Revision 1, 17 Dec 2026. tb_gfxmem.sv, tb_videocard.sv and tb_gfx_test.sv use it. tb_ddr3.sv has the real one.
//
// It has the real one's name and ports (AMD's UG586, the native port at 4:1), and it's as awkward as that port is
// allowed to be: it's ready when it likes, its answers take as long as they like, and it stops for a refresh. The
// benches can make it wait for longer still. It keeps to one order for all, as the real one is set up to do.
//
// It checks what the port asks of its user:
//   * a command, or data, that hasn't been taken yet has to stay as it is;
//   * a write's data comes no later than two clocks after its command;
//   * addresses are whole blocks of 16 bytes, in the one rank there is;
//   * nothing comes before the start-up has finished.
// Its memory starts unknown, like the real one's. What it finds wrong counts in "errors".
// At the end there's a stand-in for the PLL that feeds the real one.

`timescale 1ns / 1ps

module ddr3_pt (
    inout  wire [15:0]  ddr3_dq,
    inout  wire [1:0]   ddr3_dqs_n, ddr3_dqs_p,
    output wire [13:0]  ddr3_addr,
    output wire [2:0]   ddr3_ba,
    output wire         ddr3_ras_n, ddr3_cas_n, ddr3_we_n, ddr3_reset_n,
    output wire [0:0]   ddr3_ck_p, ddr3_ck_n, ddr3_cke, ddr3_cs_n, ddr3_odt,
    output wire [1:0]   ddr3_dm,
    input  wire         sys_clk_i, clk_ref_i,
    input  wire [27:0]  app_addr,
    input  wire [2:0]   app_cmd,
    input  wire         app_en,
    input  wire [127:0] app_wdf_data,
    input  wire         app_wdf_end,
    input  wire [15:0]  app_wdf_mask,
    input  wire         app_wdf_wren,
    output logic [127:0] app_rd_data = 'x,
    output logic        app_rd_data_end = 1'b0, app_rd_data_valid = 1'b0,
    output logic        app_rdy = 1'b0, app_wdf_rdy = 1'b0,
    input  wire         app_sr_req, app_ref_req, app_zq_req,
    output wire         app_sr_active, app_ref_ack, app_zq_ack,
    output wire         ui_clk,
    output logic        ui_clk_sync_rst = 1'b1,
    output logic        init_calib_complete = 1'b0,
    output logic [11:0] device_temp = 12'd0,
    input  wire         sys_rst
);

    assign {ddr3_dq, ddr3_dqs_n, ddr3_dqs_p} = 'z;
    assign {ddr3_addr, ddr3_ba, ddr3_ras_n, ddr3_cas_n, ddr3_we_n, ddr3_reset_n} = '0;
    assign {ddr3_ck_p, ddr3_ck_n, ddr3_cke, ddr3_cs_n, ddr3_odt, ddr3_dm} = '0;
    assign {app_sr_active, app_ref_ack, app_zq_ack} = 3'b000;
    assign #3.3 ui_clk = sys_clk_i;

    // ---- For the benches to set -----------------------------------------------------------------------------
    int start_clocks = 300;                             // from the end of the reset to init_calib_complete
    int busy         = 20;                              // how often it isn't ready, in percent
    int latency      = 20;                              // clocks for a read, at least; up to 8 more come at random
    int stall        = 0;                               // clocks to take no command and answer none. It counts down.
    int most         = 60;                              // how many reads it takes before it has answered the first
    int fault        = 0;                               // a fault in the memory. 1: it writes the bytes it shouldn't.
                                                        // 2: address bit 16 is always 0. 3: data bit 77 is always 1.
                                                        // 4: it never writes byte 9. 5: every 50th write is lost.

    // ---- For them to look at --------------------------------------------------------------------------------------
    int errors = 0, writes = 0, reads = 0;
    logic [127:0] mem [0:1048575];                      // 16 MB, by place()
    function automatic logic [19:0] place(input logic [27:0] a);
        return {a[19:10], a[26:24], a[9:3]};            // row, bank, column
    endfunction

    function automatic void fail(input string what);
        errors++;
        if (errors <= 20) $display("FAIL at %0.3f us, at the controller's port: %s", $realtime / 1000.0, what);
    endfunction

    // ---- The start ----------------------------------------------------------------------------------------------------
    int since = 0;
    always @(posedge ui_clk) begin
        if (sys_rst !== 1'b0) since <= 0;
        else if (since < start_clocks + 20) since <= since + 1;
        ui_clk_sync_rst     <= since < 20;
        init_calib_complete <= since >= start_clocks + 20;
    end

    // ---- The port -------------------------------------------------------------------------------------------------------
    typedef struct packed { logic write; logic [19:0] at; } cmd_t;
    typedef struct packed { logic [127:0] data; logic [15:0] mask; } data_t;
    cmd_t   cmds [$];
    int     cmd_clock [$];                              // when each write's command came
    data_t  datas [$];
    logic [127:0] answers [$];
    int     due [$];
    int     now = 0, last_due = 0, refresh = 0, early = 0, in_reset = 0;

    logic [30:0]  held_cmd;                             // what has to stay
    logic [143:0] held_data;
    bit           hold_cmd = 0, hold_data = 0;
    cmd_t  c;
    data_t d;
    always @(posedge ui_clk) begin
        now++;
        if (ui_clk_sync_rst) begin
            in_reset++;
            if (in_reset > 3 && (app_en !== 1'b0 || app_wdf_wren !== 1'b0)) fail("something comes during the reset");
            app_rdy <= 1'b0;
            app_wdf_rdy <= 1'b0;
            app_rd_data_valid <= 1'b0;
            cmds.delete(); cmd_clock.delete(); datas.delete(); answers.delete(); due.delete();
            hold_cmd = 0; hold_data = 0;
            last_due = 0;
        end else begin
            in_reset = 0;
            if (^{app_en, app_wdf_wren} === 1'bx) fail("app_en or app_wdf_wren is unknown");
            if (!init_calib_complete && (app_en || app_wdf_wren)) begin
                early++;
                if (early == 1) fail("something comes before the start-up has finished");
            end
            if (hold_cmd && (!app_en || {app_cmd, app_addr} !== held_cmd)) fail("a command changed before it was taken");
            if (hold_data && (!app_wdf_wren || {app_wdf_data, app_wdf_mask} !== held_data)) fail("data changed before they were taken");
            hold_cmd  = app_en && !app_rdy;
            held_cmd  = {app_cmd, app_addr};
            hold_data = app_wdf_wren && !app_wdf_rdy;
            held_data = {app_wdf_data, app_wdf_mask};
            if (app_wdf_wren !== app_wdf_end) fail("app_wdf_end isn't app_wdf_wren, as it has to be at 4:1");

            // what it takes
            if (app_wdf_wren && app_wdf_rdy) begin
                d.data = app_wdf_data;
                d.mask = app_wdf_mask;
                if (^d.mask === 1'bx) fail("a write's mask is unknown");
                datas.push_back(d);
            end
            if (app_en && app_rdy) begin
                if (^{app_cmd, app_addr} === 1'bx) fail("a command or an address is unknown");
                if (app_cmd > 3'd1)                fail("a command that's neither a read nor a write");
                if (app_addr[2:0] !== 3'd0)        fail("an address that isn't a whole block");
                if (app_addr[27] !== 1'b0)         fail("an address in a rank that isn't there");
                if (app_addr[23:20] !== 4'd0)      fail("an address above the first 16 MB");
                c.write = app_cmd == 3'd0;
                c.at    = place((fault == 2) ? app_addr & ~28'h0010000 : app_addr);
                cmds.push_back(c);
                if (c.write) begin cmd_clock.push_back(now); writes++; end
                else         reads++;
            end
            if (cmd_clock.size() > datas.size() && now - cmd_clock[datas.size()] >= 2) begin
                fail("a write's data come too late");
                cmd_clock.delete(); datas.delete(); cmds.delete();
            end

            // what it does: all in one order
            if (stall > 0) stall--;
            refresh = (refresh == 779) ? 0 : refresh + 1;
            if (stall == 0 && refresh >= 30) while (cmds.size() != 0) begin
                c = cmds[0];
                if (c.write) begin
                    if (datas.size() == 0) break;
                    d = datas.pop_front();
                    void'(cmd_clock.pop_front());
                    if (fault == 1) d.mask = '0;
                    if (fault == 3) d.data[77] = 1'b1;
                    if (fault == 4) d.mask[9] = 1'b1;
                    if (fault == 5 && writes % 50 == 0) d.mask = '1;
                    for (int i = 0; i < 16; i++) if (!d.mask[i]) mem[c.at][8*i +: 8] = d.data[8*i +: 8];
                end else begin
                    answers.push_back(mem[c.at]);
                    last_due = (now + latency > last_due + 1) ? now + latency : last_due + 1;
                    if ($urandom_range(15) == 0) last_due += $urandom_range(8);
                    due.push_back(last_due);
                end
                void'(cmds.pop_front());
            end

            // what it answers
            if (stall == 0 && due.size() != 0 && now >= due[0]) begin
                app_rd_data       <= answers.pop_front();
                app_rd_data_valid <= 1'b1;
                app_rd_data_end   <= 1'b1;
                void'(due.pop_front());
            end else begin
                app_rd_data       <= 'x;
                app_rd_data_valid <= 1'b0;
                app_rd_data_end   <= 1'b0;
            end
            app_rdy     <= init_calib_complete && stall == 0 && cmds.size() < 8 && due.size() < most && $urandom_range(99) >= busy;
            app_wdf_rdy <= init_calib_complete && stall == 0 && datas.size() < 8 && $urandom_range(99) >= busy;
        end
    end

endmodule

// ---- The PLL beside the controller, which only makes the 200 MHz that the real one's input delays need. Vivado's model
// of it takes much of the computer's time. ----
module PLLE2_BASE #(
    parameter real CLKIN1_PERIOD = 0.0, parameter integer DIVCLK_DIVIDE = 1, CLKFBOUT_MULT = 5, CLKOUT0_DIVIDE = 1
) (
    input  wire CLKIN1, CLKFBIN, PWRDWN, RST,
    output wire CLKFBOUT, CLKOUT0, CLKOUT1, CLKOUT2, CLKOUT3, CLKOUT4, CLKOUT5,
    output reg  LOCKED = 1'b0
);
    assign {CLKFBOUT, CLKOUT0, CLKOUT1, CLKOUT2, CLKOUT3, CLKOUT4, CLKOUT5} = 7'd0;     // nothing here needs them
    initial begin
        #2000 LOCKED = 1'b1;
        if (CLKIN1_PERIOD != 10.0 || DIVCLK_DIVIDE != 1 || CLKFBOUT_MULT != 10 || CLKOUT0_DIVIDE != 5)
            $display("FAIL: the PLL doesn't make 200 MHz from 100 MHz");
    end
endmodule
