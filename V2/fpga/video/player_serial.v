// player_serial.v - phase 3's keyboard, and the PC's way into the card's memory and registers, over USB serial
//
// Revision 2, 18 Dec 2026. Checked in simulation by tb_gfx_test.sv; not yet run on hardware.
//   Revision 2: the key p.
//   Revision 1, 17 Dec 2026.
//
// 2,000,000 baud, 8N1. The keys:
//   0 to 6   that screen (player_main.v). The answer, the same digit, comes when it's on the display.
//   s        scroll from picture A to picture B and back, or stop
//   r        send the report: 25 lines of 80 characters, each with CR and LF after it
//   c        clear the results
//   e        make one mistake, for the memory test to find
//   p        show the mouse pointer, or hide it (player_report.v)
// s, c, e and p come back as their own answers. Enter does nothing, and any other key gets a question mark.
//
// The PC's script (gfx-test.ps1) also sends commands of seven bytes: a code, an address and a number of bytes,
// each of those two in three bytes with the highest first.
//   01   write to the memory, from that address on. The bytes follow, and the answer is K.
//   02   read the memory. The answer is the bytes.
//   03   write to the registers: the address is the first one's offset. The bytes follow, and the answer is K.
//   04   read the registers
// Each byte goes to the card as an access of its own, as when the 68030 moves bytes. When nothing has come for a
// second in the middle of a command, the command is over.

`timescale 1ns / 1ps

module player_serial #(
    parameter integer CLKS_PER_BIT = 50,        // 2,000,000 baud
    parameter integer TIMEOUT      = 100_000_000
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        rx,
    output wire        tx,
    output reg         pick   = 1'b0,           // these are all high for one clock
    output reg  [2:0]  pick_screen = 3'd0,
    output reg         scroll = 1'b0,
    output reg         clear  = 1'b0,
    output reg         plant  = 1'b0,
    output reg         pointer = 1'b0,
    input  wire        shown,                   // the screen is on the display
    output reg         hold   = 1'b0,           // the report is being read: leave it as it is
    input  wire        writing,                 // it's being written
    // the bus (player_bus.v)
    output reg         go    = 1'b0,
    output reg         regs  = 1'b0,
    output reg         write = 1'b0,
    output wire [23:0] addr,
    output wire [3:0]  be,
    output wire [31:0] wdata,
    input  wire        done,
    input  wire [31:0] rdata
);

    // ---- What comes in. The report can keep the bus for 0.1 ms, and 20 bytes come in that time. ----------------
    wire [7:0] rx_data;
    wire       rx_valid;
    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (.clk(clk), .rx(rx), .data(rx_data), .valid(rx_valid));
    (* ram_style = "distributed" *) reg [7:0] fifo [0:63];
    reg  [5:0] fifo_in = 6'd0, fifo_out = 6'd0;
    wire       there = fifo_in != fifo_out;
    wire [7:0] head  = fifo[fifo_out];
    always @(posedge clk) if (rx_valid) begin
        fifo[fifo_in] <= rx_data;
        fifo_in       <= fifo_in + 6'd1;
    end

    // ---- What goes out ---------------------------------------------------------------------------------------------
    reg  [7:0] tx_data = 8'd0;
    reg        tx_send = 1'b0;
    wire       tx_ready;
    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (.clk(clk), .data(tx_data), .send(tx_send), .ready(tx_ready), .tx(tx));
    wire       tx_free = tx_ready && !tx_send;

    // ---- The work ------------------------------------------------------------------------------------------------------
    localparam [3:0] IDLE = 4'd0, DRAWN = 4'd1, REPLY = 4'd2, HEADER = 4'd3, NEXT = 4'd4, TAKE = 4'd5, GIVE = 4'd6,
                     ENDS = 4'd7, PAGE = 4'd8, CELL = 4'd9, CHAR = 4'd10;
    reg  [3:0]  state = IDLE;
    reg  [23:0] at    = 24'd0, count = 24'd0;
    reg  [2:0]  n     = 3'd0;
    reg  [7:0]  b     = 8'd0;
    reg  [4:0]  row   = 5'd0;
    reg  [6:0]  col   = 7'd0;
    reg  [26:0] idle_t = 27'd0;
    assign addr  = at;
    assign be    = 4'b1000 >> at[1:0];          // the lowest address is in bits 31-24
    assign wdata = {4{b}};
    always @(posedge clk) begin
        pick    <= 1'b0;
        scroll  <= 1'b0;
        clear   <= 1'b0;
        plant   <= 1'b0;
        pointer <= 1'b0;
        tx_send <= 1'b0;
        if (done) go <= 1'b0;
        idle_t  <= (state == IDLE || there) ? 27'd0 : idle_t + 27'd1;

        if (go && !done) begin
            // the bus is at work
        end else case (state)
            IDLE: begin
                n <= 3'd0;
                if (there) begin
                    b        <= head;
                    fifo_out <= fifo_out + 6'd1;
                    state    <= REPLY;
                    case (head)
                        "0", "1", "2", "3", "4", "5", "6": begin
                            pick        <= 1'b1;
                            pick_screen <= head[2:0];
                            state       <= DRAWN;
                        end
                        "s", "S": scroll <= 1'b1;
                        "c", "C": clear  <= 1'b1;
                        "e", "E": plant  <= 1'b1;
                        "p", "P": pointer <= 1'b1;
                        "r", "R": begin
                            hold  <= 1'b1;
                            row   <= 5'd0;
                            col   <= 7'd0;
                            state <= PAGE;
                        end
                        8'h01, 8'h02, 8'h03, 8'h04: begin
                            regs  <= head[2] || &head[1:0];
                            write <= head[0];
                            state <= HEADER;
                        end
                        8'h0D, 8'h0A: state <= IDLE;
                        default:      b <= "?";
                    endcase
                end
            end

            DRAWN: if (shown && !pick) state <= REPLY;
            REPLY: if (tx_free) begin
                tx_data <= b;
                tx_send <= 1'b1;
                state   <= IDLE;
            end

            // a command: address and count
            HEADER: if (there) begin
                {at, count} <= {at[15:0], count, head};
                fifo_out    <= fifo_out + 6'd1;
                n           <= n + 3'd1;
                if (n == 3'd5) state <= NEXT;
            end
            NEXT: if (count == 24'd0) begin
                b     <= "K";
                state <= write ? REPLY : IDLE;
            end else begin
                go    <= !write;
                state <= write ? TAKE : GIVE;
            end
            TAKE: if (there) begin              // a byte from the PC to the card
                b        <= head;
                fifo_out <= fifo_out + 6'd1;
                go       <= 1'b1;
                count    <= count - 24'd1;
                state    <= ENDS;
            end
            GIVE: begin                         // and one from the card to the PC
                b     <= regs ? rdata[7:0] : rdata >> (8 * (2'd3 - at[1:0]));
                count <= count - 24'd1;
                state <= ENDS;
            end
            ENDS: if (write || tx_free) begin
                tx_data <= b;
                tx_send <= !write;
                at      <= at + 24'd1;
                state   <= NEXT;
            end

            // the report, cell by cell
            PAGE: if (!writing) begin
                regs  <= 1'b0;
                write <= 1'b0;
                go    <= col < 7'd80;
                at    <= {4'hE, 6'd0, row, col, 2'b11};
                b     <= (col == 7'd80) ? 8'h0D : 8'h0A;
                state <= CELL;
            end
            CELL: begin
                if (col < 7'd80) b <= rdata[7:0];
                state <= CHAR;
            end
            CHAR: if (tx_free) begin
                tx_data <= b;
                tx_send <= 1'b1;
                col     <= col + 7'd1;
                state   <= PAGE;
                if (col == 7'd81) begin
                    col <= 7'd0;
                    row <= row + 5'd1;
                    if (row == 5'd24) begin
                        hold  <= 1'b0;
                        state <= IDLE;
                    end
                end
            end
            default: state <= IDLE;
        endcase

        if ((state == HEADER || state == TAKE) && idle_t >= TIMEOUT) state <= IDLE;
        if (rst) begin
            state <= IDLE;
            go    <= 1'b0;
            hold  <= 1'b0;
        end
    end

endmodule
