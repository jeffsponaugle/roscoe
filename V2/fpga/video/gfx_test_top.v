// gfx_test_top.v - phase 3 of the video card: DDR3 and graphics on HDMI, with only a Pt and an Hd on the bench
//
// Revision 2, 18 Dec 2026. For an Alchitry Pt V2 with an Hd V2 on top, powered over USB. Checked in simulation
// by tb_gfx_test.sv, tb_gfx_hdmi.sv and tb_ddr3.sv; not yet run on hardware. docs/VideoCard.md 15.3 says how to
// use it.
//   Revision 2: the blitter and the mouse pointer (docs/VideoAccel.md). The memory test uses the blitter in half
//   of its rounds, and the key p shows a pointer that bounces about the screen.
//   Revision 1, 17 Dec 2026.
//
// The card's own logic is videocard.v and everything in it, with AMD's DDR3 controller. Logic beside it plays the
// 68030, as fast as the slot allows. It shows a report in text mode and test pictures in all six graphics modes,
// and all the while it tests the DDR3, measures the longest times and counts late lines. The Pt's button goes to
// the next screen. The keys and the PC's commands are in player_serial.v's header.
//
// LEDs, in a row beside the Pt's button (0 is the farthest from it, 7 the nearest), as in phases 1 and 2:
//   0, 1, 2   the resolution: 640 x 480, 800 x 600, 1024 x 768
//   3         the pixel clock is running
//   4         a display is plugged in (its hot-plug signal is high)
//   5         the DDR3 is ready
//   6         something went wrong: the memory test found an error, or a line came late
//   7         blinks about once a second, by counting frames
//
//   videocard.v         the card: cardregs.v, gfxmem.v, blitter.v, gfxmode.v, textmode.v, pointer.v,
//                       video_timing.v and vram32.v
//   ddr3_pt             AMD's controller for the Pt's DDR3. Vivado makes it from ddr3_pt.prj (check-video.ps1).
//   player_main.v       the 68030's main program: the screens, the pictures (picture.v) and the memory test
//   player_report.v     what it does at each vertical blank: measuring, scrolling and the report's numbers
//   player_serial.v     the keys and the PC's commands (uart_rx.v, uart_tx.v)
//   player_bus.v        the bus all three share
//   pixclk.v            the pixel clock, and Project F's library: as in phase 1
//
// The pins and clocks are in hdmi_test.xdc, gfx_test.xdc and the controller's own file. gen-text-data.ps1 and
// gen-gfx-data.ps1 make the .hex files.

`timescale 1ns / 1ps

module gfx_test_top #(
    parameter integer DEBOUNCE_BITS = 20,           // 2^20 clocks of 10 ns: 10.5 ms
    parameter integer CLKS_PER_BIT  = 50,           // 2,000,000 baud
    parameter integer SECOND        = 100_000_000,
    parameter integer PACE          = 31,           // these two are player_bus.v's
    parameter integer GAP           = 25,
    parameter integer CHUNK_BITS    = 19,           // and these two are player_main.v's
    parameter integer BLITS         = 1
) (
    input  wire        clk100,                  // the Pt's oscillator
    input  wire        btn_n,                   // the Pt's button, low while it's pressed
    output wire [7:0]  led,
    input  wire        usb_rx,                  // serial, from the PC
    output wire        usb_tx,
    input  wire        hdmi1_hpd,               // hot plug, through the Hd (its jumper SJ2)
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
    output wire [0:0]  ddr3_odt
);

    // ---- Clocks ------------------------------------------------------------------------------------------
    // The oscillator feeds pixclk.v, the DDR3 controller's own PLL, and one for the 200 MHz that its input
    // delays need. clk is the controller's: 100 MHz too, and everything but the picture runs on it.
    wire clk_osc, clk_200, pll_fb, pll_200, pll_locked;
    wire clk, rst;
    BUFG u_bufg_osc (.I(clk100), .O(clk_osc));
    PLLE2_BASE #(.CLKIN1_PERIOD(10.0), .DIVCLK_DIVIDE(1), .CLKFBOUT_MULT(10), .CLKOUT0_DIVIDE(5)) u_pll (
        .CLKIN1(clk_osc), .CLKFBIN(pll_fb), .CLKFBOUT(pll_fb), .CLKOUT0(pll_200),
        .CLKOUT1(), .CLKOUT2(), .CLKOUT3(), .CLKOUT4(), .CLKOUT5(),
        .LOCKED(pll_locked), .PWRDWN(1'b0), .RST(1'b0)
    );
    BUFG u_bufg_200 (.I(pll_200), .O(clk_200));

    // ---- What comes from the other clocks, on clk -------------------------------------------------------------
    wire [1:0] res, res_now, res_pix;
    wire       stable, clk_pix, clk_5x, rst_pix;
    reg        timed = 1'b0;
    (* ASYNC_REG = "TRUE" *) reg [1:0] btn_s = 2'b11, hpd_s = 2'b00, stable_s = 2'b00, timed_s = 2'b00;
    always @(posedge clk) begin
        btn_s    <= {btn_s[0], btn_n};
        hpd_s    <= {hpd_s[0], hdmi1_hpd};
        stable_s <= {stable_s[0], stable};
        timed_s  <= {timed_s[0], timed};
    end
    reg                     btn   = 1'b1;           // the button's level, once it has been steady for 10 ms
    reg [DEBOUNCE_BITS-1:0] btn_t = {DEBOUNCE_BITS{1'b0}};
    reg                     press = 1'b0;
    always @(posedge clk) begin
        press <= 1'b0;
        if (btn_s[1] == btn) begin
            btn_t <= {DEBOUNCE_BITS{1'b0}};
        end else begin
            btn_t <= btn_t + 1'b1;
            if (&btn_t) begin
                btn   <= btn_s[1];
                press <= btn;                       // it was up, so now it's down
            end
        end
    end

    // ---- The DDR3 controller ------------------------------------------------------------------------------------
    wire         ddr_ready, app_en, app_rdy, app_wdf_wren, app_wdf_rdy, app_rd_data_valid;
    wire [2:0]   app_cmd;
    wire [27:0]  app_addr;
    wire [127:0] app_wdf_data, app_rd_data;
    wire [15:0]  app_wdf_mask;
    wire [11:0]  temperature;
    ddr3_pt u_ddr3 (
        .ddr3_dq(ddr3_dq), .ddr3_dqs_p(ddr3_dqs_p), .ddr3_dqs_n(ddr3_dqs_n), .ddr3_addr(ddr3_addr), .ddr3_ba(ddr3_ba),
        .ddr3_ras_n(ddr3_ras_n), .ddr3_cas_n(ddr3_cas_n), .ddr3_we_n(ddr3_we_n), .ddr3_reset_n(ddr3_reset_n),
        .ddr3_ck_p(ddr3_ck_p), .ddr3_ck_n(ddr3_ck_n), .ddr3_cke(ddr3_cke), .ddr3_cs_n(ddr3_cs_n), .ddr3_dm(ddr3_dm),
        .ddr3_odt(ddr3_odt),
        .sys_clk_i(clk_osc), .clk_ref_i(clk_200), .sys_rst(!pll_locked),
        .ui_clk(clk), .ui_clk_sync_rst(rst), .init_calib_complete(ddr_ready), .device_temp(temperature),
        .app_addr(app_addr), .app_cmd(app_cmd), .app_en(app_en), .app_rdy(app_rdy),
        .app_wdf_data(app_wdf_data), .app_wdf_end(app_wdf_wren), .app_wdf_mask(app_wdf_mask),
        .app_wdf_wren(app_wdf_wren), .app_wdf_rdy(app_wdf_rdy),
        .app_rd_data(app_rd_data), .app_rd_data_end(), .app_rd_data_valid(app_rd_data_valid),
        .app_sr_req(1'b0), .app_ref_req(1'b0), .app_zq_req(1'b0), .app_sr_active(), .app_ref_ack(), .app_zq_ack()
    );

    // how long it takes to start, in microseconds from the moment the FPGA has loaded
    (* ASYNC_REG = "TRUE" *) reg [1:0] ready_s = 2'b00;
    reg [6:0]  us_t     = 7'd0;
    reg [23:0] ready_us = 24'd0;
    always @(posedge clk_osc) begin
        ready_s <= {ready_s[0], ddr_ready};
        us_t    <= (us_t == 7'd99) ? 7'd0 : us_t + 7'd1;
        if (ready_s[1])                     timed    <= 1'b1;
        else if (!timed && us_t == 7'd99)   ready_us <= ready_us + 24'd1;
    end

    // ---- The card ---------------------------------------------------------------------------------------------------
    wire        mem_rd, mem_wr, mem_room, mem_valid, reg_we, reg_re, vblank_start;
    wire [23:2] mem_addr;
    wire [3:0]  mem_be;
    wire [31:0] mem_wdata, mem_rdata;
    wire [7:0]  reg_addr, reg_wdata, reg_rdata;
    wire [7:0]  red, green, blue;
    wire        de, hsync, vsync;
    videocard #(.TEXT_FILE("gfx_page.hex"), .FONT_FILE("text_font.hex"), .PALETTE_FILE("palette.hex"),
                .PTR_IMAGE_FILE("pointer_image.hex"), .PTR_COLOUR_FILE("pointer_colours.hex")) u_card (
        .clk(clk), .rst(rst), .ddr_ready(ddr_ready),
        .mem_rd(mem_rd), .mem_wr(mem_wr), .mem_addr(mem_addr), .mem_be(mem_be), .mem_wdata(mem_wdata),
        .mem_room(mem_room), .mem_valid(mem_valid), .mem_rdata(mem_rdata),
        .reg_rst(1'b0), .reg_we(reg_we), .reg_re(reg_re), .reg_addr(reg_addr), .reg_wdata(reg_wdata),
        .reg_rdata(reg_rdata),
        .pix_stable(stable_s[1]), .display(hpd_s[1]), .res(res), .vblank_start(vblank_start), .line_late(),
        .blit_done(),
        .app_en(app_en), .app_cmd(app_cmd), .app_addr(app_addr), .app_rdy(app_rdy), .app_wdf_wren(app_wdf_wren),
        .app_wdf_data(app_wdf_data), .app_wdf_mask(app_wdf_mask), .app_wdf_rdy(app_wdf_rdy),
        .app_rd_data_valid(app_rd_data_valid), .app_rd_data(app_rd_data),
        .clk_pix(clk_pix), .rst_pix(rst_pix), .res_pix(res_pix),
        .red(red), .green(green), .blue(blue), .de(de), .hsync(hsync), .vsync(vsync)
    );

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

    // ---- The 68030's part ----------------------------------------------------------------------------------------------
    wire        pick, scroll, clear, plant, pointer, hold, writing, shown, deep, any_late, blitting;
    wire [2:0]  pick_screen, screen;
    wire [1:0]  screen_res;
    wire [31:0] rounds, wrong, bad_read, bad_want;
    wire [23:0] bad_addr;
    wire [2:0]  go, regs, write, done;              // 0 the report, 1 the serial port, 2 the main program
    wire [71:0] addr;
    wire [11:0] be;
    wire [95:0] wdata;
    wire [31:0] rdata;
    player_bus #(.PACE(PACE), .GAP(GAP)) u_bus (
        .clk(clk), .rst(rst), .go(go), .regs(regs), .write(write), .addr(addr), .be(be), .wdata(wdata), .done(done),
        .rdata(rdata),
        .mem_rd(mem_rd), .mem_wr(mem_wr), .mem_addr(mem_addr), .mem_be(mem_be), .mem_wdata(mem_wdata),
        .mem_room(mem_room), .mem_valid(mem_valid), .mem_rdata(mem_rdata),
        .reg_we(reg_we), .reg_re(reg_re), .reg_addr(reg_addr), .reg_wdata(reg_wdata), .reg_rdata(reg_rdata)
    );
    player_report #(.SECOND(SECOND)) u_report (
        .clk(clk), .rst(rst), .vblank_start(vblank_start), .shown(shown), .screen(screen), .res(screen_res),
        .scroll(scroll), .pointer(pointer), .clear(clear), .hold(hold), .writing(writing), .timed(timed_s[1]),
        .ready_us(ready_us),
        .temperature(temperature), .rounds(rounds), .wrong(wrong), .bad_addr(bad_addr), .bad_read(bad_read),
        .bad_want(bad_want), .any_late(any_late),
        .go(go[0]), .regs(regs[0]), .write(write[0]), .addr(addr[23:0]), .be(be[3:0]), .wdata(wdata[31:0]),
        .done(done[0]), .rdata(rdata[7:0])
    );
    player_serial #(.CLKS_PER_BIT(CLKS_PER_BIT), .TIMEOUT(SECOND)) u_serial (
        .clk(clk), .rst(rst), .rx(usb_rx), .tx(usb_tx), .pick(pick), .pick_screen(pick_screen), .scroll(scroll),
        .clear(clear), .plant(plant), .pointer(pointer), .shown(shown), .hold(hold), .writing(writing),
        .go(go[1]), .regs(regs[1]), .write(write[1]), .addr(addr[47:24]), .be(be[7:4]), .wdata(wdata[63:32]),
        .done(done[1]), .rdata(rdata)
    );
    player_main #(.CHUNK_BITS(CHUNK_BITS), .BLITS(BLITS)) u_main (
        .clk(clk), .rst(rst), .ddr_ready(ddr_ready), .step(press), .pick(pick), .pick_screen(pick_screen),
        .screen(screen), .shown(shown), .res(screen_res), .deep(deep), .clear(clear), .plant(plant),
        .blitting(blitting),
        .rounds(rounds), .wrong(wrong), .bad_addr(bad_addr), .bad_read(bad_read), .bad_want(bad_want),
        .go(go[2]), .regs(regs[2]), .write(write[2]), .addr(addr[71:48]), .be(be[11:8]), .wdata(wdata[95:64]),
        .done(done[2]), .rdata(rdata)
    );

    // ---- HDMI: Project F's encoders, serialisers and output buffers --------------------------------------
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

    // ---- LEDs --------------------------------------------------------------------------------------------
    reg [5:0] frames  = 6'd0;
    reg       trouble = 1'b0;
    always @(posedge clk) begin
        if (vblank_start) frames <= frames + 6'd1;
        trouble <= wrong != 32'd0 || any_late;
    end
    assign led = {frames[5], trouble, ddr_ready, hpd_s[1], stable,
                  res_now == 2'd2, res_now == 2'd1, res_now == 2'd0};

endmodule
