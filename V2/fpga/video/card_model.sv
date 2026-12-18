// card_model.sv - for the testbenches: what the video card should show and answer, worked out from docs/VideoCard.md
//
// Revision 1, 17 Dec 2026. tb_videocard.sv, tb_gfx_test.sv and tb_gfx_hdmi.sv compare the design with it.
//
// Text comes from text_model.sv. For graphics it takes the column and line of one pixel, works out the pixel's
// address from START and PITCH, and looks there. It knows nothing of lines, buffers or blocks.

`timescale 1ns / 1ps

package card_types;
    import text_types::*;

    typedef struct packed {
        regs_t       t;                                 // the ones text needs, with MODE
        logic [31:0] start;
        logic [15:0] pitch;
    } card_regs_t;
    localparam card_regs_t CARD_AFTER_RESET = {AFTER_RESET, 32'd0, 16'd2048};

    // what stays of a value written to START and to PITCH: multiples of 16, below 16 MB
    function automatic logic [31:0] kept_start(input logic [31:0] v); return v & 32'h00FFFFF0; endfunction
    function automatic logic [15:0] kept_pitch(input logic [15:0] v); return v & 16'hFFF0;     endfunction
endpackage

module card_model;
    import text_types::*;
    import card_types::*;

    text_model t ();
    logic [31:0] gfx [0:4194303];                       // 16 MB, of which the 68030 sees 14
    logic [31:0] pal [0:255];
    initial for (int i = 0; i < 256; i++) pal[i] = {8'h00, rgb332(i)};

    function automatic logic [23:0] rgb332(input logic [7:0] i);        // RRRGGGBB to 24 bits
        return {i[7:5], i[7:5], i[7:6], i[4:2], i[4:2], i[4:3], i[1:0], i[1:0], i[1:0], i[1:0]};
    endfunction
    function automatic logic [23:0] rgb565(input logic [15:0] w);       // RRRRRGGG GGGBBBBB to 24 bits
        logic [7:0] r, g, b;
        r = {w[15:11], 3'b000};  r = r | (r >> 5);
        g = {w[10:5],  2'b00};   g = g | (g >> 6);
        b = {w[4:0],   3'b000};  b = b | (b >> 5);
        return {r, g, b};
    endfunction

    // one byte, by its offset from 0x5000_0000: the lowest address is in bits 31-24 of its longword
    function automatic logic [7:0] gfx_byte(input int at);
        logic [31:0] l;
        l = gfx[(at >> 2) & 'h3FFFFF];
        return l >> (8 * (3 - at % 4));
    endfunction

    function automatic logic [23:0] pixel(input card_regs_t r, input int px, input int py, input bit cells_off, input bit cursor_off);
        int at;
        if (r.t.mode[1:0] == 2'd1) begin
            if (r.t.mode[7]) return 24'h000000;
            at = (int'(r.start) + py * int'(r.pitch) + px) % 'h1000000;
            return pal[gfx_byte(at)][23:0];
        end
        if (r.t.mode[1:0] == 2'd2) begin
            if (r.t.mode[7]) return 24'h000000;
            at = (int'(r.start) + py * int'(r.pitch) + 2 * px) % 'h1000000;
            return rgb565({gfx_byte(at), gfx_byte(at + 1)});
        end
        return t.pixel(r.t, px, py, cells_off, cursor_off);
    endfunction

    // The 68030's accesses, by the longword's offset from 0x5000_0000. ready: the DDR3 is there.
    function automatic void write(input logic [23:2] at, input logic [3:0] bytes, input logic [31:0] data, input bit ready);
        logic [31:0] mask;
        mask = {{8{bytes[3]}}, {8{bytes[2]}}, {8{bytes[1]}}, {8{bytes[0]}}};
        if ({at, 2'b00} < 24'hE00000) begin
            if (ready) gfx[at] = (gfx[at] & ~mask) | (data & mask);
        end else if ({at, 2'b00} >= 24'hE30000 && {at, 2'b00} < 24'hE30400)
            pal[at[9:2]] = (pal[at[9:2]] & ~mask) | (data & mask);
        else if ({at, 2'b00} < 24'hE80000) t.write(at[18:2], bytes, data);
    endfunction
    function automatic logic [31:0] read(input logic [23:2] at, input bit ready);
        if ({at, 2'b00} < 24'hE00000)                                   return ready ? gfx[at] : 32'd0;
        if ({at, 2'b00} >= 24'hE30000 && {at, 2'b00} < 24'hE30400)      return pal[at[9:2]];
        if ({at, 2'b00} < 24'hE80000)                                   return t.read(at[18:2]);
        return 32'd0;
    endfunction

endmodule
