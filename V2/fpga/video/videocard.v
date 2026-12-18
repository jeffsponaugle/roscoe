// videocard.v - the video card's logic: its memory, its registers and its picture
//
// Revision 2, 18 Dec 2026. Checked in simulation by tb_videocard.sv, tb_blit.sv, tb_pointer.sv and tb_gfx_test.sv;
// not yet run on hardware.
//   Revision 2: the blitter (blitter.v) and the mouse pointer (pointer.v), docs/VideoAccel.md. The picture comes out
//   a pixel clock later than it did, eight clocks after video_timing.v's.
//   Revision 1, 17 Dec 2026.
//
// It joins the registers (cardregs.v), graphics memory (gfxmem.v), the blitter, the graphics modes (gfxmode.v), text
// (textmode.v), the pointer and the timing (video_timing.v). Around it go the slot's logic, the pixel clock
// (pixclk.v), AMD's DDR3 controller and the HDMI library.
//
// The memory port, by address bits 23-2 (docs/VideoCard.md 11.1):
//   0x000000-0xDFFFFF   graphics memory, in the DDR3
//   0xE00000-0xE1FFFF   text             \
//   0xE20000-0xE27FFF   fonts            | textmode.v
//   0xE40000-0xE40FFF   the status line  /
//   0xE30000-0xE303FF   the palette
//   0xE50000-0xE500FF   the blitter's registers
//   0xE50100-0xE501FF   the pointer's registers
//   0xE60000-0xE607FF   the pointer's image
//   the rest            reads 0 and ignores writes
//
// There's one access at a time:
//   mem_wr   goes high for one clock to write, and only while mem_room is high. The write is done at once.
//   mem_rd   goes high for one clock to read. Nothing else may come before mem_valid, which has the answer
//            with it: after one clock at best for graphics memory, and always after two for all the rest.

`timescale 1ns / 1ps

module videocard #(
    parameter         TEXT_FILE    = "",        // what the memories hold at power-up (vram32.v)
    parameter         STATUS_FILE  = "",
    parameter         FONT_FILE    = "",
    parameter         PALETTE_FILE = "",
    parameter         PTR_IMAGE_FILE  = "",
    parameter         PTR_COLOUR_FILE = "",
    parameter integer URGENT       = 1000       // when a line fetch goes before everything else, in 10 ns
) (
    // ---- On clk, the DDR3 controller's clock ---------------------------------------------------------------
    input  wire         clk,                    // 100 MHz
    input  wire         rst,                    // stops what's under way
    input  wire         ddr_ready,
    // the 68030's way to the memory
    input  wire         mem_rd,
    input  wire         mem_wr,
    input  wire [23:2]  mem_addr,
    input  wire [3:0]   mem_be,                 // for a write, one per byte; 3 is bits 31-24, the lowest address
    input  wire [31:0]  mem_wdata,
    output wire         mem_room,
    output wire         mem_valid,
    output wire [31:0]  mem_rdata,
    // the 68030's way to the registers
    input  wire         reg_rst,                // puts them back as after power-up, the blitter's and pointer's too
    input  wire         reg_we,
    input  wire         reg_re,
    input  wire [7:0]   reg_addr,
    input  wire [7:0]   reg_wdata,
    output wire [7:0]   reg_rdata,              // a clock after reg_addr
    // for STATUS, and what others need from the registers
    input  wire         pix_stable,
    input  wire         display,
    output wire [1:0]   res,                    // for pixclk.v
    output wire         vblank_start,           // high for one clock when a frame is over
    output wire         line_late,              // high for one clock
    output wire         blit_done,              // high for one clock when a blit that asked for an interrupt is over
    // the DDR3 controller
    output wire         app_en,
    output wire [2:0]   app_cmd,
    output wire [27:0]  app_addr,
    input  wire         app_rdy,
    output wire         app_wdf_wren,
    output wire [127:0] app_wdf_data,
    output wire [15:0]  app_wdf_mask,
    input  wire         app_wdf_rdy,
    input  wire         app_rd_data_valid,
    input  wire [127:0] app_rd_data,

    // ---- On clk_pix ---------------------------------------------------------------------------------------------
    input  wire         clk_pix,
    input  wire         rst_pix,
    input  wire [1:0]   res_pix,                // the resolution clk_pix is for
    output wire [7:0]   red,
    output wire [7:0]   green,
    output wire [7:0]   blue,
    output wire         de,
    output wire         hsync,
    output wire         vsync
);

    // ---- Which memory -----------------------------------------------------------------------------------------
    wire to_ddr = mem_addr[23:21] != 3'b111;
    wire to_txt = mem_addr[23:19] == 5'b11100;  // with the palette and the blitter's and pointer's places, which
    wire to_pal = mem_addr[23:10] == 14'h38C0;  // textmode.v reads as 0
    wire to_blt = mem_addr[23:8]  == 16'hE500;
    wire to_ptr = mem_addr[23:8]  == 16'hE501;
    wire to_img = mem_addr[23:11] == 13'h1CC0;
    wire gfx_room, gfx_valid;
    wire [31:0] gfx_rdata, txt_rdata, pal_rdata, blt_rdata, ptr_rdata, img_rdata;
    assign mem_room = gfx_room || !to_ddr;

    reg  [1:0]  other  = 2'b00;                 // a read of anything but graphics memory is on its way
    reg  [1:0]  is_txt = 2'b00;
    reg         is_pal = 1'b0, is_blt = 1'b0, is_ptr = 1'b0, is_img = 1'b0;
    reg  [31:0] one_q  = 32'd0;                 // what answers after one clock, a clock later
    always @(posedge clk) begin
        other  <= rst ? 2'b00 : {other[0], mem_rd && !to_ddr};
        is_txt <= {is_txt[0], to_txt};          // textmode.v answers after two clocks,
        is_pal <= to_pal;                       // and the rest after one
        is_blt <= to_blt;
        is_ptr <= to_ptr;
        is_img <= to_img;
        one_q  <= (is_pal ? pal_rdata : 32'd0) | (is_blt ? blt_rdata : 32'd0) |
                  (is_ptr ? ptr_rdata : 32'd0) | (is_img ? img_rdata : 32'd0);
    end
    assign mem_valid = gfx_valid || other[1];
    assign mem_rdata = gfx_valid ? gfx_rdata : ((is_txt[1] ? txt_rdata : 32'd0) | one_q);

    // ---- The end of a frame, and whether the screen is in the vertical blank, on clk --------------------------------
    wire vblank_pix, de_text;                   // from textmode.v, on clk_pix
    reg  frame_over   = 1'b0;                   // turns over when a frame's last pixel is out
    reg  in_blank_pix = 1'b1;
    always @(posedge clk_pix) begin
        if (vblank_pix)            frame_over   <= !frame_over;
        if (rst_pix || vblank_pix) in_blank_pix <= 1'b1;
        else if (de_text)          in_blank_pix <= 1'b0;
    end
    (* ASYNC_REG = "TRUE" *) reg [1:0] over_s = 2'b00, blank_s = 2'b11;
    reg  over_was = 1'b0;
    always @(posedge clk) begin
        over_s   <= {over_s[0], frame_over};
        blank_s  <= {blank_s[0], in_blank_pix};
        over_was <= over_s[1];
    end
    assign vblank_start = over_s[1] != over_was;

    // ---- The registers --------------------------------------------------------------------------------------------
    wire        writes_done;
    wire [15:0] fetch_time, wait_time;
    wire        graphics, deep, blank;
    wire [23:4] start;
    wire [15:4] pitch;
    wire [7:0]  border, t_cols, t_rows, t_left, t_top, t_first, cur_shape, cur_row, cur_col, t_height, sl_rows;
    cardregs u_regs (
        .clk(clk), .rst(reg_rst), .we(reg_we), .re(reg_re), .addr(reg_addr), .wdata(reg_wdata), .rdata(reg_rdata),
        .res(res),
        .ddr_ready(ddr_ready), .pix_stable(pix_stable), .in_vblank(blank_s[1]), .writes_done(writes_done),
        .display(display), .line_late(line_late), .fetch_time(fetch_time), .wait_time(wait_time),
        .clk_pix(clk_pix), .rst_pix(rst_pix), .vblank(vblank_pix),
        .graphics(graphics), .deep(deep), .blank(blank), .start(start), .pitch(pitch),
        .border(border), .t_cols(t_cols), .t_rows(t_rows), .t_left(t_left), .t_top(t_top), .t_first(t_first),
        .cur_shape(cur_shape), .cur_row(cur_row), .cur_col(cur_col), .t_height(t_height), .sl_rows(sl_rows)
    );

    // ---- Graphics memory, and the blitter ------------------------------------------------------------------------------
    wire         line_req, line_buf;
    wire [23:4]  line_addr;
    wire [7:0]   line_len, buf_addr;
    wire [127:0] buf_data;
    wire         b_rd_req, b_rd_take, b_rd_valid, b_wr_req, b_wr_take;
    wire [23:4]  b_rd_addr, b_wr_addr;
    wire [9:0]   b_rd_tag, b_rd_vtag;
    wire [127:0] b_wr_data;
    wire [15:0]  b_wr_mask;
    gfxmem #(.URGENT(URGENT)) u_mem (
        .clk(clk), .rst(rst), .ready(ddr_ready),
        .rd(mem_rd && to_ddr), .wr(mem_wr && to_ddr), .addr(mem_addr), .be(mem_be), .wdata(mem_wdata),
        .room(gfx_room), .valid(gfx_valid), .rdata(gfx_rdata), .writes_done(writes_done), .wait_time(wait_time),
        .b_rd_req(b_rd_req), .b_rd_addr(b_rd_addr), .b_rd_tag(b_rd_tag), .b_rd_take(b_rd_take),
        .b_rd_valid(b_rd_valid), .b_rd_vtag(b_rd_vtag),
        .b_wr_req(b_wr_req), .b_wr_addr(b_wr_addr), .b_wr_data(b_wr_data), .b_wr_mask(b_wr_mask), .b_wr_take(b_wr_take),
        .clk_pix(clk_pix), .line_req(line_req), .line_addr(line_addr), .line_len(line_len), .line_buf(line_buf),
        .buf_addr(buf_addr), .buf_data(buf_data), .line_late(line_late), .fetch_time(fetch_time),
        .app_en(app_en), .app_cmd(app_cmd), .app_addr(app_addr), .app_rdy(app_rdy),
        .app_wdf_wren(app_wdf_wren), .app_wdf_data(app_wdf_data), .app_wdf_mask(app_wdf_mask),
        .app_wdf_rdy(app_wdf_rdy), .app_rd_data_valid(app_rd_data_valid), .app_rd_data(app_rd_data)
    );

    blitter u_blit (
        .clk(clk), .rst(rst), .soft_rst(reg_rst),
        .reg_we(mem_wr && to_blt), .reg_addr(mem_addr[7:2]), .reg_be(mem_be), .reg_wdata(mem_wdata),
        .reg_rdata(blt_rdata), .done_irq(blit_done), .busy(), .writes_done(writes_done),
        .rd_req(b_rd_req), .rd_addr(b_rd_addr), .rd_tag(b_rd_tag), .rd_take(b_rd_take),
        .rd_valid(b_rd_valid), .rd_vtag(b_rd_vtag), .rd_data(app_rd_data),
        .wr_req(b_wr_req), .wr_addr(b_wr_addr), .wr_data(b_wr_data), .wr_mask(b_wr_mask), .wr_take(b_wr_take)
    );

    // ---- The picture -----------------------------------------------------------------------------------------------------
    wire [10:0] x;
    wire [9:0]  y;
    wire        de_t, hsync_t, vsync_t, vblank_t;
    video_timing u_timing (
        .clk_pix(clk_pix), .rst_pix(rst_pix), .res(res_pix), .x(x), .y(y),
        .de(de_t), .hsync(hsync_t), .vsync(vsync_t), .vblank(vblank_t)
    );

    wire [7:0] red_text, green_text, blue_text;
    wire       hsync_text, vsync_text;
    textmode #(.TEXT_FILE(TEXT_FILE), .STATUS_FILE(STATUS_FILE), .FONT_FILE(FONT_FILE)) u_text (
        .clk(clk), .addr(mem_addr[18:2]), .we(mem_wr && to_txt ? mem_be : 4'd0), .wdata(mem_wdata),
        .rdata(txt_rdata),
        .clk_pix(clk_pix), .rst_pix(rst_pix), .x(x), .de(de_t), .hsync(hsync_t), .vsync(vsync_t), .vblank(vblank_t),
        .blank(blank), .border(border), .t_cols(t_cols), .t_rows(t_rows), .t_left(t_left), .t_top(t_top),
        .t_first(t_first), .t_height(t_height), .sl_rows(sl_rows), .cur_shape(cur_shape), .cur_row(cur_row),
        .cur_col(cur_col),
        .red(red_text), .green(green_text), .blue(blue_text), .de_out(de_text), .hsync_out(hsync_text),
        .vsync_out(vsync_text), .vblank_out(vblank_pix)
    );

    wire [7:0] red_g, green_g, blue_g;          // seven clocks after video_timing.v's
    wire       de_g, hsync_g, vsync_g;
    gfxmode #(.PALETTE_FILE(PALETTE_FILE)) u_gfx (
        .clk(clk), .pal_addr(mem_addr[9:2]), .pal_we(mem_wr && to_pal ? mem_be : 4'd0), .pal_wdata(mem_wdata),
        .pal_rdata(pal_rdata),
        .clk_pix(clk_pix), .rst_pix(rst_pix), .res(res_pix), .x(x), .y(y),
        .graphics(graphics), .deep(deep), .blank(blank), .start(start), .pitch(pitch),
        .line_req(line_req), .line_addr(line_addr), .line_len(line_len), .line_buf(line_buf),
        .buf_addr(buf_addr), .buf_data(buf_data),
        .text_red(red_text), .text_green(green_text), .text_blue(blue_text), .text_de(de_text),
        .text_hsync(hsync_text), .text_vsync(vsync_text),
        .red(red_g), .green(green_g), .blue(blue_g), .de_out(de_g), .hsync_out(hsync_g), .vsync_out(vsync_g)
    );

    pointer #(.IMAGE_FILE(PTR_IMAGE_FILE), .COLOUR_FILE(PTR_COLOUR_FILE)) u_ptr (
        .clk(clk), .rst(reg_rst), .reg_we(mem_wr && to_ptr), .img_we(mem_wr && to_img), .addr(mem_addr[10:2]),
        .be(mem_be), .wdata(mem_wdata), .reg_rdata(ptr_rdata), .img_rdata(img_rdata),
        .clk_pix(clk_pix), .rst_pix(rst_pix), .vblank(vblank_pix), .x(x), .y(y), .de_t(de_t),
        .red_in(red_g), .green_in(green_g), .blue_in(blue_g), .de_in(de_g), .hsync_in(hsync_g), .vsync_in(vsync_g),
        .red(red), .green(green), .blue(blue), .de_out(de), .hsync_out(hsync), .vsync_out(vsync)
    );

endmodule
