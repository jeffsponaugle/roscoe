// card_top.v - phase 4: the video card in a V4 slot
//
// Revision 2, 18 Dec 2026. For an Alchitry Pt V2 with an Hd V2 on top and a Br V2 Wide under it, on the card's PCB.
// Checked in simulation by tb_slot.sv, with V4's own HDL as the mainboard; not yet run on hardware.
//   Revision 2: the blitter's interrupt, from videocard.v to slotregs.v (docs/VideoAccel.md). card_page.hex says
//   logic version 2.
//   Revision 1, 17 Dec 2026.
// docs/VideoCard.md has the design: the slot in 2.3 and 2.4, the pins in Section 4 and card_pins.csv, the registers in
// Section 11, start-up in Section 12.
//
//   videocard.v     the card's memory and picture, as in phase 3, with the blitter and the mouse pointer
//   slot.v          the slot's handshake, its byte lanes and the data bus
//   slotregs.v      the registers that come with the slot: ID, interrupts, LINE, FRAMES, DDC
//   ddr3_pt         AMD's DDR3 controller, made from ddr3_pt.prj (check-video.ps1)
//   pixclk.v        the pixel clock, and Project F's library for HDMI, as in phase 1
//
// Everything but the picture runs on clk, the DDR3 controller's 100 MHz. Until that clock runs and its reset has
// ended, BUF_EN* stays high: the input translators are off, the card drives nothing, and the 68030 gets a bus error
// from every access, as if there were no card. At power-up the screen shows card_page.hex (gen-card-data.ps1).
//
// LEDs, in a row beside the Pt's button (0 is the farthest from it, 7 the nearest):
//   0   the mainboard's clock reaches the card (EBUS_CPU_CLK)
//   1   the mainboard holds the card in reset (nEXP_SYS_RESET)
//   2   the 68030 has used the card in the last 0.17 s
//   3   the pixel clock is running
//   4   a display is plugged in (its hot-plug signal is high)
//   5   the DDR3 is ready
//   6   the card is pulling its interrupt line, nEXP_IRQ3
//   7   blinks about once a second, by counting frames
// D2, on the card: the card answers the slot (BUF_EN* is low).
//
// J2, the logic analyser's header: see dbg below.

`timescale 1ns / 1ps

module card_top (
    input  wire        clk100,                  // the Pt's oscillator
    output wire [7:0]  led,
    output wire        led_d2,                  // high lights D2
    // the Hd's first port
    input  wire        hdmi1_hpd,               // hot plug, through the Hd (its jumper SJ2)
    inout  wire        hdmi1_sda,               // DDC, through the Hd's level shifter, which has the pull-ups
    inout  wire        hdmi1_scl,
    output wire        hdmi1_clk_p,
    output wire        hdmi1_clk_n,
    output wire [2:0]  hdmi1_d_p,               // 0 blue and syncs, 1 green, 2 red
    output wire [2:0]  hdmi1_d_n,
    // the DDR3, by the names in the controller's constraints
    inout  wire [15:0] ddr3_dq,
    inout  wire [1:0]  ddr3_dqs_p,
    inout  wire [1:0]  ddr3_dqs_n,
    output wire [13:0] ddr3_addr,
    output wire [2:0]  ddr3_ba,
    output wire        ddr3_ras_n,
    output wire        ddr3_cas_n,
    output wire        ddr3_we_n,
    output wire        ddr3_reset_n,
    output wire [0:0]  ddr3_ck_p,
    output wire [0:0]  ddr3_ck_n,
    output wire [0:0]  ddr3_cke,
    output wire [0:0]  ddr3_cs_n,
    output wire [1:0]  ddr3_dm,
    output wire [0:0]  ddr3_odt,
    // the slot, through the card's translators (Section 4)
    input  wire        s_clk,                   // EBUS_CPU_CLK, 16 MHz: only looked at, for LED 0
    input  wire [23:0] s_a,                     // EXP_A0-EXP_A23
    input  wire        s_as_n,                  // nEXP_CPU_AS
    input  wire        s_rw,                    // EXP_RW
    input  wire [1:0]  s_siz,                   // {nEXP_CPU_SIZ1, nEXP_CPU_SIZ0}, which aren't inverted
    input  wire        s_vmem_n,                // nEXP_VMEM_CS
    input  wire        s_vio_n,                 // nEXP_VIO_CS
    input  wire        s_rst_n,                 // nEXP_SYS_RESET
    inout  wire [31:0] s_d,                     // EXP_D0-EXP_D31, through U_DAT1 and U_DAT2
    output wire        d_dir,                   // their DIR: high from the slot to the FPGA
    output wire [3:0]  d_oe_n,                  // their enables: [3] D31-D24 ... [0] D7-D0
    output wire        ack_o,                   // nEXP_ACK, through U_OUT
    output wire        ack_oe_n,
    output wire        den_o,                   // nEXP_DATA_EN, through U_OUT
    output wire        den_oe_n,
    output wire        irq_oe_n,                // low pulls nEXP_IRQ3 low, through U_OUT
    output wire        buf_en_n,                // BUF_EN*: low turns on U_IN1 and U_IN2
    output wire [15:0] dbg                      // J2
);

    // ---- Clocks, as in phase 3 ---------------------------------------------------------------------------------------
    wire clk_osc, clk_200, pll_fb, pll_200, pll_locked;
    wire clk, rst;
    BUFG u_bufg_osc (.I(clk100), .O(clk_osc));
    PLLE2_BASE #(.CLKIN1_PERIOD(10.0), .DIVCLK_DIVIDE(1), .CLKFBOUT_MULT(10), .CLKOUT0_DIVIDE(5)) u_pll (
        .CLKIN1(clk_osc), .CLKFBIN(pll_fb), .CLKFBOUT(pll_fb), .CLKOUT0(pll_200),
        .CLKOUT1(), .CLKOUT2(), .CLKOUT3(), .CLKOUT4(), .CLKOUT5(),
        .LOCKED(pll_locked), .PWRDWN(1'b0), .RST(1'b0)
    );
    BUFG u_bufg_200 (.I(pll_200), .O(clk_200));

    // ---- What comes from outside and from the other clocks, on clk ----------------------------------------------------
    wire [1:0] res, res_now, res_pix;
    wire       stable, clk_pix, clk_5x, rst_pix;
    (* ASYNC_REG = "TRUE" *) reg [1:0] hpd_s = 2'b00, stable_s = 2'b00, srst_s = 2'b00, sclk_s = 2'b00;
    always @(posedge clk) begin
        hpd_s    <= {hpd_s[0], hdmi1_hpd};
        stable_s <= {stable_s[0], stable};
        srst_s   <= {srst_s[0], s_rst_n};
        sclk_s   <= {sclk_s[0], s_clk};
    end
    wire slot_rst = !srst_s[1];

    // The translators come on once clk runs and its reset is over. The slot's logic starts four clocks later, when what
    // they bring has come through its two flip-flops.
    reg       buf_off = 1'b1;
    reg [3:0] live    = 4'd0;
    always @(posedge clk) begin
        buf_off <= rst;
        live    <= rst ? 4'd0 : {live[2:0], 1'b1};
    end
    assign buf_en_n = buf_off;

    // ---- The DDR3 controller ------------------------------------------------------------------------------------------------
    wire         ddr_ready, app_en, app_rdy, app_wdf_wren, app_wdf_rdy, app_rd_data_valid;
    wire [2:0]   app_cmd;
    wire [27:0]  app_addr;
    wire [127:0] app_wdf_data, app_rd_data;
    wire [15:0]  app_wdf_mask;
    ddr3_pt u_ddr3 (
        .ddr3_dq(ddr3_dq), .ddr3_dqs_p(ddr3_dqs_p), .ddr3_dqs_n(ddr3_dqs_n), .ddr3_addr(ddr3_addr), .ddr3_ba(ddr3_ba),
        .ddr3_ras_n(ddr3_ras_n), .ddr3_cas_n(ddr3_cas_n), .ddr3_we_n(ddr3_we_n), .ddr3_reset_n(ddr3_reset_n),
        .ddr3_ck_p(ddr3_ck_p), .ddr3_ck_n(ddr3_ck_n), .ddr3_cke(ddr3_cke), .ddr3_cs_n(ddr3_cs_n), .ddr3_dm(ddr3_dm),
        .ddr3_odt(ddr3_odt),
        .sys_clk_i(clk_osc), .clk_ref_i(clk_200), .sys_rst(!pll_locked),
        .ui_clk(clk), .ui_clk_sync_rst(rst), .init_calib_complete(ddr_ready), .device_temp(),
        .app_addr(app_addr), .app_cmd(app_cmd), .app_en(app_en), .app_rdy(app_rdy),
        .app_wdf_data(app_wdf_data), .app_wdf_end(app_wdf_wren), .app_wdf_mask(app_wdf_mask),
        .app_wdf_wren(app_wdf_wren), .app_wdf_rdy(app_wdf_rdy),
        .app_rd_data(app_rd_data), .app_rd_data_end(), .app_rd_data_valid(app_rd_data_valid),
        .app_sr_req(1'b0), .app_ref_req(1'b0), .app_zq_req(1'b0), .app_sr_active(), .app_ref_ack(), .app_zq_ack()
    );

    // ---- The slot ----------------------------------------------------------------------------------------------------------
    wire        mem_rd, mem_wr, mem_room, mem_valid, reg_we, reg_re, selected;
    wire [23:2] mem_addr;
    wire [3:0]  mem_be;
    wire [31:0] mem_wdata, mem_rdata, d_out;
    wire [7:0]  reg_addr, reg_wdata, card_rdata, slot_rdata, slot_dbg;
    wire        d_oe;
    slot u_slot (
        .clk(clk), .rst(!live[3]),
        .s_a(s_a), .s_as_n(s_as_n), .s_rw(s_rw), .s_siz(s_siz), .s_vmem_n(s_vmem_n), .s_vio_n(s_vio_n),
        .s_d_in(s_d), .s_d_out(d_out), .s_d_oe(d_oe), .dat_dir(d_dir), .dat_oe_n(d_oe_n),
        .ack_n(ack_o), .ack_oe_n(ack_oe_n), .den_n(den_o), .den_oe_n(den_oe_n),
        .mem_rd(mem_rd), .mem_wr(mem_wr), .mem_addr(mem_addr), .mem_be(mem_be), .mem_wdata(mem_wdata),
        .mem_room(mem_room), .mem_valid(mem_valid), .mem_rdata(mem_rdata),
        .reg_we(reg_we), .reg_re(reg_re), .reg_addr(reg_addr), .reg_wdata(reg_wdata),
        .reg_rdata(card_rdata | slot_rdata),
        .selected(selected), .dbg(slot_dbg)
    );
    assign s_d = d_oe ? d_out : 32'bz;

    // ---- The card -----------------------------------------------------------------------------------------------------------
    wire [7:0] red, green, blue;
    wire       de, hsync, vsync, vblank_start, blit_done;
    videocard #(.TEXT_FILE("card_page.hex"), .FONT_FILE("text_font.hex"), .PALETTE_FILE("palette.hex")) u_card (
        .clk(clk), .rst(rst), .ddr_ready(ddr_ready),
        .mem_rd(mem_rd), .mem_wr(mem_wr), .mem_addr(mem_addr), .mem_be(mem_be), .mem_wdata(mem_wdata),
        .mem_room(mem_room), .mem_valid(mem_valid), .mem_rdata(mem_rdata),
        .reg_rst(slot_rst), .reg_we(reg_we), .reg_re(reg_re), .reg_addr(reg_addr), .reg_wdata(reg_wdata),
        .reg_rdata(card_rdata),
        .pix_stable(stable_s[1]), .display(hpd_s[1]), .res(res), .vblank_start(vblank_start), .line_late(),
        .blit_done(blit_done),
        .app_en(app_en), .app_cmd(app_cmd), .app_addr(app_addr), .app_rdy(app_rdy), .app_wdf_wren(app_wdf_wren),
        .app_wdf_data(app_wdf_data), .app_wdf_mask(app_wdf_mask), .app_wdf_rdy(app_wdf_rdy),
        .app_rd_data_valid(app_rd_data_valid), .app_rd_data(app_rd_data),
        .clk_pix(clk_pix), .rst_pix(rst_pix), .res_pix(res_pix),
        .red(red), .green(green), .blue(blue), .de(de), .hsync(hsync), .vsync(vsync)
    );

    wire       irq, sda_low, scl_low, line_new;
    slotregs u_regs (
        .clk(clk), .rst(slot_rst), .we(reg_we), .re(reg_re), .addr(reg_addr), .wdata(reg_wdata), .rdata(slot_rdata),
        .vblank_start(vblank_start), .blit_done(blit_done),
        .sda_in(hdmi1_sda), .scl_in(hdmi1_scl), .sda_low(sda_low), .scl_low(scl_low),
        .irq(irq), .line(), .line_new(line_new),
        .clk_pix(clk_pix), .rst_pix(rst_pix), .res_pix(res_pix)
    );
    assign irq_oe_n  = !irq;
    assign hdmi1_sda = sda_low ? 1'b0 : 1'bz;
    assign hdmi1_scl = scl_low ? 1'b0 : 1'bz;

    // the pixel clock. The resolution's two bits can arrive a clock apart, so it only takes what has been the same for
    // two clocks.
    (* ASYNC_REG = "TRUE" *) reg [1:0] res_s1 = 2'd0, res_s2 = 2'd0;
    reg [1:0] res_s3 = 2'd0, res_osc = 2'd0;
    always @(posedge clk_osc) begin
        res_s1 <= res;
        res_s2 <= res_s1;
        res_s3 <= res_s2;
        if (res_s2 == res_s3) res_osc <= res_s3;
    end
    pixclk u_pixclk (
        .clk100(clk_osc), .res(res_osc), .res_now(res_now), .stable(stable),
        .clk_pix(clk_pix), .clk_5x(clk_5x), .rst_pix(rst_pix), .res_pix(res_pix)
    );

    // ---- HDMI: Project F's encoders, serialisers and output buffers --------------------------------------------------------
    wire [2:0] tmds_d;
    wire       tmds_clk;
    dvi_generator u_dvi (
        .clk_pix(clk_pix), .clk_pix_5x(clk_5x), .rst_pix(rst_pix), .de(de),
        .data_in_ch0(blue), .data_in_ch1(green), .data_in_ch2(red),
        .ctrl_in_ch0({vsync, hsync}), .ctrl_in_ch1(2'b00), .ctrl_in_ch2(2'b00),
        .tmds_ch0_serial(tmds_d[0]), .tmds_ch1_serial(tmds_d[1]), .tmds_ch2_serial(tmds_d[2]),
        .tmds_clk_serial(tmds_clk)
    );
    tmds_out u_out_d0  (.tmds(tmds_d[0]), .pin_p(hdmi1_d_p[0]), .pin_n(hdmi1_d_n[0]));
    tmds_out u_out_d1  (.tmds(tmds_d[1]), .pin_p(hdmi1_d_p[1]), .pin_n(hdmi1_d_n[1]));
    tmds_out u_out_d2  (.tmds(tmds_d[2]), .pin_p(hdmi1_d_p[2]), .pin_n(hdmi1_d_n[2]));
    tmds_out u_out_clk (.tmds(tmds_clk),  .pin_p(hdmi1_clk_p),  .pin_n(hdmi1_clk_n));

    // ---- LEDs and J2 ---------------------------------------------------------------------------------------------------------
    reg        sclk_was = 1'b0;
    reg [15:0] sclk_quiet = 16'hFFFF;               // clocks since EBUS_CPU_CLK last changed, up to 655 us
    reg [23:0] unused = 24'hFFFFFF;                 // clocks since the 68030 last used the card, up to 0.17 s
    reg [5:0]  frames = 6'd0;
    always @(posedge clk) begin
        sclk_was <= sclk_s[1];
        if (sclk_s[1] != sclk_was) sclk_quiet <= 16'd0;
        else if (!(&sclk_quiet))   sclk_quiet <= sclk_quiet + 16'd1;
        if (selected)              unused <= 24'd0;
        else if (!(&unused))       unused <= unused + 24'd1;
        if (vblank_start)          frames <= frames + 6'd1;
    end
    assign led = {frames[5], irq, ddr_ready, hpd_s[1], stable, !(&unused), slot_rst, !(&sclk_quiet)};
    assign led_d2 = !buf_off;

    // J2: the slot's handshake (slot.v's dbg), then the rest. Pins in card.xdc and card_pins.csv.
    //   0  a cycle for the card is under way        8   the card pulls nEXP_IRQ3
    //   1  nEXP_ACK is low, but for AS              9   a frame is over (vblank_start)
    //   2  the data drivers are on                  10  a new line (LINE has changed)
    //   3  a read is asked of the card              11  the DDR3 is ready
    //   4  a write goes to the card                 12  the mainboard holds the card in reset
    //   5  the card's memory answers a read         13  EBUS_CPU_CLK, a clock late
    //   6  a write waits for room in the queue      14  the picture's vertical sync
    //   7  a read is under way in the card          15  BUF_EN*
    assign dbg = {buf_off, vsync, sclk_s[1], slot_rst, ddr_ready, line_new, vblank_start, irq, slot_dbg};

endmodule
