// hdmi_standins.sv - simple stand-ins for pixclk.v and Project F's library, for tb_gfx_test.sv and tb_ddr3.sv
//
// Revision 1, 17 Dec 2026. For simulation only. tb_gfx_hdmi.sv has the real ones.

`timescale 1ns / 1ps

// Like pixclk.v from the outside: for a new resolution the clock stops, the reset comes on, and 50 us later it
// all starts again.
module pixclk (
    input  logic       clk100,
    input  logic [1:0] res,
    output logic [1:0] res_now = 2'd0,
    output logic       stable  = 1'b0,
    output logic       clk_pix = 1'b0,
    output logic       clk_5x,
    output logic       rst_pix = 1'b1,
    output logic [1:0] res_pix
);
    initial res_pix = 2'd0;                             // not in its declaration: video_timing.v waits for it to change
    assign clk_5x = 1'b0;
    realtime half = 19.853;
    bit      on   = 1'b0;
    always begin
        if (on) begin #(half); clk_pix = 1'b1; #(half); clk_pix = 1'b0; end
        else    @(posedge clk100);
    end
    always @(posedge clk100) if (!stable || (res == 2'd3 ? 2'd0 : res) != res_now) begin
        stable = 1'b0;
        on     = 1'b0;
        #640;
        rst_pix = 1'b1;
        res_now = (res == 2'd3) ? 2'd0 : res;
        half    = (res_now == 2'd1) ? 12.5 : (res_now == 2'd2) ? 7.692 : 19.853;
        #50000;
        on      = 1'b1;
        @(posedge clk_pix);
        res_pix <= res_now;
        #640;
        @(posedge clk_pix);
        rst_pix <= 1'b0;
        stable  = 1'b1;
    end
endmodule

module dvi_generator (
    input  logic clk_pix, clk_pix_5x, rst_pix, de,
    input  logic [7:0] data_in_ch0, data_in_ch1, data_in_ch2,
    input  logic [1:0] ctrl_in_ch0, ctrl_in_ch1, ctrl_in_ch2,
    output logic tmds_ch0_serial, tmds_ch1_serial, tmds_ch2_serial, tmds_clk_serial
);
    assign {tmds_ch0_serial, tmds_ch1_serial, tmds_ch2_serial, tmds_clk_serial} = 4'd0;
endmodule

module tmds_out (input logic tmds, output logic pin_p, pin_n);
    assign pin_p = tmds;
    assign pin_n = !tmds;
endmodule
