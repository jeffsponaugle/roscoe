// vram32.v - memory that the 68030 and the screen use at the same time, each with a clock of its own
//
// Revision 1, 17 Dec 2026. Checked in simulation by tb_textmode.sv and tb_text_test.sv; not yet run on hardware.
//
// Block RAM, 32 bits wide. The 68030's side reads it, and writes any of a longword's four bytes. The screen's
// side only reads. Neither ever waits for the other. If the screen reads a longword in the very moment it's
// written, it can get a wrong one. That spoils at most one character, in one line of one frame.

`timescale 1ns / 1ps

module vram32 #(
    parameter integer ADDR_BITS = 10,           // it holds 2^ADDR_BITS longwords
    parameter         INIT_FILE = ""            // its contents at power-up, for $readmemh; without a file, all 0
) (
    // the 68030's side
    input  wire                 clk,
    input  wire [ADDR_BITS-1:0] addr,
    input  wire [3:0]           we,             // one per byte; 3 is bits 31-24, the lowest address
    input  wire [31:0]          wdata,
    output reg  [31:0]          rdata = 32'd0,  // a clock after addr
    // the screen's side
    input  wire                 clk_pix,
    input  wire [ADDR_BITS-1:0] addr_pix,
    output reg  [31:0]          rdata_pix = 32'd0
);

    (* ram_style = "block" *) reg [31:0] mem [0:(1 << ADDR_BITS) - 1];

    integer k;
    initial begin
        if (INIT_FILE != "") $readmemh(INIT_FILE, mem);
        else for (k = 0; k < (1 << ADDR_BITS); k = k + 1) mem[k] = 32'd0;
    end

    genvar i;
    generate
        for (i = 0; i < 4; i = i + 1) begin : g_byte
            always @(posedge clk) begin
                if (we[i]) begin
                    mem[addr][8*i +: 8] <= wdata[8*i +: 8];
                    rdata[8*i +: 8]     <= wdata[8*i +: 8];
                end else begin
                    rdata[8*i +: 8]     <= mem[addr][8*i +: 8];
                end
            end
        end
    endgenerate

    always @(posedge clk_pix) rdata_pix <= mem[addr_pix];

endmodule
