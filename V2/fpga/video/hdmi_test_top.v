// hdmi_test_top.v - phase 1 of the video card: a test picture on HDMI, with only a Pt and an Hd on the bench
//
// Revision 1, 17 Dec 2026. For an Alchitry Pt V2 with an Hd V2 on top, powered over USB. Checked in simulation
// by tb_hdmi_test.sv; not yet run on hardware. docs/VideoCard.md 15.1 says how to use it.
//
// The picture (testcard.v) comes out of the Hd's port 1, in three resolutions:
//   * left alone, it goes to the next resolution every 10.7 seconds;
//   * the Pt's button goes to the next one, and then it stays there;
//   * over USB serial (115200 baud, 8N1), 1, 2 and 3 pick a resolution, and a lets it go round again. It echoes
//     what it gets.
//
// LEDs, in a row beside the Pt's button (0 is the farthest from it, 7 the nearest):
//   0, 1, 2   the resolution: 640 x 480, 800 x 600, 1024 x 768
//   3         the pixel clock is running
//   4         a display is plugged in (its hot-plug signal is high)
//   5         it's going round by itself
//   6         the button is down
//   7         blinks about once a second, by counting frames
//
//   pixclk.v         the pixel clock, which changes with the resolution
//   video_timing.v   syncs, and which pixel is due
//   testcard.v       the picture
//   uart_rx.v        the serial port
//   dvi_generator and tmds_out, with three files they need: Project F's library (MIT licence), used as it is
//                    from fpga/projectf

`timescale 1ns / 1ps

module hdmi_test_top #(
    parameter integer ROUND_BITS    = 30,       // 2^30 clocks of 10 ns: 10.7 s in each resolution
    parameter integer DEBOUNCE_BITS = 20,       // 2^20 clocks: 10.5 ms
    parameter integer CLKS_PER_BIT  = 868       // 115,200 baud
) (
    input  wire       clk100,                   // the Pt's oscillator
    input  wire       btn_n,                    // the Pt's button, low while it's pressed
    output wire [7:0] led,
    input  wire       usb_rx,                   // serial, from the PC
    output wire       usb_tx,
    input  wire       hdmi1_hpd,                // hot plug, through the Hd (its jumper SJ2)
    output wire       hdmi1_clk_p,
    output wire       hdmi1_clk_n,
    output wire [2:0] hdmi1_d_p,                // 0 blue and syncs, 1 green, 2 red
    output wire [2:0] hdmi1_d_n
);

    wire clk;
    BUFG u_bufg_clk (.I(clk100), .O(clk));

    // ---- Inputs --------------------------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) reg [1:0] btn_s = 2'b11;
    (* ASYNC_REG = "TRUE" *) reg [1:0] hpd_s = 2'b00;
    reg                     btn   = 1'b1;       // the button's level, once it has been steady for 10 ms
    reg [DEBOUNCE_BITS-1:0] btn_t = {DEBOUNCE_BITS{1'b0}};
    reg                     press = 1'b0;
    always @(posedge clk) begin
        btn_s <= {btn_s[0], btn_n};
        hpd_s <= {hpd_s[0], hdmi1_hpd};
        press <= 1'b0;
        if (btn_s[1] == btn) begin
            btn_t <= {DEBOUNCE_BITS{1'b0}};
        end else begin
            btn_t <= btn_t + 1'b1;
            if (&btn_t) begin
                btn   <= btn_s[1];
                press <= btn;                   // it was up, so now it's down
            end
        end
    end

    wire [7:0] key;
    wire       key_valid;
    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_uart_rx (.clk(clk), .rx(usb_rx), .data(key), .valid(key_valid));
    assign usb_tx = usb_rx;

    // ---- Which resolution ------------------------------------------------------------------------------
    reg  [1:0]            res     = 2'd0;
    reg                   round   = 1'b1;       // going round by itself
    reg  [ROUND_BITS-1:0] round_t = {ROUND_BITS{1'b0}};
    wire [1:0]            next    = (res == 2'd2) ? 2'd0 : res + 2'd1;
    always @(posedge clk) begin
        round_t <= round_t + 1'b1;
        if (round && &round_t) res <= next;
        if (press) begin
            res   <= next;
            round <= 1'b0;
        end
        if (key_valid) begin
            case (key)
                "1":      begin res <= 2'd0; round <= 1'b0; end
                "2":      begin res <= 2'd1; round <= 1'b0; end
                "3":      begin res <= 2'd2; round <= 1'b0; end
                "a", "A": begin round <= 1'b1; round_t <= {ROUND_BITS{1'b0}}; end
                default:  ;
            endcase
        end
    end

    // ---- Clocks, timing, picture -------------------------------------------------------------------------
    wire [1:0]  res_now, res_pix;
    wire        stable, clk_pix, clk_5x, rst_pix;
    pixclk u_pixclk (
        .clk100(clk), .res(res), .res_now(res_now), .stable(stable),
        .clk_pix(clk_pix), .clk_5x(clk_5x), .rst_pix(rst_pix), .res_pix(res_pix)
    );

    wire [10:0] x;
    wire [9:0]  y;
    wire        de, hsync, vsync, vblank;
    video_timing u_timing (
        .clk_pix(clk_pix), .rst_pix(rst_pix), .res(res_pix),
        .x(x), .y(y), .de(de), .hsync(hsync), .vsync(vsync), .vblank(vblank)
    );

    wire [7:0] red, green, blue;
    wire       pic_de, pic_hsync, pic_vsync;
    testcard u_testcard (
        .clk_pix(clk_pix), .rst_pix(rst_pix), .res(res_pix),
        .x(x), .y(y), .de(de), .hsync(hsync), .vsync(vsync), .vblank(vblank),
        .red(red), .green(green), .blue(blue), .de_out(pic_de), .hsync_out(pic_hsync), .vsync_out(pic_vsync)
    );

    reg [5:0] frames = 6'd0;
    always @(posedge clk_pix) begin
        if (rst_pix)     frames <= 6'd0;
        else if (vblank) frames <= frames + 6'd1;
    end

    // ---- HDMI: Project F's encoders, serialisers and output buffers --------------------------------------
    wire [2:0] tmds_d;
    wire       tmds_clk;
    dvi_generator u_dvi (
        .clk_pix(clk_pix), .clk_pix_5x(clk_5x), .rst_pix(rst_pix), .de(pic_de),
        .data_in_ch0(blue), .data_in_ch1(green), .data_in_ch2(red),
        .ctrl_in_ch0({pic_vsync, pic_hsync}), .ctrl_in_ch1(2'b00), .ctrl_in_ch2(2'b00),
        .tmds_ch0_serial(tmds_d[0]), .tmds_ch1_serial(tmds_d[1]), .tmds_ch2_serial(tmds_d[2]),
        .tmds_clk_serial(tmds_clk)
    );
    tmds_out u_out_d0  (.tmds(tmds_d[0]), .pin_p(hdmi1_d_p[0]), .pin_n(hdmi1_d_n[0]));
    tmds_out u_out_d1  (.tmds(tmds_d[1]), .pin_p(hdmi1_d_p[1]), .pin_n(hdmi1_d_n[1]));
    tmds_out u_out_d2  (.tmds(tmds_d[2]), .pin_p(hdmi1_d_p[2]), .pin_n(hdmi1_d_n[2]));
    tmds_out u_out_clk (.tmds(tmds_clk),  .pin_p(hdmi1_clk_p),  .pin_n(hdmi1_clk_n));

    // ---- LEDs --------------------------------------------------------------------------------------------
    assign led = {frames[5], !btn, round, hpd_s[1], stable,
                  res_now == 2'd2, res_now == 2'd1, res_now == 2'd0};

endmodule
