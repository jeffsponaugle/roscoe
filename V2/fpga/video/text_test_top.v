// text_test_top.v - phase 2 of the video card: the text engine on HDMI, with only a Pt and an Hd on the bench
//
// Revision 1, 17 Dec 2026. For an Alchitry Pt V2 with an Hd V2 on top, powered over USB. Checked in simulation
// by tb_text_test.sv and tb_text_hdmi.sv; not yet run on hardware. docs/VideoCard.md 15.2 says how to use it.
//
// The text engine and its registers are the card's own. text_console.v plays the 68030: the Pt's button steps
// through eight screens, and what you type over USB serial (115200 baud, 8N1) appears on the screen. Its
// header lists the screens and the commands. The serial port echoes what it gets.
//
// LEDs, in a row beside the Pt's button (0 is the farthest from it, 7 the nearest), as in phase 1:
//   0, 1, 2   the resolution: 640 x 480, 800 x 600, 1024 x 768
//   3         the pixel clock is running
//   4         a display is plugged in (its hot-plug signal is high)
//   5         the text is scrolling by itself
//   6         the button is down
//   7         blinks about once a second, by counting frames
//
//   textmode.v       the text engine: text, status line and font memories (vram32.v), and the drawing
//   vidregs.v        its registers
//   text_console.v   the 68030's part
//   pixclk.v, video_timing.v, uart_rx.v, and Project F's library: as in phase 1
//
// The pins and clocks are phase 1's too, in hdmi_test.xdc. gen-text-data.ps1 makes the two .hex files.

`timescale 1ns / 1ps

module text_test_top #(
    parameter integer DEBOUNCE_BITS = 20,           // 2^20 clocks of 10 ns: 10.5 ms
    parameter integer CLKS_PER_BIT  = 868,          // 115,200 baud
    parameter integer SECOND        = 100_000_000,  // these three are text_console.v's
    parameter integer SCROLL_BITS   = 23,
    parameter integer SHAPE_BITS    = 28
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

    // ---- The 68030's part ------------------------------------------------------------------------------
    wire        scrolling, card_rst, reg_we;
    wire [7:0]  reg_addr, reg_wdata;
    wire [3:0]  mem_we;
    wire [16:0] mem_addr;
    wire [31:0] mem_wdata, mem_rdata;
    text_console #(.SECOND(SECOND), .SCROLL_BITS(SCROLL_BITS), .SHAPE_BITS(SHAPE_BITS)) u_console (
        .clk(clk), .next(press), .key(key), .key_valid(key_valid), .scrolling(scrolling),
        .card_rst(card_rst), .reg_we(reg_we), .reg_addr(reg_addr), .reg_wdata(reg_wdata),
        .mem_we(mem_we), .mem_addr(mem_addr), .mem_wdata(mem_wdata), .mem_rdata(mem_rdata)
    );

    // ---- The card: clocks, timing, registers, text -------------------------------------------------------
    wire [1:0]  res, res_now, res_pix;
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

    wire       blank, pic_vblank;
    wire [7:0] border, t_cols, t_rows, t_left, t_top, t_first, t_height, sl_rows, cur_shape, cur_row, cur_col;
    vidregs u_regs (
        .clk(clk), .rst(card_rst), .we(reg_we), .addr(reg_addr), .wdata(reg_wdata), .rdata(), .res(res),
        .clk_pix(clk_pix), .rst_pix(rst_pix), .vblank(pic_vblank),
        .blank(blank), .border(border), .t_cols(t_cols), .t_rows(t_rows), .t_left(t_left), .t_top(t_top),
        .t_first(t_first), .cur_shape(cur_shape), .cur_row(cur_row), .cur_col(cur_col), .t_height(t_height),
        .sl_rows(sl_rows)
    );

    wire [7:0] red, green, blue;
    wire       pic_de, pic_hsync, pic_vsync;
    textmode #(.TEXT_FILE("text_page.hex"), .FONT_FILE("text_font.hex")) u_text (
        .clk(clk), .addr(mem_addr), .we(mem_we), .wdata(mem_wdata), .rdata(mem_rdata),
        .clk_pix(clk_pix), .rst_pix(rst_pix), .x(x), .de(de), .hsync(hsync), .vsync(vsync), .vblank(vblank),
        .blank(blank), .border(border), .t_cols(t_cols), .t_rows(t_rows), .t_left(t_left), .t_top(t_top),
        .t_first(t_first), .t_height(t_height), .sl_rows(sl_rows), .cur_shape(cur_shape), .cur_row(cur_row),
        .cur_col(cur_col),
        .red(red), .green(green), .blue(blue), .de_out(pic_de), .hsync_out(pic_hsync), .vsync_out(pic_vsync),
        .vblank_out(pic_vblank)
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
    assign led = {frames[5], !btn, scrolling, hpd_s[1], stable,
                  res_now == 2'd2, res_now == 2'd1, res_now == 2'd0};

endmodule
