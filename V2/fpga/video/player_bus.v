// player_bus.v - phase 3's 68030, at the bus: one access at a time, at the slot's full speed
//
// Revision 1, 17 Dec 2026. Checked in simulation by tb_gfx_test.sv; not yet run on hardware.
//
// Three parts of the player share the bus: the report (player_report.v), the serial port (player_serial.v) and the
// main program (player_main.v). When more than one wants it, the first of them gets it.
//
// The 68030's shortest access to the card takes five of its clocks, 312 ns, so no two accesses here begin less
// than 310 ns apart. After a read's answer it needs at least four more before the next access, so the next one
// begins no less than 250 ns after it (docs/VideoCard.md 6.3).

`timescale 1ns / 1ps

module player_bus #(
    parameter integer PACE = 31,                // from one access to the next, in clocks of 10 ns; at least 2
    parameter integer GAP  = 25                 // from a read's answer to the next access; at least 3
) (
    input  wire        clk,                     // 100 MHz
    input  wire        rst,
    // The three, 0 first. Each holds its request as it is until done.
    input  wire [2:0]  go,
    input  wire [2:0]  regs,                    // to the registers, one byte, and not to the memory
    input  wire [2:0]  write,
    input  wire [71:0] addr,                    // 24 bits each, with requester 0's in the lowest
    input  wire [11:0] be,                      // for a write to the memory
    input  wire [95:0] wdata,                   // a register's byte is in bits 7-0
    output reg  [2:0]  done  = 3'b000,          // high for one clock; a read's answer is in rdata then
    output reg  [31:0] rdata = 32'd0,
    // the card (videocard.v)
    output reg         mem_rd    = 1'b0,
    output reg         mem_wr    = 1'b0,
    output reg  [23:2] mem_addr  = 22'd0,
    output reg  [3:0]  mem_be    = 4'd0,
    output reg  [31:0] mem_wdata = 32'd0,
    input  wire        mem_room,
    input  wire        mem_valid,
    input  wire [31:0] mem_rdata,
    output reg         reg_we    = 1'b0,
    output reg         reg_re    = 1'b0,
    output reg  [7:0]  reg_addr  = 8'd0,
    output reg  [7:0]  reg_wdata = 8'd0,
    input  wire [7:0]  reg_rdata
);

    localparam [1:0] IDLE = 2'd0, SEND = 2'd1, ANSWER = 2'd2;
    reg  [1:0] state = IDLE;
    reg  [1:0] who   = 2'd0;
    reg        to_regs = 1'b0, is_write = 1'b0;
    reg  [5:0] pause = 6'd0;                    // clocks until the next access may begin
    wire [2:0] wants = go & ~done;              // in the clock of its done, a request is still there
    wire [1:0] next  = wants[0] ? 2'd0 : wants[1] ? 2'd1 : 2'd2;

    always @(posedge clk) begin
        mem_rd <= 1'b0;
        mem_wr <= 1'b0;
        reg_we <= 1'b0;
        reg_re <= 1'b0;
        done   <= 3'b000;
        if (pause != 6'd0) pause <= pause - 6'd1;

        case (state)
            IDLE: if (pause == 6'd0 && wants != 3'b000) begin
                who      <= next;
                to_regs  <= regs[next];
                is_write <= write[next];
                if (regs[next]) begin
                    reg_addr  <= addr[24*next +: 8];
                    reg_wdata <= wdata[32*next +: 8];
                end else begin
                    mem_addr  <= addr[24*next + 2 +: 22];
                    mem_be    <= be[4*next +: 4];
                    mem_wdata <= wdata[32*next +: 32];
                end
                state <= SEND;
            end

            SEND: if (to_regs || !is_write || mem_room) begin
                pause     <= PACE - 2;
                reg_we    <= to_regs && is_write;
                reg_re    <= to_regs && !is_write;
                mem_wr    <= !to_regs && is_write;
                mem_rd    <= !to_regs && !is_write;
                if (is_write) done[who] <= 1'b1;
                state     <= is_write ? IDLE : ANSWER;
            end

            // a register answers in the clock after reg_re, and the memory when it likes
            ANSWER: if (to_regs ? (!reg_re && !mem_rd) : mem_valid) begin
                rdata     <= to_regs ? {24'd0, reg_rdata} : mem_rdata;
                done[who] <= 1'b1;
                if (pause < GAP - 2) pause <= GAP - 3;
                state     <= IDLE;
            end

            default: state <= IDLE;
        endcase

        if (rst) begin
            state  <= IDLE;
            pause  <= 6'd0;
            done   <= 3'b000;
            mem_rd <= 1'b0;
            mem_wr <= 1'b0;
            reg_we <= 1'b0;
            reg_re <= 1'b0;
        end
    end

endmodule
