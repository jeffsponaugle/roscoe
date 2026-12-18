// uart_rx.v - receives bytes from a serial line: 8 data bits, no parity, 1 stop bit
//
// Revision 1, 17 Dec 2026. Checked in simulation by tb_hdmi_test.sv; not yet run on hardware.
//
// A byte with a bad stop bit is dropped, and so is a start bit that has gone by its middle.

`timescale 1ns / 1ps

module uart_rx #(
    parameter integer CLKS_PER_BIT = 868        // 100 MHz / 115,200 baud; at most 65,535
) (
    input  wire       clk,
    input  wire       rx,                       // the line, straight from the pin; high when idle
    output reg  [7:0] data  = 8'd0,
    output reg        valid = 1'b0              // high for one clock when data holds a new byte
);

    localparam [15:0] BIT  = CLKS_PER_BIT - 1;
    localparam [15:0] HALF = CLKS_PER_BIT / 2 - 1;

    (* ASYNC_REG = "TRUE" *) reg [1:0] rx_s = 2'b11;
    always @(posedge clk) rx_s <= {rx_s[0], rx};

    reg        busy  = 1'b0;
    reg [3:0]  count = 4'd0;                    // 0 the start bit, 1-8 the data, 9 the stop bit
    reg [15:0] timer = 16'd0;
    always @(posedge clk) begin
        valid <= 1'b0;
        if (!busy) begin
            count <= 4'd0;
            timer <= HALF;
            if (!rx_s[1]) busy <= 1'b1;
        end else if (timer != 16'd0) begin
            timer <= timer - 16'd1;
        end else begin                          // the middle of a bit
            timer <= BIT;
            count <= count + 4'd1;
            if (count == 4'd0) begin
                if (rx_s[1]) busy <= 1'b0;
            end else if (count == 4'd9) begin
                busy  <= 1'b0;
                valid <= rx_s[1];
            end else begin
                data <= {rx_s[1], data[7:1]};
            end
        end
    end

endmodule
