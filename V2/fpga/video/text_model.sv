// text_model.sv - for the testbenches: what the text screen should show, worked out from docs/VideoCard.md
//
// Revision 1, 17 Dec 2026. tb_textmode.sv, tb_text_test.sv and tb_text_hdmi.sv compare the design with it.
//
// It doesn't count its way down the screen as textmode.v does. It takes the column and line of one pixel, and
// finds the row, the cell and the dot by division. Nothing in it comes from the design's own files.

`timescale 1ns / 1ps

package text_types;

    // the registers, in the order of their offsets
    typedef struct packed {
        logic [7:0] mode, border, cols, rows, left, top, first, shape, crow, ccol, height, status;
    } regs_t;
    localparam regs_t AFTER_RESET = {8'h00, 8'h00, 8'd80, 8'd25, 8'd0, 8'd20, 8'd0, 8'hCE, 8'd0, 8'd0, 8'd16, 8'd0};

endpackage

module text_model;
    import text_types::*;

    // what the 68030 wrote: the three memories, by longword
    logic [31:0] text   [0:32767];
    logic [31:0] status [0:1023];
    logic [31:0] font   [0:8191];
    initial begin                                                       // as the FPGA loads them
        $readmemh("text_page.hex", text);
        $readmemh("text_font.hex", font);
        for (int i = 0; i < 1024; i++) status[i] = 32'd0;
    end

    function automatic logic [7:0] three(input logic [2:0] c);          // 3 bits to 8
        return {c, c, c[2:1]};
    endfunction

    // The colour, red in bits 23-16, of the pixel in column px and line py. cells_off: what blinks in the
    // cells is gone in this frame. cursor_off: so is a blinking cursor.
    function automatic logic [23:0] pixel(input regs_t r, input int px, input int py, input bit cells_off, input bit cursor_off);
        int          height, left, top, cols, rows, under, tx, ty, row, line, col, dot, mem_row;
        logic [31:0] c, four;
        logic [8:0]  fore, back, ink;
        logic [7:0]  dots;
        bit          lit, over, in_status;
        if (r.mode[7]) return 24'h000000;
        height = (r.height == 0) ? 1 : int'(r.height);
        left   = 8 * int'(r.left);
        top    = 2 * int'(r.top);
        cols   = int'(r.cols);
        rows   = int'(r.rows);
        under  = int'(r.status);
        tx     = px - left;
        ty     = py - top;
        if (tx < 0 || ty < 0 || tx >= 8 * cols || ty >= height * (rows + under))
            return {three(r.border[7:5]), three(r.border[4:2]), {4{r.border[1:0]}}};
        col  = tx / 8;
        dot  = tx % 8;
        row  = ty / height;
        line = ty % height;
        in_status = row >= rows;
        mem_row   = in_status ? row - rows : (int'(r.first) + row) % 256;
        c    = in_status ? status[(mem_row % 8) * 128 + col] : text[mem_row * 128 + col];
        // the character's dots: four lines to a longword, the first line in the highest byte
        four = font[int'(c[28:26]) * 1024 + int'(c[7:0]) * 4 + (line / 4) % 4];
        dots = four >> (8 * (3 - line % 4));
        lit  = line < 16 && dots[7 - dot] && !(c[29] && cells_off);
        fore = c[16:8];
        back = c[25:17];
        if (c[30]) begin
            fore = c[25:17];
            back = c[16:8];
        end
        ink  = lit ? fore : back;
        over = c[31] && !cells_off;
        if (r.shape[7] && !(r.shape[6] && cursor_off) && r.shape[5] == in_status
            && mem_row == int'(r.crow) && col == int'(r.ccol) && line >= int'(r.shape[4:0])) over = 1;
        if (over) ink = ~ink;
        return {three(ink[2:0]), three(ink[5:3]), three(ink[8:6])};
    endfunction

    // a write to the memory, as the 68030 sees it: an offset from 0x50E0_0000 in longwords
    function automatic void write(input int at, input logic [3:0] bytes, input logic [31:0] data);
        logic [31:0] mask;
        mask = {{8{bytes[3]}}, {8{bytes[2]}}, {8{bytes[1]}}, {8{bytes[0]}}};
        if (at < 32768)                          text[at]           = (text[at] & ~mask) | (data & mask);
        else if (at >= 33792 && at < 40960)      font[at - 32768]   = (font[at - 32768] & ~mask) | (data & mask);     // not font 0
        else if (at >= 65536 && at < 65536+1024) status[at - 65536] = (status[at - 65536] & ~mask) | (data & mask);
    endfunction
    function automatic logic [31:0] read(input int at);
        if (at < 32768)                     return text[at];
        if (at < 40960)                     return font[at - 32768];
        if (at >= 65536 && at < 65536+1024) return status[at - 65536];
        return 32'd0;
    endfunction

endmodule
