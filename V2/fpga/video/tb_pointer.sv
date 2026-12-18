// tb_pointer.sv - phase 3: the mouse pointer (pointer.v), in videocard.v
//
// Revision 1, 18 Dec 2026. check-video.ps1 runs it (phase 3). docs/VideoAccel.md has the design.
//
// It has ddr3_standin.sv for the DDR3 controller. Every pixel that comes out is checked: it has to be gfxmode.v's
// picture from a clock before, with the pointer over it as a model of the pointer says. DE and the syncs have to be
// 8 clocks behind the timing.
//   * the pointer hidden, then shown; a whole frame of each
//   * a new image, written while it's hidden; then the pointer at places with part of it off each edge of the screen
//   * POS written in the middle of a frame, while the pointer is being drawn: that frame keeps the old place
//   * all 16 values of a pixel: see-through, 14 colours, inverted
//   * the 68030 reads POS, CTRL, a colour and the image back, and writes one byte of a colour
//   * over text at 640 x 480, and over graphics at 1024 x 768
//   * V4's reset: the pointer hides and goes to 0, 0 from the next frame; its colours and image stay
// To save time, after the first frames the lines far from the pointer are left out.

`timescale 1ns / 1ps

module tb_pointer;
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

    logic        mem_rd = 1'b0, mem_wr = 1'b0, reg_we = 1'b0, reg_rst = 1'b0;
    logic [23:2] mem_addr = '0;
    logic [3:0]  mem_be = '0;
    logic [31:0] mem_wdata = '0;
    logic [7:0]  reg_addr = '0, reg_wdata = '0;
    wire         mem_room, mem_valid;
    wire  [31:0] mem_rdata;
    logic        rst_pix = 1'b1;
    logic [1:0]  res_pix = 2'd0;
    wire  [7:0]  red, green, blue;
    wire         de, hsync, vsync;
    videocard #(.TEXT_FILE("text_page.hex"), .FONT_FILE("text_font.hex")) dut (
        .clk(clk), .rst(rst), .ddr_ready(ready), .mem_rd(mem_rd), .mem_wr(mem_wr), .mem_addr(mem_addr), .mem_be(mem_be),
        .mem_wdata(mem_wdata), .mem_room(mem_room), .mem_valid(mem_valid), .mem_rdata(mem_rdata),
        .reg_rst(reg_rst), .reg_we(reg_we), .reg_re(1'b0), .reg_addr(reg_addr), .reg_wdata(reg_wdata), .reg_rdata(),
        .pix_stable(1'b1), .display(1'b1), .res(), .vblank_start(), .line_late(), .blit_done(),
        .app_en(app_en), .app_cmd(app_cmd), .app_addr(app_addr), .app_rdy(app_rdy), .app_wdf_wren(app_wdf_wren),
        .app_wdf_data(app_wdf_data), .app_wdf_mask(app_wdf_mask), .app_wdf_rdy(app_wdf_rdy),
        .app_rd_data_valid(app_rd_data_valid), .app_rd_data(app_rd_data),
        .clk_pix(clk_pix), .rst_pix(rst_pix), .res_pix(res_pix), .red(red), .green(green), .blue(blue), .de(de),
        .hsync(hsync), .vsync(vsync));

    int errors = 0;
    function automatic void fail(input string what);
        errors++;
        if (errors <= 30) $display("FAIL at %0.3f us: %s", $realtime / 1000.0, what);
        if (errors == 30) begin
            $display("TB FAIL (tb_pointer): stopped after 30 errors");
            $finish;
        end
    endfunction

    // ---- The model of the pointer --------------------------------------------------------------------------------------
    bit [3:0]  img [0:63][0:63];                        // [row][column]
    bit [23:0] col [0:15];
    int        pend_x = 0, pend_y = 0, cur_x = 0, cur_y = 0;
    bit        pend_on = 0, cur_on = 0;
    int        hits [0:15];                             // pixels seen with each value, while the pointer was shown

    function automatic bit [3:0] value_at(input int x, input int y);
        int dx, dy;
        dx = x - cur_x;
        dy = y - cur_y;
        if (!cur_on || dx < 0 || dx > 63 || dy < 0 || dy > 63) return 4'd0;
        return img[dy][dx];
    endfunction

    // ---- Every pixel -------------------------------------------------------------------------------------------------------
    // td: the timing's outputs, 1 to 8 clocks ago. g_was: gfxmode.v's picture a clock ago.
    typedef struct packed { logic [10:0] x; logic [9:0] y; logic de, hs, vs; } td_t;
    td_t         td [0:7];
    logic [23:0] g_was;
    int          filled = 0, checked = 0, frames = 0;
    bit          check = 0;
    always @(negedge clk_pix) begin
        if (rst_pix) begin
            filled = 0;
        end else begin
            if (check && filled >= 8) begin
                logic [3:0]  v;
                logic [23:0] want;
                if ({de, hsync, vsync} !== {td[7].de, td[7].hs, td[7].vs})
                    fail($sformatf("DE or a sync isn't 8 clocks behind the timing, at %0d, %0d", td[7].x, td[7].y));
                v = td[7].de ? value_at(td[7].x, td[7].y) : 4'd0;
                want = (v == 4'd0) ? g_was : (v == 4'd15) ? ~g_was : col[v];
                if ({red, green, blue} !== want)
                    fail($sformatf("at %0d, %0d (pointer value %0d): %h, not %h", td[7].x, td[7].y, v, {red, green, blue}, want));
                if (td[7].de) begin
                    checked++;
                    if (cur_on) hits[v]++;
                end
            end
            for (int i = 7; i > 0; i--) td[i] = td[i - 1];
            td[0] = '{x: dut.u_timing.x, y: dut.u_timing.y, de: dut.u_timing.de, hs: dut.u_timing.hsync, vs: dut.u_timing.vsync};
            filled++;
        end
        g_was = {dut.red_g, dut.green_g, dut.blue_g};
    end
    // POS and CTRL act from the next frame: the model takes them a little after the vertical blank has started
    always @(posedge clk_pix) if (dut.vblank_pix === 1'b1) begin
        repeat (20) @(posedge clk_pix);
        cur_x = pend_x;  cur_y = pend_y;  cur_on = pend_on;
        frames++;
    end

    // ---- Leaving out lines far from the pointer -----------------------------------------------------------------------
    // Drawn: the first line, the pointer's lines and two more each side, and the last two lines.
    bit full = 1;
    always @(negedge clk_pix) if (!full && !rst_pix && dut.u_timing.h == 11'd20) begin
        int top, bottom, line;
        top    = dut.u_timing.v_start + ((cur_y > 2) ? cur_y - 2 : 0);
        bottom = dut.u_timing.v_start + cur_y + 66;
        line   = dut.u_timing.v;
        if (line == dut.u_timing.v_start + 1 && top > line + 1 && top < dut.u_timing.v_end - 2)
            dut.u_timing.v = top;
        else if (line > bottom && line < dut.u_timing.v_end - 2)
            dut.u_timing.v = dut.u_timing.v_end - 2;
        else if (line == dut.u_timing.v_sync + 2)
            dut.u_timing.v = dut.u_timing.v_start - 3;
    end

    // ---- The 68030 -------------------------------------------------------------------------------------------------------------
    int clocks = 0, pace = 38, last = 0;
    always @(posedge clk) clocks++;
    task automatic turn;
        while (clocks - last < pace) @(posedge clk);
        #0.5;
        last = clocks;
    endtask
    task automatic wr_reg(input logic [7:0] at, input logic [7:0] data);
        turn();
        reg_we = 1'b1;  reg_addr = at;  reg_wdata = data;
        @(posedge clk); #0.5;
        reg_we = 1'b0;
    endtask
    task automatic wr_mem(input int at, input logic [3:0] bytes, input logic [31:0] data);
        turn();
        mem_addr = at[23:2];
        #0.1;
        while (!mem_room) begin @(posedge clk); #0.5; end
        mem_wr = 1'b1;  mem_be = bytes;  mem_wdata = data;
        @(posedge clk); #0.5;
        mem_wr = 1'b0;  mem_addr = $urandom;  mem_wdata = $urandom;
    endtask
    task automatic rd_mem(input int at, output logic [31:0] data);
        int n;
        turn();
        mem_rd = 1'b1;  mem_addr = at[23:2];
        @(posedge clk); #0.5;
        mem_rd = 1'b0;  mem_addr = $urandom;
        n = 1;
        while (!mem_valid) begin @(posedge clk); #0.5; n++; end
        if (n != 2) fail($sformatf("a read of %h took %0d clocks, not 2", at, n));
        data = mem_rdata;
        @(posedge clk); #0.5;
        last = clocks;
    endtask

    localparam int PTR = 'hE50100, IMG = 'hE60000;
    task automatic set_pos(input int x, input int y);
        wr_mem(PTR, 4'hF, {y[15:0], x[15:0]});
        pend_x = x;  pend_y = y;
    endtask
    task automatic set_on(input bit on);
        wr_mem(PTR + 4, 4'hF, {31'd0, on});
        pend_on = on;
    endtask
    // The image and the colours act at once: these are for when no pointer is being drawn
    task automatic new_image(input int kind);           // 0: random; 1: blocks of each value in turn
        for (int r = 0; r < 64; r++) for (int c = 0; c < 64; c++)
            img[r][c] = (kind == 0) ? 4'($urandom_range(15)) : 4'((r / 4 + c / 16) % 16);
        for (int r = 0; r < 64; r++) for (int w = 0; w < 8; w++) begin
            logic [31:0] v;
            for (int p = 0; p < 8; p++) v[31 - 4 * p -: 4] = img[r][8 * w + p];
            wr_mem(IMG + 32 * r + 4 * w, 4'hF, v);
        end
    endtask
    task automatic new_colours;
        for (int i = 0; i < 16; i++) begin
            col[i] = $urandom;
            wr_mem(PTR + 'h40 + 4 * i, 4'hF, {8'($urandom_range(255)), col[i]});     // bits 31-24 aren't kept
        end
    endtask
    // waits for the next frame, and then for its line given, which must be one that's drawn
    task automatic to_line(input int line);
        int f;
        f = frames;
        while (frames == f) @(posedge clk_pix);
        while (!(dut.u_timing.de === 1'b1 && dut.u_timing.y == line)) @(posedge clk_pix);
    endtask
    task automatic resolution(input int r, input logic [7:0] mode);
        check = 0;
        wr_reg(8'h08, mode);
        rst_pix = 1'b1;
        #100;
        res_pix = r;
        half = (r == 1) ? 12.5 : (r == 2) ? 7.692 : 19.853;
        #700;
        @(posedge clk_pix); #1;
        rst_pix = 1'b0;
        to_line(0);
        to_line(0);                                     // the registers have been in for a frame
        check = 1;
    endtask
    task automatic screen_at_200000;                    // graphics from 0x200000, 2048 bytes a line
        wr_reg(8'h0D, 8'h20);  wr_reg(8'h0E, 8'h00);  wr_reg(8'h0F, 8'h00);
        wr_reg(8'h10, 8'h08);  wr_reg(8'h11, 8'h00);
    endtask

    // ---- The run -------------------------------------------------------------------------------------------------------------
    logic [31:0] v32;
    int xs [7] = '{-20, 600, 300, -63, 639, 0, 576};
    int ys [7] = '{-10, 450, -40, 470, 0, 479, 416};
    initial begin
        for (int i = 'h20000; i < 'h38000; i++) ddr.mem[i] = {$urandom, $urandom, $urandom, $urandom};
        #100 sys_rst = 1'b0;
        wait (ready === 1'b1);
        repeat (10) @(posedge clk);
        screen_at_200000();                             // at 16 bits per pixel
        new_image(1);
        new_colours();
        resolution(0, 8'h02);

        $display("---- 640 x 480 graphics: hidden for a whole frame, then shown at 100, 50 for one");
        set_pos(100, 50);
        to_line(0);                                     // a frame, hidden
        set_on(1);
        to_line(0);                                     // a frame, shown
        to_line(0);
        full = 0;

        $display("---- a random image, written while the pointer is hidden; then at places off each edge");
        set_on(0);
        to_line(0);                                     // hidden from this frame
        new_image(0);
        set_on(1);
        for (int k = 0; k < 7; k++) begin
            set_pos(xs[k], ys[k]);
            to_line(0);                                 // the frame with the pointer there
        end
        to_line(0);

        $display("---- POS written in the middle of a frame, while the pointer is being drawn");
        set_pos(200, 100);
        to_line(120);
        set_pos(260, 300);
        to_line(0);
        to_line(0);

        $display("---- the 68030 reads it back, and writes a byte of a colour");
        rd_mem(PTR, v32);         if (v32 !== {16'd300, 16'd260}) fail($sformatf("POS reads %h", v32));
        rd_mem(PTR + 4, v32);     if (v32 !== 32'd1)              fail($sformatf("CTRL reads %h", v32));
        rd_mem(PTR + 'h44, v32);  if (v32 !== {8'd0, col[1]})     fail($sformatf("colour 1 reads %h, not %h", v32, col[1]));
        rd_mem(IMG + 32 * 5 + 4 * 3, v32);
        for (int p = 0; p < 8; p++)
            if (v32[31 - 4 * p -: 4] !== img[5][24 + p]) fail($sformatf("the image's row 5, longword 3, reads %h", v32));
        wr_mem(PTR + 'h48, 4'b0010, 32'h0000_AB00);    // on the frame's first line: the pointer is far below
        col[2][15:8] = 8'hAB;
        rd_mem(PTR + 'h48, v32);  if (v32 !== {8'd0, col[2]})     fail($sformatf("colour 2 reads %h after a byte was written", v32));
        to_line(0);

        $display("---- hidden again, then over text at 640 x 480");
        set_on(0);
        to_line(0);
        to_line(0);
        set_on(1);
        set_pos(30, 30);
        resolution(0, 8'h00);
        to_line(0);

        $display("---- 1024 x 768 graphics, at the bottom right corner and then off the left edge");
        set_pos(990, 730);
        resolution(2, 8'h22);
        to_line(0);
        set_pos(-5, 400);
        to_line(0);
        to_line(0);

        $display("---- V4's reset: hidden at 0, 0 from the next frame; the colours and the image stay");
        set_pos(0, 0);                                  // where the reset puts it, so that the lines left out are right
        to_line(0);
        to_line(0);                                     // shown at 0, 0
        pend_on = 0;
        @(posedge clk); #0.5;
        reg_rst = 1'b1;
        @(posedge clk); #0.5;
        reg_rst = 1'b0;
        rd_mem(PTR, v32);         if (v32 !== 32'd0)              fail($sformatf("POS reads %h after V4's reset", v32));
        rd_mem(PTR + 4, v32);     if (v32 !== 32'd0)              fail($sformatf("CTRL reads %h after V4's reset", v32));
        rd_mem(PTR + 'h48, v32);  if (v32 !== {8'd0, col[2]})     fail($sformatf("colour 2 reads %h after V4's reset", v32));
        rd_mem(IMG + 32 * 9 + 4 * 6, v32);
        for (int p = 0; p < 8; p++)
            if (v32[31 - 4 * p -: 4] !== img[9][48 + p]) fail($sformatf("the image's row 9, longword 6, reads %h after V4's reset", v32));
        to_line(0);                                     // hidden from this frame, over text, as after power-up
        to_line(0);
        set_on(1);
        screen_at_200000();
        resolution(2, 8'h22);                           // shown again, at 0, 0, over graphics
        to_line(0);

        begin
            int n;
            n = 0;
            for (int i = 1; i < 15; i++) n += hits[i];
            $display("---- %0d pixels checked; while the pointer was shown, %0d had a colour of its own and %0d were inverted",
                     checked, n, hits[15]);
        end
        for (int i = 0; i < 16; i++) if (hits[i] == 0) fail($sformatf("no pixel had value %0d", i));
        if (errors == 0) $display("TB PASS (tb_pointer)");
        else             $display("TB FAIL (tb_pointer): %0d errors", errors);
        $finish;
    end

    initial begin
        #2s;
        $display("TB FAIL (tb_pointer): out of time");
        $finish;
    end

endmodule
