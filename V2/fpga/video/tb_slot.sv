// tb_slot.sv - phase 4: the video card in a V4 slot, against V4's own HDL
//
// Revision 2, 18 Dec 2026. check-video.ps1 runs it (phase 4). docs/VideoCard.md 2.3 and 2.4 have the slot's rules.
//   Revision 2: for card_top.v's revision 2. VERSION is 2, the random accesses keep out of the blitter's and the
//   pointer's places, and section 10 tries those through the slot: registers, a FILL with its interrupt, GO written
//   by a word and by bytes, a blit that's refused, the pointer's registers and picture, and V4's reset.
//   Revision 1, 17 Dec 2026.
//
// The mainboard is fpga/hdl as it stands: roscoe_top.v and the three blocks under it, unchanged. The card is card_top.v,
// with the stand-ins for AMD's DDR3 controller (ddr3_standin.sv) and for the pixel clock and Project F's library
// (hdmi_standins.sv). Between them the bench puts the 68030 and every chip a signal passes through, each with the delays
// its data sheet gives:
//   the 68030     MC68030, the 20 MHz column of the 1991 data sheet, as fpga/roscoe_timing.xdc has it (#6, #8, #9, #12,
//                 #23, #27, #47A, #53); it splits operands as the MC68030 user's manual's data bus multiplexer says
//   V4            its FPGA's clock 1-4 ns after the 68030's (U_CLK), 74LVC541As into the FPGA, U_CPU (74LVC244A) for
//                 DSACK and BERR, U_DATA (74LVC245A), U_MEM2 (74AHCT541) for the card selects, the buffers that take the
//                 68030's address and control to the slots (27 ns before R1 at worst), U54-U57 (74AHCT245) for the data,
//                 the 1K pull-ups on nEXP_ACK and nEXP_DATA_EN, and the 10K on the interrupt line, which rises slowly
//   the card      U_IN1 and U_IN2 (SN74LVTH162244), U_DAT1 and U_DAT2 (SN74LVTH162245), U_OUT ('125), the 10K pull-ups
//                 on every enable and on the data chips' direction, and the Pt's FPGA: 3-9 ns from its clock to a pin,
//                 0.5-3 ns from a pin in, and nothing driven at all until it has loaded. For the LVTH parts the bench's
//                 ranges cover TI's data sheets at 3.3 V +- 0.3 V and 50 pF; VideoCard.md 4 has both, and a run with
//                 TI's own figures. In ns, through and to turn on or off:
//                   '162244   1-5 and 1-6       TI 1.2-4.0 and 1.2-5.1
//                   '162245   1-5 and 1-6       TI 1.0-4.0 and 1.0-5.6 (1.0-3.3 from the slot to the FPGA)
//                   '125      1-4.8 and 1-5.6   TI 1.0-3.9 and 1.0-4.5
// Each delay is drawn at random between its limits, for each cycle or for each signal. Then the same accesses run again
// with every delay at its longest, at its shortest, and with the card slow and the mainboard fast, and the other way.
//
// A frame lasts 16.7 ms, so where a test needs the end of a frame or a given line, the bench moves both of the card's
// video_timing.v counters on to a few lines before it, at the same pixel clock edge.
//
// It checks, as it goes:
//   * every read: the bytes against card_model.sv (or V4's own registers), and set up and held as the 68030 needs;
//   * every write: the card takes the bytes the 68030 drives, at T4;
//   * the slot's rules: nEXP_ACK only in a cycle for the card, held until AS, and high again before the next AS;
//     nEXP_DATA_EN only in a read of the card; U_OUT never lets go of a line it's driving low; the card drives EXP_D
//     only in a read of the card, and never with different data from V4's buffers; U_DAT1 and U_DAT2 don't turn round
//     while on; the 68030's data bus has one driver at a time, and V4's buffers let go of it within 50 ns of AS (#29A);
//   * the card's two video_timing.v counters stay in step; no interrupt that isn't expected; nothing unknown on the
//     card's pins once it has loaded.
// It reports how many clocks each kind of cycle took, at each corner, and the margins it saw ("RESULT" lines).

`timescale 1ns / 1ps

// A signal, bit by bit, after a delay the bench sets in d (transport: every edge comes out, in order)
module tb_delay #(parameter int W = 1) (input wire [W-1:0] i, output logic [W-1:0] o);
    real d [W];
    for (genvar g = 0; g < W; g++) begin : b
        always begin
            o[g] <= #(d[g]) i[g];
            @(i[g]);
        end
    end
endmodule

module tb_slot;

    // ---- Clocks -----------------------------------------------------------------------------------------------------------
    localparam real HALF = 31.269;                      // 15.99 MHz, so the 68030's clock drifts past the card's 100 MHz
    reg clk = 1'b0;
    initial begin #3.3; forever #(HALF) clk = ~clk; end
    reg clk100 = 1'b0;
    bit clk100_on = 1'b0;                               // the Pt's oscillator, as the FPGA sees it once it has loaded
    always begin #5; if (clk100_on) clk100 = ~clk100; end

    // ---- Delays ---------------------------------------------------------------------------------------------------------
    int    corner = 0;                                  // 0 at random, 1 all slow, 2 all fast, 3 card slow and mainboard fast, 4 the other way
    string corner_name = "at random";
    function automatic real dly(input real lo, input real hi, input bit card);
        case (corner)
            1: return hi;
            2: return lo;
            3: return card ? hi : lo;
            4: return card ? lo : hi;
            default: return lo + (hi - lo) * $urandom_range(1000) / 1000.0;
        endcase
    endfunction

    int errors = 0, checks = 0;
    function automatic void fail(input string s);
        errors++;
        if (errors <= 40) $display("FAIL at %0.3f us: %s", $realtime / 1000.0, s);
    endfunction

    // ---- The 68030's pins, V4's FPGA's copies of them (through U_IN1-5), and the slot's (through V4's buffers) ------------
    logic [31:0] cA  = 32'hFFFF_FFFF;   logic [1:0] cSIZ = 2'b00;   logic [2:0] cFC = 3'b101;   logic cRW = 1'b1, cAS_n = 1'b1;
    logic [31:0] fA  = 32'hFFFF_FFFF;   logic [1:0] fSIZ = 2'b00;   logic [2:0] fFC = 3'b101;   logic fRW = 1'b1, fAS_n = 1'b1;
    logic [31:0] sA  = 32'hFFFF_FFFF;   logic [1:0] sSIZ = 2'b00;                               logic sRW = 1'b1, sAS_n = 1'b1;
    logic [31:0] cpu_wd = 'x;
    bit          cpu_drv = 1'b0;
    wire  [31:0] cpuD;                                  // the 68030's data bus
    wire  [31:0] sD;                                    // EXP_D0-EXP_D31
    wire  [31:24] fpgaD;                                // V4's FPGA's D31-D24, the other side of U_DATA
    wire  [31:0] pD;                                    // the card's FPGA's pins for EXP_D, the other side of U_DAT1/2
    assign cpuD = cpu_drv ? cpu_wd : 32'bz;
    // the lines hold their last level while nothing drives them (the LVTH parts have bus hold; elsewhere it's capacitance)
    logic [31:0] cpuD_k = 32'd0, sD_k = 32'd0, pD_k = 32'd0;
    logic [7:0]  fpgaD_k = 8'd0;
    assign (weak0, weak1) cpuD = cpuD_k;     always @(cpuD)  cpuD_k  = cpuD;
    assign (weak0, weak1) sD = sD_k;         always @(sD)    sD_k    = sD;
    assign (weak0, weak1) pD = pD_k;         always @(pD)    pD_k    = pD;
    assign (weak0, weak1) fpgaD = fpgaD_k;   always @(fpgaD) fpgaD_k = fpgaD;

    // ---- V4: its FPGA, as fpga/hdl has it ----------------------------------------------------------------------------------
    real d_uclk, d_ds, d_berr, d_ud_on, d_ud_off, d_ack_in, d_irq_rise, d_irq_fall, d_sclk;
    real d_sel_on [2], d_sel_off [2];
    reg  clk_v4 = 1'b0;
    always @(clk) clk_v4 <= #(d_uclk) clk;
    reg  sys_reset_n = 1'b0;                            // nSYS_RESET, from IOCTRL
    reg  ack_v4_n = 1'b1, irq3_v4_n = 1'b1;             // nEXP_ACK and nEXP_INT2A at V4's FPGA
    wire [1:0] dsack_d_v4;
    wire [2:0] ipl_n;
    wire dsack_oe_n_v4, berr_n_v4, data_oe_n_v4, vmem_n_v4, vio_n_v4;
    roscoe_top mb (
        .cpu_clk(clk_v4), .cpu_a_lo(fA[3:0]), .cpu_a_hi(fA[31:8]), .cpu_siz(fSIZ), .cpu_fc(fFC), .cpu_rw(fRW), .cpu_as_n(fAS_n),
        .sys_reset_n(sys_reset_n), .exp_ack_n(ack_v4_n), .ide_iordy(1'b1), .pwr_req(1'b0), .cbreq_n(1'b1),
        .irq_ide(2'b00), .irq_uart(2'b00), .irq_rtc_n(1'b1), .irq_exp_n({irq3_v4_n, 2'b11}),
        .cpu_d(fpgaD), .data_oe_n(data_oe_n_v4), .ipl_n(ipl_n), .dsack_d(dsack_d_v4), .dsack_oe_n(dsack_oe_n_v4),
        .sterm_n(), .ciin_n(), .cback_n(), .berr_n(berr_n_v4), .ras_n(), .cas_n(), .dram_we_n(), .dram_mux(), .dram_buf_oe_n(),
        .dev_code(), .dev_en_n(), .sram_ce_n(), .be_n(), .flash_ce_n(), .sram_ba(),
        .exp_vmem_cs_n(vmem_n_v4), .exp_vio_cs_n(vio_n_v4));

    // DSACK and BERR, through U_CPU to the 68030 (the 1K pull-ups hold DSACK high while U_CPU is off)
    logic [1:0] ds_c = 2'b11;
    logic       berr_c = 1'b1;
    always @(dsack_d_v4 or dsack_oe_n_v4) ds_c <= #(d_ds) (dsack_oe_n_v4 ? 2'b11 : dsack_d_v4);
    always @(berr_n_v4) berr_c <= #(d_berr) berr_n_v4;

    // the card selects, through U_MEM2 to the slot. They go low at R1, and AS at V4's pin ends them.
    logic sVMEM_n = 1'b1, sVIO_n = 1'b1;
    always @(vmem_n_v4) sVMEM_n <= #(vmem_n_v4 ? d_sel_off[0] : d_sel_on[0]) vmem_n_v4;
    always @(vio_n_v4)  sVIO_n  <= #(vio_n_v4  ? d_sel_off[1] : d_sel_on[1]) vio_n_v4;
    wire slot_sel = (sVMEM_n === 1'b0) || (sVIO_n === 1'b0);

    // U_DATA (74LVC245A) between the 68030's D31-D24 and V4's FPGA. DIR is R/W: a read goes to the 68030.
    logic ud_to_cpu = 1'b0, ud_to_fpga = 1'b0;
    always @(data_oe_n_v4 or cRW) begin
        ud_to_cpu  <= #((!data_oe_n_v4 && cRW === 1'b1) ? d_ud_on : d_ud_off) (!data_oe_n_v4 && cRW === 1'b1);
        ud_to_fpga <= #((!data_oe_n_v4 && cRW === 1'b0) ? d_ud_on : d_ud_off) (!data_oe_n_v4 && cRW === 1'b0);
    end
    wire [31:24] fpgaD_x, cpuD_x8;
    tb_delay #(8) u_ud_up (.i(fpgaD), .o(fpgaD_x));
    tb_delay #(8) u_ud_dn (.i(cpuD[31:24]), .o(cpuD_x8));
    assign cpuD[31:24] = ud_to_cpu  ? fpgaD_x : 8'bz;
    assign fpgaD       = ud_to_fpga ? cpuD_x8 : 8'bz;

    // ---- The slot ----------------------------------------------------------------------------------------------------------
    wire sACK_n, sDEN_n, sIRQ_n;                        // nEXP_ACK (R10), nEXP_DATA_EN (R48), nEXP_INT2A (R19)
    pullup (sACK_n);
    pullup (sDEN_n);
    pullup (sIRQ_n);
    logic sRST_n = 1'b0, sCLK = 1'b0;                   // nEXP_SYS_RESET, EBUS_CPU_CLK
    always @(sys_reset_n) sRST_n <= #10 sys_reset_n;
    always @(clk) sCLK <= #(d_sclk) clk;
    always @(sACK_n) ack_v4_n <= #(d_ack_in) (sACK_n === 1'b0 ? 1'b0 : 1'b1);
    // nEXP_INT2A rises slowly, on its 10K pull-up: only the last change counts
    int irq_seq = 0;
    task automatic irq_later(input int s, input logic v);
        #(v ? d_irq_rise : d_irq_fall);
        if (s == irq_seq) irq3_v4_n = v;
    endtask
    always @(sIRQ_n) begin
        irq_seq++;
        fork irq_later(irq_seq, (sIRQ_n === 1'b0) ? 1'b0 : 1'b1); join_none
    end

    // U54-U57 (74AHCT245): always on; DIR is nEXP_DATA_EN, high from the 68030 to the slot. One side lets go before the
    // other comes on.
    logic u_to_slot = 1'b1, u_to_cpu = 1'b0;
    always @(sDEN_n) begin : u54
        real t_off, t_on;
        t_off = dly(1.0, 16.5, 0);
        t_on  = dly(1.0, 16.0, 0);
        if (t_on < t_off) t_on = t_off;
        if (sDEN_n === 1'b0) begin u_to_slot <= #(t_off) 1'b0;  u_to_cpu  <= #(t_on) 1'b1; end
        else                 begin u_to_cpu  <= #(t_off) 1'b0;  u_to_slot <= #(t_on) 1'b1; end
    end
    wire [31:0] cpuD_x, sD_x;
    tb_delay #(32) u_x_up (.i(cpuD), .o(cpuD_x));
    tb_delay #(32) u_x_dn (.i(sD), .o(sD_x));
    assign sD   = u_to_slot ? cpuD_x : 32'bz;
    assign cpuD = u_to_cpu  ? sD_x   : 32'bz;

    // ---- The card ----------------------------------------------------------------------------------------------------------
    bit configured = 1'b0;                              // the Pt's FPGA has loaded
    wire       c_buf_en_n, c_d_dir, c_ack_o, c_ack_oe_n, c_den_o, c_den_oe_n, c_irq_oe_n, led_d2;
    wire [3:0] c_d_oe_n;
    wire [7:0] led;
    wire [15:0] dbg;
    // its pins: nothing at all until it has loaded; then the 10K pull-ups only matter while it lets them float
    wire       f_buf_en_n, f_d_dir, f_ack_o, f_ack_oe_n, f_den_o, f_den_oe_n, f_irq_oe_n;
    wire [3:0] f_d_oe_n;
    assign f_buf_en_n = configured ? c_buf_en_n : 1'bz;
    assign f_d_dir    = configured ? c_d_dir    : 1'bz;
    assign f_d_oe_n   = configured ? c_d_oe_n   : 4'bz;
    assign f_ack_o    = configured ? c_ack_o    : 1'bz;
    assign f_ack_oe_n = configured ? c_ack_oe_n : 1'bz;
    assign f_den_o    = configured ? c_den_o    : 1'bz;
    assign f_den_oe_n = configured ? c_den_oe_n : 1'bz;
    assign f_irq_oe_n = configured ? c_irq_oe_n : 1'bz;
    pullup (f_buf_en_n);  pullup (f_d_dir);  pullup (f_ack_oe_n);  pullup (f_den_oe_n);  pullup (f_irq_oe_n);
    pullup (f_d_oe_n[0]); pullup (f_d_oe_n[1]); pullup (f_d_oe_n[2]); pullup (f_d_oe_n[3]);

    // U_IN1 and U_IN2: the slot to the FPGA, on while BUF_EN* is low. The FPGA pulls AS, the selects and reset up.
    real d_bufen;
    logic in_on = 1'b0;
    always @(f_buf_en_n) in_on <= #(d_bufen) (f_buf_en_n === 1'b0);
    wire [31:0] in_x;
    tb_delay #(32) u_in (.i({sRST_n, sCLK, sVIO_n, sVMEM_n, sSIZ, sRW, sAS_n, sA[23:0]}), .o(in_x));
    wire [23:0] p_a;
    wire [1:0]  p_siz;
    wire        p_as_n, p_rw, p_vmem_n, p_vio_n, p_clk, p_rst_n;
    assign {p_rst_n, p_clk, p_vio_n, p_vmem_n, p_siz, p_rw, p_as_n, p_a} = in_on ? in_x : 32'bz;
    pullup (p_as_n);  pullup (p_vmem_n);  pullup (p_vio_n);  pullup (p_rst_n);

    // U_DAT1 and U_DAT2: EXP_D and the FPGA, a byte per enable; DIR high is from the slot to the FPGA
    real d_ddir, d_doe [4], d_den [4];
    logic       dir_c = 1'b1;
    logic [3:0] oe_c = 4'hF, a2b_on = 4'h0, b2a_on = 4'h0;
    always @(f_d_dir) dir_c <= #(d_ddir) f_d_dir;
    wire [31:0] sD_p, pD_s;
    tb_delay #(32) u_a2b (.i(sD), .o(sD_p));            // the '162245 and the FPGA's input
    tb_delay #(32) u_b2a (.i(pD), .o(pD_s));            // the FPGA's output and the '162245
    for (genvar k = 0; k < 4; k++) begin : dat
        always @(f_d_oe_n[k]) oe_c[k] <= #(d_doe[k]) f_d_oe_n[k];
        always @(dir_c or oe_c[k]) begin
            a2b_on[k] <= #(d_den[k]) (dir_c === 1'b1 && oe_c[k] === 1'b0);
            b2a_on[k] <= #(d_den[k]) (dir_c === 1'b0 && oe_c[k] === 1'b0);
        end
        assign sD[8*k +: 8] = b2a_on[k] ? pD_s[8*k +: 8] : 8'bz;
        assign pD[8*k +: 8] = a2b_on[k] ? sD_p[8*k +: 8] : 8'bz;
    end

    // U_OUT: nEXP_ACK, nEXP_DATA_EN, and the interrupt line (its input on GND)
    real d_ack_a, d_ack_oe, d_den_a, d_den_oe, d_irq_oe;
    logic ack_a_c = 1'b1, ack_oe_c = 1'b1, den_a_c = 1'b1, den_oe_c = 1'b1, irq_oe_c = 1'b1;
    always @(f_ack_o)    ack_a_c  <= #(d_ack_a)  f_ack_o;
    always @(f_ack_oe_n) ack_oe_c <= #(d_ack_oe) f_ack_oe_n;
    always @(f_den_o)    den_a_c  <= #(d_den_a)  f_den_o;
    always @(f_den_oe_n) den_oe_c <= #(d_den_oe) f_den_oe_n;
    always @(f_irq_oe_n) irq_oe_c <= #(d_irq_oe) f_irq_oe_n;
    assign sACK_n = (ack_oe_c === 1'b0) ? ack_a_c : 1'bz;
    assign sDEN_n = (den_oe_c === 1'b0) ? den_a_c : 1'bz;
    assign sIRQ_n = (irq_oe_c === 1'b0) ? 1'b0    : 1'bz;

    // the Hd: hot plug, and DDC with its pull-ups. The bench can be a display that pulls SDA low.
    wire hdmi1_sda, hdmi1_scl;
    pullup (hdmi1_sda);
    pullup (hdmi1_scl);
    bit disp_sda_low = 1'b0;
    assign hdmi1_sda = disp_sda_low ? 1'b0 : 1'bz;
    wire [15:0] ddr3_dq;
    wire [1:0]  ddr3_dqs_p, ddr3_dqs_n;

    card_top dut (
        .clk100(clk100), .led(led), .led_d2(led_d2),
        .hdmi1_hpd(1'b1), .hdmi1_sda(hdmi1_sda), .hdmi1_scl(hdmi1_scl),
        .hdmi1_clk_p(), .hdmi1_clk_n(), .hdmi1_d_p(), .hdmi1_d_n(),
        .ddr3_dq(ddr3_dq), .ddr3_dqs_p(ddr3_dqs_p), .ddr3_dqs_n(ddr3_dqs_n), .ddr3_addr(), .ddr3_ba(), .ddr3_ras_n(),
        .ddr3_cas_n(), .ddr3_we_n(), .ddr3_reset_n(), .ddr3_ck_p(), .ddr3_ck_n(), .ddr3_cke(), .ddr3_cs_n(), .ddr3_dm(),
        .ddr3_odt(),
        .s_clk(p_clk), .s_a(p_a), .s_as_n(p_as_n), .s_rw(p_rw), .s_siz(p_siz), .s_vmem_n(p_vmem_n), .s_vio_n(p_vio_n),
        .s_rst_n(p_rst_n), .s_d(pD), .d_dir(c_d_dir), .d_oe_n(c_d_oe_n), .ack_o(c_ack_o), .ack_oe_n(c_ack_oe_n),
        .den_o(c_den_o), .den_oe_n(c_den_oe_n), .irq_oe_n(c_irq_oe_n), .buf_en_n(c_buf_en_n), .dbg(dbg)
    );

    card_model m ();                                    // what the card's memory should hold

    // ---- The chips' own delays: drawn again for each corner, between cycles --------------------------------------------
    task automatic draw_delays();
        d_uclk = dly(1.0, 4.0, 0);                                                      // U_CLK and its 33R
        d_ds   = d_uclk + dly(3.5, 8.2, 0) + dly(1.0, 5.9, 0) + dly(0.2, 1.0, 0);      // V4's FPGA, U_CPU, wiring
        d_berr = d_uclk + dly(3.5, 8.2, 0) + dly(1.0, 5.9, 0) + dly(0.2, 1.0, 0);
        for (int i = 0; i < 2; i++) begin
            d_sel_on[i]  = d_uclk + dly(3.5, 8.2, 0) + dly(1.0, 10.1, 0) + dly(0.2, 1.0, 0);   // from R1, through U_MEM2
            d_sel_off[i] = dly(3.0, 12.0, 0) + dly(1.0, 10.1, 0) + dly(0.2, 1.0, 0);         // from AS at V4's pin
        end
        d_ud_on  = dly(3.5, 12.0, 0) + dly(1.0, 8.5, 0);                                // U_DATA on and off
        d_ud_off = dly(3.0, 12.0, 0) + dly(1.0, 7.5, 0);
        for (int i = 0; i < 8; i++) begin u_ud_up.d[i] = dly(1.0, 6.3, 0); u_ud_dn.d[i] = dly(1.0, 6.3, 0); end
        for (int i = 0; i < 32; i++) begin u_x_up.d[i] = dly(1.0, 11.0, 0); u_x_dn.d[i] = dly(1.0, 11.0, 0); end
        d_ack_in   = dly(1.2, 6.1, 0);                                                  // nEXP_ACK into V4's FPGA
        d_irq_rise = dly(150.0, 600.0, 0);                                              // 10K and the slots' capacitance
        d_irq_fall = dly(1.2, 6.1, 0);
        d_sclk     = dly(2.0, 10.0, 0);
        // the card
        for (int i = 0; i < 32; i++) begin
            u_in.d[i]  = dly(1.0, 5.0, 1) + dly(0.5, 3.0, 1);                           // '162244, the FPGA's input
            u_a2b.d[i] = dly(1.0, 5.0, 1) + dly(0.5, 3.0, 1);                           // '162245, the FPGA's input
            u_b2a.d[i] = dly(3.0, 9.0, 1) + dly(1.0, 5.0, 1);                           // the FPGA's output, '162245
        end
        d_bufen = dly(3.0, 9.0, 1) + dly(1.0, 6.0, 1);
        d_ddir  = dly(3.0, 9.0, 1);
        for (int k = 0; k < 4; k++) begin d_doe[k] = dly(3.0, 9.0, 1); d_den[k] = dly(1.0, 6.0, 1); end
        d_ack_a  = dly(3.0, 9.0, 1) + dly(1.0, 4.8, 1);                                 // the FPGA, then U_OUT
        d_ack_oe = dly(3.0, 9.0, 1) + dly(1.0, 5.6, 1);
        d_den_a  = dly(3.0, 9.0, 1) + dly(1.0, 4.8, 1);
        d_den_oe = dly(3.0, 9.0, 1) + dly(1.0, 5.6, 1);
        d_irq_oe = dly(3.0, 9.0, 1) + dly(1.0, 5.6, 1);
    endtask

    // ---- One 68030 bus cycle -------------------------------------------------------------------------------------------------
    int          c_k;                                   // the falling edge that saw DSACK or BERR, from F1
    bit          c_berr;
    logic [1:0]  c_ds;
    logic [31:0] c_rd;
    string       tag = "";                              // what's going on, for the cycle counts
    bit          berr_ok = 1'b0;                        // a bus error is what the test expects

    int st_n [string], st_lo [string], st_hi [string], st_sum [string], st_c [string];
    function automatic void note(input string key, input int clocks);
        string kc;
        if (!st_n.exists(key)) begin st_n[key] = 0; st_lo[key] = 1000; st_hi[key] = 0; st_sum[key] = 0; end
        st_n[key]++;  st_sum[key] += clocks;
        if (clocks < st_lo[key]) st_lo[key] = clocks;
        if (clocks > st_hi[key]) st_hi[key] = clocks;
        kc = $sformatf("%s|%0d", key, clocks);
        if (!st_c.exists(kc)) st_c[kc] = 0;
        st_c[kc]++;
    endfunction
    function automatic string kind(input logic [31:0] a, input bit rw, input logic [2:0] fc);
        string what;
        if (fc == 3'b111)                 what = "interrupt acknowledge";
        else if (a[31:8] == 24'h300005)   what = rw ? "register read" : "register write";
        else if (a[31:24] != 8'h50)       what = rw ? "read of V4's own register" : "write of V4's own register";
        else if (a[23:0] < 24'hE00000)    what = rw ? "graphics read" : "graphics write";
        else                              what = rw ? "read of text, a font, the palette or the status line" : "write of text, a font, the palette or the status line";
        return {corner_name, tag, ": ", what};
    endfunction

    // the byte lanes a cycle moves on a 32-bit port: [3] is D31-D24
    function automatic logic [3:0] lanes32(input logic [1:0] siz, input logic [1:0] a);
        int n;
        n = (siz == 2'b00) ? 4 : siz;
        if (n > 4 - a) n = 4 - a;
        return (4'b1111 << (4 - n)) >> a;
    endfunction

    task automatic cycle(input logic [31:0] addr, input logic [1:0] siz, input bit rw, input logic [31:0] d, input logic [2:0] fc);
        real tx, tv, tf, ts, tsas, t9, t12, tw, trel;
        logic [31:0] early, mid, mask;
        logic [1:0]  ds_early;
        logic        berr_early;
        logic [3:0]  ln;
        bit          rw_moves;
        int          k;
        tx   = dly(0.0, 2.0, 0);                        // #8: the old address starts to go
        tv   = dly(2.0, 25.0, 0);                       // #6, #18: the new one, SIZ, FC and R/W valid
        if (tv <= tx) tv = tx + 0.1;
        tf   = dly(1.2, 6.1, 0);                        // U_IN1-5 and wiring, to V4's FPGA
        ts   = dly(1.2, 10.5, 0);                       // V4's buffers to the slots: 27 ns before R1 at worst
        tsas = dly(1.2, 10.25, 0);                      // the same for AS: 1 ns before R1 at worst
        t9   = dly(3.0, 20.0, 0);                       // #9: AS asserted after the falling edge
        t12  = dly(0.0, 20.0, 0);                       // #12: AS negated after the falling edge
        tw   = dly(3.0, 25.0, 0);                       // #53, #23: write data valid after R1
        trel = dly(3.0, 10.0, 0);                       // #53: write data held after the next cycle's rising edge
        rw_moves = (cRW !== rw);

        @(posedge clk);                                 // R0: S0
        fork
            begin
                #(tx);      cA = 'x;   cSIZ = 'x;  cFC = 'x;  if (rw_moves) cRW = 1'bx;
                #(tv - tx); cA = addr; cSIZ = siz; cFC = fc;  cRW = rw;
            end
            begin
                #(tx + tf); fA = 'x;   fSIZ = 'x;  fFC = 'x;  if (rw_moves) fRW = 1'bx;
                #(tv - tx); fA = addr; fSIZ = siz; fFC = fc;  fRW = rw;
            end
            begin
                #(tx + ts); sA = 'x;   sSIZ = 'x;  if (rw_moves) sRW = 1'bx;
                #(tv - tx); sA = addr; sSIZ = siz; sRW = rw;
            end
        join_none
        @(negedge clk);                                 // F0: S1
        fork
            begin #(t9);        cAS_n = 1'b0; end
            begin #(t9 + tf);   fAS_n = 1'b0; end
            begin #(t9 + tsas); sAS_n = 1'b0; end
        join_none
        @(posedge clk);                                 // R1: S2
        if (!rw) fork begin cpu_drv = 1'b1; cpu_wd = 'x; #(tw); cpu_wd = d; end join_none

        // DSACK or BERR, set up 4 ns before a falling edge (#47A)
        k = 0;  c_berr = 1'b0;  c_ds = 2'b11;
        forever begin
            #(HALF - 4.0);
            ds_early = ds_c;  berr_early = berr_c;
            @(negedge clk);
            k++;
            if (ds_c !== ds_early || berr_c !== berr_early) fail("DSACK or BERR changed within the 68030's setup time");
            if (berr_early === 1'b0)   begin c_berr = 1'b1;     break; end
            if (ds_early !== 2'b11)    begin c_ds = ds_early;  break; end
            if (k > 300) begin fail($sformatf("a cycle at %h never ended", addr)); break; end
            @(posedge clk);
        end
        // the data, taken at the next falling edge: set up 4 ns before it (#27), held until AS negates (#29)
        @(posedge clk);
        #(HALF - 4.0) early = cpuD;
        @(negedge clk);
        c_rd = cpuD;
        fork
            begin #(t12);        cAS_n = 1'b1; end
            begin #(t12 + tf);   fAS_n = 1'b1; end
            begin #(t12 + tsas); sAS_n = 1'b1; end
        join_none
        if (!rw) fork begin @(posedge clk); #(trel); cpu_drv = 1'b0; cpu_wd = 'x; end join_none
        #(t12) mid = cpuD;
        c_k = k;
        if (rw && !c_berr) begin
            ln   = (c_ds == 2'b00) ? lanes32(siz, addr[1:0]) : 4'b1000;        // a 32-bit port, or an 8-bit one
            mask = {{8{ln[3]}}, {8{ln[2]}}, {8{ln[1]}}, {8{ln[0]}}};
            if ($isunknown(c_rd & mask))                  fail($sformatf("read at %h: the data is unknown when the 68030 takes it (%h)", addr, c_rd));
            else if (((early ^ c_rd) & mask) !== 32'd0)    fail($sformatf("read at %h: the data changed within its setup time", addr));
            else if (((mid ^ c_rd) & mask) !== 32'd0)      fail($sformatf("read at %h: the data went before AS negated", addr));
        end
        if (!c_berr) note(kind(addr, rw, fc), k + 2);
    endtask

    // ---- An operand of 1 to 4 bytes at any address, split as the 68030 splits it ---------------------------------------------
    function automatic logic [31:0] wmux(input logic [1:0] siz, input logic [1:0] a, input logic [31:0] x);
        logic [7:0] o0, o1, o2, o3;
        {o0, o1, o2, o3} = x;
        case (siz)
            2'b01:   return {o3, o3, o3, o3};
            2'b10:   return a[0] ? {o2, o2, o3, o2} : {o2, o3, o2, o3};
            2'b11:   case (a) 2'd0: return {o1, o2, o3, o0}; 2'd1: return {o1, o1, o2, o3}; 2'd2: return {o1, o2, o1, o2}; default: return {o1, o1, o2, o1}; endcase
            default: case (a) 2'd0: return {o0, o1, o2, o3}; 2'd1: return {o0, o0, o1, o2}; 2'd2: return {o0, o1, o0, o1}; default: return {o0, o0, o1, o0}; endcase
        endcase
    endfunction
    logic [31:0] q;
    bit          x_berr;
    task automatic xfer(input logic [31:0] addr, input int nb, input bit rw, input logic [31:0] d, input logic [2:0] fc = 3'b101);
        int          left, t, pw;
        logic [31:0] a, r2;
        left = nb;  a = addr;  q = 32'd0;  x_berr = 1'b0;
        while (left > 0) begin
            cycle(a, left[1:0], rw, wmux(left[1:0], a[1:0], d), fc);
            if (c_berr) begin
                x_berr = 1'b1;
                if (!berr_ok) fail($sformatf("bus error at %h", a));
                return;
            end
            pw = (c_ds == 2'b00) ? 4 : (c_ds == 2'b01) ? 2 : 1;
            t  = pw - int'(a % pw);
            if (t > left) t = left;
            if (rw) for (int j = 0; j < t; j++) begin
                r2 = c_rd << (8 * ((pw == 1) ? 0 : (pw == 2) ? (a[0] + j) : (a[1:0] + j)));
                q  = {q[23:0], r2[31:24]};
            end
            a = a + t;  left = left - t;
        end
    endtask

    // the card's memory, by its offset from 0x5000_0000, against the model
    task automatic mw(input logic [23:0] a, input int nb, input logic [31:0] d);
        logic [23:0] b;
        logic [7:0]  v;
        bit          ready;
        ready = dut.ddr_ready;
        xfer({8'h50, a}, nb, 1'b0, d);
        for (int j = 0; j < nb; j++) begin
            b = a + j;  v = d >> (8 * (nb - 1 - j));
            m.write(b[23:2], 4'b1000 >> b[1:0], {4{v}}, ready);
        end
    endtask
    task automatic mr(input logic [23:0] a, input int nb);
        logic [23:0] b;
        logic [31:0] w, l;
        bit          ready;
        ready = dut.ddr_ready;
        xfer({8'h50, a}, nb, 1'b1, 32'd0);
        w = 32'd0;
        for (int j = 0; j < nb; j++) begin
            b = a + j;  l = m.read(b[23:2], ready);
            w = {w[23:0], l[31 - 8 * b[1:0] -: 8]};
        end
        checks++;
        if (!x_berr && q !== w) fail($sformatf("read of %0d at 0x50%h: got %h, want %h", nb, a, q, w));
    endtask
    // the card's registers, and V4's own
    task automatic wb(input logic [7:0] r, input logic [7:0] v);  xfer({24'h300005, r}, 1, 1'b0, {24'd0, v});  endtask
    task automatic rb(input logic [7:0] r);                       xfer({24'h300005, r}, 1, 1'b1, 32'd0);       endtask
    task automatic rb_is(input logic [7:0] r, input logic [7:0] want, input string what);
        rb(r);  checks++;
        if (q[7:0] !== want) fail($sformatf("register %h (%s): %h, want %h", r, what, q[7:0], want));
    endtask
    task automatic v4w(input logic [7:0] r, input logic [7:0] v);  xfer({24'h300002, r}, 1, 1'b0, {24'd0, v});  endtask
    task automatic v4r_is(input logic [7:0] r, input logic [7:0] want);
        xfer({24'h300002, r}, 1, 1'b1, 32'd0);  checks++;
        if (q[7:0] !== want) fail($sformatf("V4's register 0x3000_02%h: %h, want %h", r, q[7:0], want));
    endtask

    // ---- The picture's line, and moving it on -------------------------------------------------------------------------------
    function automatic int total_lines(input int res);  return (res == 1) ? 628 : (res == 2) ? 806 : 525;  endfunction
    function automatic int line_of(input int y, input int res);  return (y >= 900) ? (y + total_lines(res)) % 1024 : y;  endfunction
    function automatic int v_of(input int line);  return (line >= 490) ? line - 490 : line + 35;  endfunction      // 640x480
    task automatic skip_to(input int line);             // both counters, at the same pixel clock edge
        @(negedge dut.clk_pix);
        dut.u_card.u_timing.v = 10'(v_of(line));
        dut.u_regs.u_timing.v = 10'(v_of(line));
    endtask

    // ---- What the registers hold after a reset (-1: it changes by itself) -----------------------------------------------------
    function automatic int after_reset(input int r);
        case (r)
            'h00: return 'h52;  'h01: return 'h56;  'h02: return 'h49;  'h03: return 'h44;  'h04: return 'h02;
            'h05, 'h07, 'h12, 'h13, 'h14, 'h15, 'h16, 'h17, 'h30, 'h31, 'h32, 'h33: return -1;
            'h10: return 'h08;  'h18: return 80;  'h19: return 25;  'h1B: return 20;  'h1D: return 'hCE;  'h20: return 16;
            'h24: return 'h03;
            default: return 0;
        endcase
    endfunction

    // ---- Watching -------------------------------------------------------------------------------------------------------------
    // frames since the slot's reset, and the line, as the card should count them
    int frames_n = 0, frames_at_14 = -1, line_at_12 = -1;
    always @(posedge dut.clk) begin
        if (dut.u_regs.re && dut.u_regs.addr == 8'h14) frames_at_14 = frames_n;
        if (dut.u_regs.re && dut.u_regs.addr == 8'h12) line_at_12 = line_of(dut.u_card.u_timing.y, dut.u_card.res);
    end
    always @(posedge dut.clk) if (dut.slot_rst) frames_n <= 0; else if (dut.vblank_start) frames_n <= frames_n + 1;

    // the two counters of the picture's lines stay in step
    always @(posedge dut.clk_pix)
        if (dut.u_regs.u_timing.y !== dut.u_card.u_timing.y || dut.u_regs.u_timing.de !== dut.u_card.u_timing.de)
            fail("slotregs.v's line counter isn't in step with videocard.v's");

    // interrupts only when a test asks for one
    bit irq_expected = 1'b0;
    always @(ipl_n) if (ipl_n !== 3'b111 && !irq_expected) fail($sformatf("IPL %b, with no interrupt expected", ipl_n));

    // nEXP_ACK: only in a cycle for the card, held until AS, high again before the next AS
    always @(negedge sACK_n) if (!(sAS_n === 1'b0 && slot_sel)) fail("nEXP_ACK low outside a cycle for the card");
    always @(posedge sACK_n) if (sAS_n === 1'b0 && slot_sel) fail("nEXP_ACK went high before AS");
    always @(negedge sAS_n)  if (sACK_n !== 1'b1) fail("nEXP_ACK still low as the next cycle starts");
    // nEXP_DATA_EN: only in a read of the card
    always @(negedge sDEN_n) if (!(sAS_n === 1'b0 && slot_sel && sRW === 1'b1)) fail("nEXP_DATA_EN low outside a read of the card");
    // U_OUT never lets go of a line it's driving low
    always @(posedge ack_oe_c) if (ack_a_c !== 1'b1) fail("U_OUT let go of nEXP_ACK while driving it low");
    always @(posedge den_oe_c) if (den_a_c !== 1'b1) fail("U_OUT let go of nEXP_DATA_EN while driving it low");
    // U_DAT1 and U_DAT2 don't turn round while on, and don't drive the FPGA's pins while the FPGA does
    always @(dir_c) if (oe_c !== 4'hF && configured) fail("U_DAT1/2's direction changed while one of them was on");
    always @(dut.d_oe or a2b_on) if (dut.d_oe && a2b_on !== 4'h0) fail("the FPGA and U_DAT1/2 both drive the FPGA's data pins");
    // the card drives EXP_D only in a read of the card
    realtime t_sas_up = 0.0;
    always @(posedge sAS_n) t_sas_up = $realtime;
    always @(b2a_on) if (b2a_on !== 4'h0 && !((sRW === 1'b1 && sAS_n === 1'b0 && slot_sel) || $realtime - t_sas_up < 40.0))
        fail("the card drives EXP_D outside a read of the card");
    // ... and while V4's buffers drive it too, only with the same data
    real ov_max = 0.0;
    realtime ov_t0 = 0.0;
    bit ov_on = 1'b0;
    always @(u_to_slot or b2a_on) begin
        if (u_to_slot && b2a_on !== 4'h0) begin if (!ov_on) begin ov_on = 1'b1; ov_t0 = $realtime; end end
        else if (ov_on) begin ov_on = 1'b0; if ($realtime - ov_t0 > ov_max) ov_max = $realtime - ov_t0; end
    end
    always @(sD) if (ov_on && $isunknown(sD)) begin
        #0.5;
        if (ov_on && $isunknown(sD)) fail("V4's buffers and the card drive EXP_D with different data");
    end
    // the 68030's data bus: one driver at a time, and V4's buffers off it within 50 ns of AS (#29A)
    always @(cpu_drv or u_to_cpu or ud_to_cpu)
        if (int'(cpu_drv) + int'(u_to_cpu) + int'(ud_to_cpu) > 1) fail("two drivers on the 68030's data bus");
    real r29_max = 0.0, ack_up_max = 0.0, den_up_max = 0.0, drv_off_max = 0.0;
    always @(posedge cAS_n) if (u_to_cpu) begin : r29
        realtime t0;
        t0 = $realtime;
        wait (!u_to_cpu);
        if ($realtime - t0 > r29_max) r29_max = $realtime - t0;
        if ($realtime - t0 > 50.0) fail($sformatf("U54-U57 held the 68030's data bus %0.1f ns after AS (#29A: 50)", $realtime - t0));
    end
    // how soon the card lets go once AS has gone, at the slot
    always @(posedge sAS_n) if (sACK_n === 1'b0) begin : ackup
        realtime t0;
        t0 = $realtime;  wait (sACK_n === 1'b1);
        if ($realtime - t0 > ack_up_max) ack_up_max = $realtime - t0;
    end
    always @(posedge sAS_n) if (sDEN_n === 1'b0) begin : denup
        realtime t0;
        t0 = $realtime;  wait (sDEN_n === 1'b1);
        if ($realtime - t0 > den_up_max) den_up_max = $realtime - t0;
    end
    always @(posedge sAS_n) if (b2a_on !== 4'h0) begin : drvoff
        realtime t0;
        t0 = $realtime;  wait (b2a_on === 4'h0);
        if ($realtime - t0 > drv_off_max) drv_off_max = $realtime - t0;
    end
    // the card takes, at T4, the bytes the 68030 drives
    always @(posedge dut.clk) if (dut.u_slot.state == 2'd1 && dut.u_slot.t == 4'd4) begin : t4
        logic [3:0]  ln;
        logic [31:0] mask;
        ln   = dut.u_slot.io_q ? 4'b1000 : dut.u_slot.mem_be;
        mask = {{8{ln[3]}}, {8{ln[2]}}, {8{ln[1]}}, {8{ln[0]}}};
        if (((pD ^ cpu_wd) & mask) !== 32'd0) fail($sformatf("at T4 the card's pins have %h, the 68030 drives %h (lanes %b)", pD, cpu_wd, ln));
    end
    // nothing unknown on the card's pins once it has loaded
    always @({c_buf_en_n, c_d_dir, c_d_oe_n, c_ack_o, c_ack_oe_n, c_den_o, c_den_oe_n, c_irq_oe_n})
        if (configured && $isunknown({c_buf_en_n, c_d_dir, c_d_oe_n, c_ack_o, c_ack_oe_n, c_den_o, c_den_oe_n, c_irq_oe_n}))
            fail("a pin of the card's FPGA is unknown");

    // ---- The tests ------------------------------------------------------------------------------------------------------------
    task automatic report_cycles();
        foreach (st_n[key]) begin
            string spread;
            spread = "";
            for (int c = st_lo[key]; c <= st_hi[key]; c++)
                if (st_c.exists($sformatf("%s|%0d", key, c))) spread = {spread, $sformatf(", %0d of %0d", st_c[$sformatf("%s|%0d", key, c)], c)};
            $display("RESULT cycles %s: %0d, %0d to %0d clocks, %0.2f on average (%s)", key, st_n[key], st_lo[key], st_hi[key],
                     1.0 * st_sum[key] / st_n[key], spread.substr(2, spread.len() - 1));
        end
    endtask

    // every size at every alignment, at a, in one part of the memory
    task automatic sizes(input logic [23:0] base);
        logic [23:0] a;
        for (int al = 0; al < 4; al++) for (int n = 1; n <= 4; n++) begin
            a = base + 8 * (4 * al + n) + al;
            mw(a, n, $urandom);
            mr(a, n);
            mr({a[23:2], 2'b00}, 4);
            mr({a[23:2], 2'b00} + 24'd4, 4);
        end
    endtask
    // somewhere in the card's memory that can be read: graphics only where it has been written
    function automatic logic [23:0] somewhere(input int n);
        case ($urandom_range(9))
            0, 1:    return 24'h001000 + $urandom_range(1024 - n);          // graphics, written first
            2:       return 24'hDFFF00 + $urandom_range(256 - n);           // the top of graphics, and over into text
            3, 4:    return 24'hE00000 + $urandom_range(24'h1FFFF);         // text
            5:       return 24'hE20000 + $urandom_range(24'h7FFF);          // the fonts, 0 read-only
            6:       return 24'hE30000 + $urandom_range(24'h3FF);           // the palette
            7:       return 24'hE40000 + $urandom_range(24'hFFF);           // the status line
            8:       return 24'hE28000 + $urandom_range(24'h27FFF - n + 1);  // between, up to the blitter
            default: return 24'hE70000 + $urandom_range(24'h18FFFF - n + 1); // above them: reads 0
        endcase                                         // (the blitter and the pointer are section 10's)
    endfunction

    // the blitter's and the pointer's registers aren't in card_model.sv: a longword, against what it should be
    task automatic xr_is(input logic [23:0] a, input logic [31:0] want, input string what);
        xfer({8'h50, a}, 4, 1'b1, 32'd0);  checks++;
        if (q !== want) fail($sformatf("%s at 0x50%h: %h, want %h", what, a, q, want));
    endtask
    task automatic blit_wait();                         // STATUS until the blitter isn't busy
        for (int k = 0; k < 2000; k++) begin
            xfer(32'h50E5_0024, 4, 1'b1, 32'd0);
            if (q[8] === 1'b0) return;
        end
        fail("the blitter stays busy");
    endtask
    // what a blit should do, in card_model.sv's memory: rows of n bytes from src, or of the byte fill when that's 0-255
    task automatic blit_model(input int src, input int spitch, input int dst, input int dpitch, input int rows, input int n,
                              input int fill);
        logic [23:0] b;
        logic [7:0]  v;
        for (int y = 0; y < rows; y++) for (int x = 0; x < n; x++) begin
            v = (fill >= 0) ? 8'(fill) : m.gfx_byte(src + y * spitch + x);
            b = 24'(dst + y * dpitch + x);
            m.write(b[23:2], 4'b1000 >> b[1:0], {4{v}}, 1'b1);
        end
    endtask
    task automatic random_accesses(input int count);
        logic [23:0] a;
        int n;
        for (int i = 0; i < count; i++) begin
            n = 1 + $urandom_range(3);
            a = somewhere(n);
            if ($urandom_range(1)) mw(a, n, $urandom);
            mr(a, n);
        end
    endtask

    int          i, n, r, line, got, want;
    realtime     t0, t1, t2;
    logic [31:0] w, l;
    initial begin
        dut.u_ddr3.start_clocks = 15000;                // ready 150 us after the card loads
        draw_delays();
        #1 $readmemh("card_page.hex", m.t.text);        // what card_top.v loads into text

        // ---- 1. The card hasn't loaded: V4 times the cycle out, and the card drives nothing ----
        #1000 sys_reset_n = 1'b1;
        repeat (20) @(posedge clk);
        berr_ok = 1'b1;
        t0 = $realtime;  rb(8'h00);  t1 = $realtime;
        if (!x_berr) fail("a card that hasn't loaded answered");
        xfer(32'h5000_0000, 4, 1'b0, 32'h1234_5678);
        if (!x_berr) fail("a card that hasn't loaded took a write");
        berr_ok = 1'b0;
        v4w(8'h07, 8'h5A);  v4r_is(8'h07, 8'h5A);  v4r_is(8'h03, 8'h02);
        if (in_on || a2b_on || b2a_on || sACK_n !== 1'b1 || sDEN_n !== 1'b1 || sIRQ_n !== 1'b1)
            fail("the card drives something before it has loaded");
        $display("RESULT before the card has loaded: a read of its registers ends in V4's bus error after %0.2f us; the card drives nothing", (t1 - t0) / 1000.0);

        // ---- 2. It loads. Its registers and block RAM answer before the DDR3 is ready ----
        configured = 1'b1;  clk100_on = 1'b1;  t0 = $realtime;
        begin : load_wait
            fork
                begin wait (in_on === 1'b1);  disable load_wait; end
                begin #50_000;                disable load_wait; end
            join
        end
        if (in_on !== 1'b1) begin
            fail("BUF_EN* hasn't come on 50 us after the card loaded");
            $display("TB FAIL: %0d errors, %0d at the DDR3 stand-in", errors, dut.u_ddr3.errors);
            $finish;
        end
        $display("RESULT the card loads: its input buffers come on %0.2f us later (BUF_EN*)", ($realtime - t0) / 1000.0);
        repeat (4) @(posedge clk);
        for (r = 0; r < 5; r++) rb_is(r, after_reset(r), "ID and VERSION");
        xfer(32'h3000_0500, 4, 1'b1, 32'd0);  checks++;
        if (q !== 32'h5256_4944) fail($sformatf("ID as a longword: %h", q));
        rb(8'h05);
        if (q[0] !== 1'b0) fail("STATUS says the DDR3 is ready before it is");
        if (q[4] !== 1'b1) fail("STATUS doesn't see the display");
        mw(24'h001000, 4, 32'hDEAD_BEEF);  mr(24'h001000, 4);           // graphics: dropped, and 0
        mw(24'h001006, 2, 32'h0000_1234);  mr(24'h001004, 4);
        for (i = 0; i < 20; i++) mr(24'hE00000 + 4 * i, 4);               // the power-up screen
        for (i = 1; i < 9; i++) mr(24'hE00000 + 512 * i + 4 * (3 * i), 4);
        mr(24'hE00000 + 512 * 24, 4);
        mr(24'hE20000 + 16 * 8'h41, 4);  mr(24'hE20000 + 16 * 8'h41 + 4, 4);      // font 0, read-only
        mw(24'hE20410, 4, 32'h0F0F_0F0F);  mr(24'hE20410, 4);
        for (i = 0; i < 8; i++) mr(24'hE30000 + 4 * (37 * i), 4);         // the palette
        if (dut.ddr_ready) fail("the DDR3 was ready too soon for these tests: start_clocks");
        $display("RESULT before the DDR3 is ready: ID, VERSION, the power-up screen, font 0 and the palette read right; graphics reads 0 and drops writes (%0d errors so far)", errors);

        // ---- 3. The DDR3 is ready. Every size at every alignment, in every part of the memory, then at random ----
        begin : ready_wait
            fork
                begin wait (dut.ddr_ready === 1'b1);  disable ready_wait; end
                begin #1_000_000;                     disable ready_wait; end
            join
        end
        if (dut.ddr_ready !== 1'b1) begin
            fail("the DDR3 isn't ready 1 ms after the card loaded");
            $display("TB FAIL: %0d errors, %0d at the DDR3 stand-in", errors, dut.u_ddr3.errors);
            $finish;
        end
        repeat (20) @(posedge clk);
        rb(8'h05);
        if (q[1:0] !== 2'b11) fail($sformatf("STATUS %h once the DDR3 and the pixel clock are ready", q[7:0]));
        for (i = 0; i < 256; i++) mw(24'h001000 + 4 * i, 4, $urandom);
        for (i = 0; i < 64; i++)  mw(24'hDFFF00 + 4 * i, 4, $urandom);
        sizes(24'h001200);                              // graphics
        sizes(24'hDFFF80);                              // the top of graphics
        mw(24'hDFFFFD, 4, $urandom);  mr(24'hDFFFFD, 4);  mr(24'hDFFFFE, 4);     // over the end of graphics, into text
        sizes(24'hE00400);                              // text
        sizes(24'hE21800);                              // font 1
        sizes(24'hE20800);                              // font 0
        sizes(24'hE30100);                              // the palette
        sizes(24'hE30380);                              // its end, and past it
        sizes(24'hE40200);                              // the status line
        sizes(24'hE40F80);                              // its end, and past it
        sizes(24'hE28000);                              // between the fonts and the palette
        sizes(24'hF00000);                              // above it all
        $display("RESULT every size at every alignment: %0d reads compared, %0d errors so far", checks, errors);
        random_accesses(1500);
        $display("RESULT 1500 accesses at random: %0d reads compared, %0d errors so far", checks, errors);

        // ---- 4. The registers ----
        for (r = 0; r < 256; r++) if (after_reset(r) >= 0) rb_is(r, after_reset(r), "after reset");
        xfer(32'h3000_0518, 4, 1'b1, 32'd0);  checks++;
        if (q !== {8'd80, 8'd25, 8'd0, 8'd20}) fail($sformatf("COLS-TOP as a longword: %h", q));
        xfer(32'h3000_0510, 2, 1'b1, 32'd0);  checks++;
        if (q[15:0] !== 16'h0800) fail($sformatf("PITCH as a word: %h", q[15:0]));
        wb(8'h28, 8'hA5);  rb_is(8'h28, 8'hA5, "SCRATCH");
        xfer(32'h3000_0528, 2, 1'b0, 32'h0000_3C77);  rb_is(8'h28, 8'h3C, "SCRATCH, by a word");  rb_is(8'h29, 8'h00, "after SCRATCH");
        wb(8'h0A, 8'h01);  rb_is(8'h0A, 8'h00, "RASTER, before 0B is written");
        wb(8'h0B, 8'h2C);  rb_is(8'h0A, 8'h01, "RASTER");  rb_is(8'h0B, 8'h2C, "RASTER");
        xfer(32'h3000_050A, 2, 1'b0, 32'h0000_00C8);  xfer(32'h3000_050A, 2, 1'b1, 32'd0);  checks++;
        if (q[15:0] !== 16'h00C8) fail($sformatf("RASTER as a word: %h", q[15:0]));
        for (i = 0; i < 12; i++) begin                  // LINE, against the picture's own counter
            xfer(32'h3000_0512, 2, 1'b1, 32'd0);  checks++;
            got = q[9:0];
            if (got != line_at_12 && got != (line_at_12 + 524) % 525) fail($sformatf("LINE %0d, the picture is on line %0d", got, line_at_12));
            repeat ($urandom_range(400, 50)) @(posedge clk);
        end
        for (i = 0; i < 4; i++) begin                   // FRAMES, against the bench's count
            if (i == 2) skip_to(477);
            xfer(32'h3000_0514, 4, 1'b1, 32'd0);  checks++;
            if (q !== frames_at_14) fail($sformatf("FRAMES %0d, the bench counted %0d", q, frames_at_14));
            if (i == 2) repeat (2500) @(posedge clk);
        end
        $display("RESULT FRAMES %0d after a jump to the end of a frame", q);
        rb_is(8'h24, 8'h03, "DDC, at rest");
        wb(8'h24, 8'h02);  rb_is(8'h24, 8'h02, "DDC, SDA pulled low");
        if (hdmi1_sda !== 1'b0 || hdmi1_scl !== 1'b1) fail("DDC: the lines aren't as written");
        wb(8'h24, 8'h01);  rb_is(8'h24, 8'h01, "DDC, SCL pulled low");
        wb(8'h24, 8'h03);  rb_is(8'h24, 8'h03, "DDC, let go");
        disp_sda_low = 1'b1;  rb_is(8'h24, 8'h02, "DDC, the display pulling SDA");  disp_sda_low = 1'b0;
        for (r = 8'h30; r <= 8'h33; r++) rb(r);
        $display("RESULT registers: all 256 read after reset, words and longwords on the 8-bit port, SCRATCH, RASTER, LINE, FRAMES, DDC (%0d errors so far)", errors);

        // ---- 5. Interrupts, through V4's interrupt controller ----
        v4w(8'h01, 8'h08);                              // V4's mask: the slots' A24 line, level 3
        wb(8'h07, 8'h03);  wb(8'h06, 8'h01);            // the vertical blank
        skip_to(476);
        irq_expected = 1'b1;
        @(posedge dut.vblank_start);  t0 = $realtime;
        for (i = 0; i < 2000 && ipl_n !== 3'b100; i++) @(posedge clk);
        t1 = $realtime;
        if (ipl_n !== 3'b100) fail($sformatf("no level 3 interrupt after the vertical blank (IPL %b)", ipl_n));
        xfer(32'hFFFF_FFF7, 1, 1'b1, 32'd0, 3'b111);  checks++;
        if (q[7:0] !== 8'hB4) fail($sformatf("interrupt vector %h, want B4", q[7:0]));
        rb(8'h07);
        if (q[0] !== 1'b1) fail("INT_STAT doesn't show the vertical blank");
        wb(8'h07, 8'h01);  t2 = $realtime;
        for (i = 0; i < 2000 && ipl_n !== 3'b111; i++) @(posedge clk);
        if (ipl_n !== 3'b111) fail("the interrupt stayed after INT_STAT was cleared");
        $display("RESULT vertical-blank interrupt: IPL 3 %0.2f us after the frame ended, vector B4; IPL gone %0.2f us after the clearing write",
                 (t1 - t0) / 1000.0, ($realtime - t2) / 1000.0);
        irq_expected = 1'b0;
        // the raster line, in the picture and in the back porch
        for (i = 0; i < 2; i++) begin
            line = (i == 0) ? 300 : 500;
            wb(8'h06, 8'h00);  wb(8'h07, 8'h03);
            xfer(32'h3000_050A, 2, 1'b0, line);
            wb(8'h06, 8'h02);
            skip_to(line - 3);
            irq_expected = 1'b1;
            wait (line_of(dut.u_card.u_timing.y, 0) == line);  t0 = $realtime;
            for (n = 0; n < 2000 && ipl_n !== 3'b100; n++) @(posedge clk);
            t1 = $realtime;
            if (ipl_n !== 3'b100) fail($sformatf("no interrupt for raster line %0d", line));
            xfer(32'h3000_0512, 2, 1'b1, 32'd0);  got = q[9:0];
            if (got != line) fail($sformatf("raster interrupt for line %0d, but LINE says %0d", line, got));
            xfer(32'hFFFF_FFF7, 1, 1'b1, 32'd0, 3'b111);
            if (q[7:0] !== 8'hB4) fail($sformatf("interrupt vector %h, want B4", q[7:0]));
            rb(8'h07);
            if (q[1] !== 1'b1) fail("INT_STAT doesn't show the raster line");
            wb(8'h07, 8'h02);
            for (n = 0; n < 2000 && ipl_n !== 3'b111; n++) @(posedge clk);
            if (ipl_n !== 3'b111) fail("the raster interrupt stayed after INT_STAT was cleared");
            irq_expected = 1'b0;
            $display("RESULT raster interrupt for line %0d: IPL 3 %0.2f us after the line began, LINE read %0d in the handler", line, (t1 - t0) / 1000.0, got);
        end
        wb(8'h06, 8'h00);  wb(8'h07, 8'h03);            // not enabled: it shows in INT_STAT, and nothing else happens
        skip_to(477);
        @(posedge dut.vblank_start);
        repeat (40) @(posedge clk);
        rb(8'h07);
        if (q[0] !== 1'b1) fail("INT_STAT doesn't show a vertical blank that isn't enabled");
        wb(8'h07, 8'h01);  rb_is(8'h07, 8'h00, "INT_STAT, cleared");

        // ---- 6. V4's reset: the registers start again, the memory stays ----
        v4w(8'h01, 8'h00);                              // V4's mask off, so that INT_EN below asks for nothing
        wb(8'h09, 8'h5A);  wb(8'h28, 8'h77);  wb(8'h06, 8'h03);  wb(8'h18, 8'd64);
        sys_reset_n = 1'b0;
        repeat (40) @(posedge clk);
        sys_reset_n = 1'b1;
        repeat (20) @(posedge clk);
        for (r = 0; r < 256; r++) if (after_reset(r) >= 0) rb_is(r, after_reset(r), "after V4's reset");
        xfer(32'h3000_0514, 4, 1'b1, 32'd0);
        if (q !== frames_at_14 || q > 1) fail($sformatf("FRAMES %0d after V4's reset", q));
        for (i = 0; i < 200; i++) begin n = 1 + $urandom_range(3);  mr(somewhere(n), n); end
        $display("RESULT V4's reset: every register back as after power-up, the memory as it was (%0d errors so far)", errors);

        // ---- 7. The DDR3 stops for 18 us: V4's time-out ends the read with a bus error, and the card recovers ----
        dut.u_ddr3.stall = 1800;
        berr_ok = 1'b1;  t0 = $realtime;
        mr(24'h001100, 4);
        if (!x_berr) fail("a read the DDR3 didn't answer for 18 us didn't end in a bus error");
        berr_ok = 1'b0;  t1 = $realtime;
        mr(24'h001204, 4);  t2 = $realtime;             // another block: the late answer for 001100 mustn't do
        for (i = 0; i < 100; i++) begin n = 1 + $urandom_range(3);  mr(somewhere(n), n); end
        $display("RESULT the DDR3 stopped for 18 us: bus error after %0.2f us, the next read took %0.2f us, and the card goes on as before",
                 (t1 - t0) / 1000.0, (t2 - t1) / 1000.0);

        // ---- 8. The card's cycles among V4's own ----
        for (i = 0; i < 40; i++) begin
            w = $urandom;
            wb(8'h28, w[7:0]);  v4w(8'h07, w[15:8]);  mw(24'h001000 + 4 * i, 4, w);
            v4r_is(8'h03, 8'h02);  rb_is(8'h28, w[7:0], "SCRATCH, among V4's cycles");  v4r_is(8'h07, w[15:8]);  mr(24'h001000 + 4 * i, 4);
        end

        // ---- 9. 1024x768 at 16 bits a pixel, which keeps the DDR3 busy, while the 68030 uses graphics ----
        wb(8'h08, 8'h22);
        for (i = 0; i < 4000; i++) begin rb(8'h05); if (q[1]) break; end
        repeat (3000) @(posedge clk);
        wb(8'h05, 8'h80);                               // clear LATE
        tag = ", 1024x768x16 on the screen";
        for (i = 0; i < 400; i++) begin
            n = 1 + $urandom_range(3);
            if ($urandom_range(1)) mw(24'h001000 + $urandom_range(1024 - n), n, $urandom);
            else                   mr(24'h001000 + $urandom_range(1024 - n), n);
        end
        tag = "";
        rb(8'h05);
        if (q[7] !== 1'b0) fail("the picture was late while the 68030 used graphics");
        $display("RESULT 1024x768x16 on the screen: 400 graphics accesses, the picture never late (%0d errors so far)", errors);
        wb(8'h08, 8'h00);

        // ---- 10. The blitter and the mouse pointer (docs/VideoAccel.md), through the slot ----
        xr_is(24'hE50028, 32'd0, "DONE, before any blit");
        xr_is(24'hE50024, 32'h0000_0010, "the blitter's STATUS, at rest");
        for (i = 0; i < 9; i++) begin                   // SRC to GO, written as longwords: what each keeps
            w = $urandom;
            if (i == 8) w[0] = 1'b1;                    // GO would queue a blit: make it one that's refused (op 3)
            if (i == 8) w[1] = 1'b1;
            xfer(32'h50E5_0000 + 4 * i, 4, 1'b0, w);
            l = (i == 0) ? w & 32'h07FF_FFFF : (i < 4) ? w & 32'h00FF_FFFF : (i == 4) ? w & 32'hFFFF_1FFF :
                (i == 8) ? w & 32'h0000_0FFF : w & 32'h0000_FFFF;
            xr_is(24'hE50000 + 4 * i, l, "a blitter register");
        end
        blit_wait();
        xr_is(24'hE50024, 32'h0000_0410, "STATUS after a GO that's refused");
        xr_is(24'hE50028, 32'd1, "DONE after a refused blit");
        xfer(32'h50E5_0026, 1, 1'b0, 32'h0000_0004);   // writing 1 to bit 10 clears it
        xr_is(24'hE50024, 32'h0000_0010, "STATUS after clearing bit 10");
        xfer(32'h50E5_0016, 2, 1'b0, 32'h0000_1234);  xfer(32'h50E5_0017, 1, 1'b0, 32'h0000_0056);   // FG by a word, then a byte
        xr_is(24'hE50014, 32'h0000_1256, "FG, by a word and a byte");
        xr_is(24'hE5002C, 32'd0, "past the blitter's registers");
        xr_is(24'hE500FC, 32'd0, "past the blitter's registers");
        // a FILL of 3 rows of 10 bytes, 64 apart, with its interrupt
        for (i = 0; i < 192; i++) mw(24'h002000 + 4 * i, 4, $urandom);
        xfer(32'h50E5_0008, 4, 1'b0, 32'h0000_2005);    // DST
        xfer(32'h50E5_000C, 4, 1'b0, 32'h0000_0040);    // DPITCH
        xfer(32'h50E5_0010, 4, 1'b0, 32'h0003_000A);    // SIZE: 3 rows, 10 pixels
        xfer(32'h50E5_0014, 4, 1'b0, 32'h0000_00A5);    // FG
        v4w(8'h01, 8'h08);                              // V4's mask: the slots' level 3
        wb(8'h07, 8'h07);  wb(8'h06, 8'h04);            // only a blit may interrupt
        irq_expected = 1'b1;
        xfer(32'h50E5_0020, 4, 1'b0, 32'h0000_0830);    // GO: FILL, put down, interrupt when done
        t0 = $realtime;
        for (i = 0; i < 4000 && ipl_n !== 3'b100; i++) @(posedge clk);
        t1 = $realtime;
        if (ipl_n !== 3'b100) fail($sformatf("no level 3 interrupt after the blit (IPL %b)", ipl_n));
        xfer(32'hFFFF_FFF7, 1, 1'b1, 32'd0, 3'b111);  checks++;
        if (q[7:0] !== 8'hB4) fail($sformatf("interrupt vector %h, want B4", q[7:0]));
        rb(8'h07);
        if (q[2] !== 1'b1) fail("INT_STAT doesn't show the blit");
        wb(8'h07, 8'h04);
        for (i = 0; i < 2000 && ipl_n !== 3'b111; i++) @(posedge clk);
        if (ipl_n !== 3'b111) fail("the blit's interrupt stayed after INT_STAT was cleared");
        irq_expected = 1'b0;
        wb(8'h06, 8'h00);  v4w(8'h01, 8'h00);
        blit_model(0, 0, 'h2005, 'h40, 3, 10, 'hA5);
        for (i = 0; i < 48; i++) mr(24'h002000 + 4 * i, 4);
        xr_is(24'hE50028, 32'd2, "DONE after the FILL");
        // a COPY of those rows: GO by a word at 0x22, and then by its two bytes, of which the second queues it
        xfer(32'h50E5_0000, 4, 1'b0, 32'h0000_2004);    // SRC
        xfer(32'h50E5_0004, 4, 1'b0, 32'h0000_0040);    // SPITCH
        xfer(32'h50E5_0008, 4, 1'b0, 32'h0000_2107);    // DST: 3 bytes further on in its block
        xfer(32'h50E5_0010, 4, 1'b0, 32'h0003_000C);    // SIZE: 3 rows, 12 pixels
        xfer(32'h50E5_0022, 2, 1'b0, 32'h0000_0031);    // GO: COPY, put down
        blit_wait();
        blit_model('h2004, 'h40, 'h2107, 'h40, 3, 12, -1);
        xfer(32'h50E5_0008, 4, 1'b0, 32'h0000_2209);
        xfer(32'h50E5_0022, 1, 1'b0, 32'h0000_0000);    // GO's bits 15-8 alone
        repeat (300) @(posedge clk);
        xr_is(24'hE50028, 32'd3, "DONE after a byte of GO that isn't its last");
        xfer(32'h50E5_0023, 1, 1'b0, 32'h0000_0031);    // and its last byte
        blit_wait();
        blit_model('h2004, 'h40, 'h2209, 'h40, 3, 12, -1);
        for (i = 0; i < 192; i++) mr(24'h002000 + 4 * i, 4);
        xr_is(24'hE50028, 32'd4, "DONE after the COPYs");
        xr_is(24'hE50020, 32'h0000_0031, "GO, as last written");
        // the pointer: POS, CTRL, a colour and its picture; what isn't there reads 0
        xfer(32'h50E5_0100, 4, 1'b0, 32'hFFF0_0123);  xr_is(24'hE50100, 32'hFFF0_0123, "POS");
        xfer(32'h50E5_0104, 4, 1'b0, 32'hFFFF_FFFF);  xr_is(24'hE50104, 32'h0000_0001, "CTRL");
        xfer(32'h50E5_0104, 1, 1'b0, 32'h0000_0000);  xr_is(24'hE50104, 32'h0000_0001, "CTRL, after a write to its top byte");
        xfer(32'h50E5_0107, 1, 1'b0, 32'h0000_0000);  xr_is(24'hE50104, 32'h0000_0000, "CTRL, after a write to its bit");
        xfer(32'h50E5_0148, 4, 1'b0, 32'hAB12_3456);  xr_is(24'hE50148, 32'h0012_3456, "a colour");
        xfer(32'h50E5_014D, 2, 1'b0, 32'h0000_789A);  xr_is(24'hE5014C, 32'h0078_9A00, "a colour, by a word");
        xr_is(24'hE50108, 32'd0, "after CTRL");
        xr_is(24'hE50180, 32'd0, "after the colours");
        xr_is(24'hE501FC, 32'd0, "the end of the pointer's registers");
        xfer(32'h50E6_0010, 4, 1'b0, 32'h1234_5678);  xr_is(24'hE60010, 32'h1234_5678, "the pointer's picture");
        xfer(32'h50E6_07FC, 2, 1'b0, 32'h0000_9ABC);  xr_is(24'hE607FC, 32'h9ABC_0000, "the end of its picture, by a word");
        xr_is(24'hE60810, 32'd0, "past the pointer's picture");
        xr_is(24'hE6FFFC, 32'd0, "past the pointer's picture");
        // V4's reset: the registers start again; the pointer's colours and picture stay
        xfer(32'h50E5_0104, 4, 1'b0, 32'h0000_0001);
        sys_reset_n = 1'b0;
        repeat (40) @(posedge clk);
        sys_reset_n = 1'b1;
        repeat (20) @(posedge clk);
        for (i = 0; i < 11; i++) xr_is(24'hE50000 + 4 * i, (i == 9) ? 32'h0000_0010 : 32'd0, "a blitter register after V4's reset");
        xr_is(24'hE50100, 32'd0, "POS after V4's reset");
        xr_is(24'hE50104, 32'd0, "CTRL after V4's reset");
        xr_is(24'hE50148, 32'h0012_3456, "a colour after V4's reset");
        xr_is(24'hE60010, 32'h1234_5678, "the pointer's picture after V4's reset");
        rb_is(8'h04, 8'h02, "VERSION after V4's reset");
        $display("RESULT the blitter and the pointer: a FILL's interrupt %0.2f us after GO; GO by longword, word and bytes; registers, colours and picture read back; V4's reset (%0d errors so far)",
                 (t1 - t0) / 1000.0, errors);

        // ---- 11. The corners: every delay its longest, its shortest, and the card and the mainboard apart ----
        for (int c = 1; c <= 4; c++) begin
            corner = c;
            corner_name = (c == 1) ? "all slow" : (c == 2) ? "all fast" : (c == 3) ? "card slow, mainboard fast" : "card fast, mainboard slow";
            draw_delays();
            repeat (10) @(posedge clk);
            sizes(24'h001200);
            sizes(24'hE00800);
            for (r = 8'h18; r < 8'h22; r++) rb_is(r, after_reset(r), "at a corner");
            xfer(32'h3000_0518, 4, 1'b1, 32'd0);  wb(8'h28, 8'hC3);  rb_is(8'h28, 8'hC3, "SCRATCH at a corner");
            v4w(8'h07, 8'h3C);  v4r_is(8'h07, 8'h3C);
            random_accesses(200);
        end
        corner = 0;  corner_name = "at random";

        // ---- The end ----
        repeat (100) @(posedge clk);
        report_cycles();
        $display("RESULT EXP_D: V4's buffers and the card's drove it together for at most %0.1f ns, never with different data", ov_max);
        $display("RESULT after AS rises at the slot: nEXP_ACK high within %0.1f ns, nEXP_DATA_EN within %0.1f ns, the card's data drivers off within %0.1f ns",
                 ack_up_max, den_up_max, drv_off_max);
        $display("RESULT #29A: U54-U57 let go of the 68030's data bus within %0.1f ns of AS (50 allowed)", r29_max);
        $display("RESULT %0d reads compared; the DDR3 stand-in took %0d writes and %0d reads and found %0d problems",
                 checks, dut.u_ddr3.writes, dut.u_ddr3.reads, dut.u_ddr3.errors);
        if (errors == 0 && dut.u_ddr3.errors == 0) $display("TB PASS");
        else $display("TB FAIL: %0d errors, %0d at the DDR3 stand-in", errors, dut.u_ddr3.errors);
        $finish;
    end

    initial begin
        #40_000_000;
        fail("the bench ran out of time");
        $display("TB FAIL: out of time");
        $finish;
    end

endmodule
