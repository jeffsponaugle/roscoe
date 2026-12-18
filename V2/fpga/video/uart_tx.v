// uart_tx.v - sends bytes over a serial line: 8 data bits, no parity, 1 stop bit
//
// Revision 1, 17 Dec 2026. Checked in simulation by tb_gfx_test.sv; not yet run on hardware.

`timescale 1ns / 1ps

module uart_tx #(
    parameter integer CLKS_PER_BIT = 868        // 100 MHz / 115,200 baud; at most 65,536
) (
    input  wire       clk,
    input  wire [7:0] data,
    input  wire       send,                     // high for one clock, and only while ready is high
    output wire       ready,
    output reg        tx = 1'b1                 // the line
);

    localparam [15:0] BIT = CLKS_PER_BIT - 1;

    reg [8:0]  rest  = 9'h1FF;                  // what's still to go out, and then the stop bit
    reg [3:0]  count = 4'd0;                    // bits to go, with the one that's on the line
    reg [15:0] timer = 16'd0;
    assign ready = count == 4'd0;
    always @(posedge clk) begin
        if (ready) begin
            if (send) begin
                tx    <= 1'b0;                  // the start bit
                rest  <= {1'b1, data};
                count <= 4'd10;
                timer <= BIT;
            end
        end else if (timer != 16'd0) begin
            timer <= timer - 16'd1;
        end else begin
            timer <= BIT;
            count <= count - 4'd1;
            {rest, tx} <= {1'b1, rest};
        end
    end

endmodule
