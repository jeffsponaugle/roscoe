// slot.v - the card's side of a cycle in a V4 slot: the handshake, the byte lanes and the data bus
//
// Revision 1, 17 Dec 2026. Checked in simulation by tb_slot.sv, with V4's own HDL as the mainboard; not yet run on
// hardware. docs/VideoCard.md 2.3 and 2.4 have the slot's rules, and 6.2 what the card does with each access.
//
// Everything runs on the card's 100 MHz clock (the DDR3 controller's). The select, cut by AS, comes in through
// two flip-flops: `sel`. By then the address, R/W and SIZ have been still for at least 50 ns, so they're taken
// as they are, from their pins. T0 is the clock edge that first sees `sel`, and Tn the nth edge after it.
//
//   A write    is acknowledged at T0 if there's room for it in the write queue (or it's for a register, or for
//              memory that isn't the DDR3), or else as soon as there is. Its data is taken at T4, 40 ns after the
//              earliest it can be there, and it goes to the card a clock after both have happened. Registers take
//              D31-D24, where the 68030 puts the byte for an 8-bit port.
//   A read     pulls nEXP_DATA_EN low at T0, which turns V4's data buffers round, and asks for the data. 30 ns
//              later at the soonest (T3), and once the data is there, the card drives the slot: D31-D24 first,
//              then a byte every 10 ns. It acknowledges 10 ns after the last. Registers come on all four bytes.
//   The end   AS itself, from its pin, releases nEXP_ACK and nEXP_DATA_EN and turns the data drivers off: the
//              68030 wants its data bus back within 50 ns of AS (#29A), and V4's buffers take 16.5 of them to let
//              go. So the card can't wait until its drivers are off before nEXP_DATA_EN goes high (2.4, rule 5):
//              both go together. For a moment the card and V4's buffers may both drive the slot, but with the
//              same data, since V4's buffers drive it with what they had just driven the 68030 with. A clock
//              after `sel` has gone, the card stops driving nEXP_ACK and nEXP_DATA_EN high, and their 1K pull-ups
//              hold them. By then they have been driven high for 20 ns or more.
//
// One read of memory at a time (videocard.v). If a cycle ends before its read is answered (a bus error, or V4's
// reset), the answer is thrown away when it comes, and the next cycle waits for it first.
//
// While nothing is under way, mem_addr is 0, a DDR3 address, so that mem_room says whether the write queue has
// room. That's what lets a write be acknowledged at T0.

`timescale 1ns / 1ps

module slot (
    input  wire        clk,                     // 100 MHz
    input  wire        rst,                     // the DDR3 controller's reset: it drops a read under way

    // ---- The slot, through the card's translators ----------------------------------------------------------------
    input  wire [23:0] s_a,                     // EXP_A0-EXP_A23
    input  wire        s_as_n,                  // nEXP_CPU_AS
    input  wire        s_rw,                    // EXP_RW, high for a read
    input  wire [1:0]  s_siz,                   // {SIZ1, SIZ0}
    input  wire        s_vmem_n,                // nEXP_VMEM_CS: 0x5000_0000-0x50FF_FFFF
    input  wire        s_vio_n,                 // nEXP_VIO_CS:  0x3000_0500-0x3000_05FF
    input  wire [31:0] s_d_in,                  // EXP_D31-EXP_D0, as the FPGA's pins see them
    output reg  [31:0] s_d_out = 32'd0,         // what the FPGA drives on them during a read
    output reg         s_d_oe  = 1'b0,
    output reg         dat_dir = 1'b1,          // the '162245s' DIR: high from the slot to the FPGA, low the other way
    output wire [3:0]  dat_oe_n,                // their output enables, one a byte; [3] is D31-D24
    output wire        ack_n,                   // nEXP_ACK's level, through the '125 while ack_oe_n is low
    output wire        ack_oe_n,
    output wire        den_n,                   // nEXP_DATA_EN's level, the same way
    output wire        den_oe_n,

    // ---- The card's memory (videocard.v) ---------------------------------------------------------------------------
    output reg         mem_rd    = 1'b0,        // high for one clock
    output reg         mem_wr    = 1'b0,        // high for one clock, and only while mem_room is
    output wire [23:2] mem_addr,
    output reg  [3:0]  mem_be    = 4'd0,        // [3] is D31-D24, the lowest address
    output wire [31:0] mem_wdata,
    input  wire        mem_room,
    input  wire        mem_valid,
    input  wire [31:0] mem_rdata,
    // ---- and its registers (videocard.v and slotregs.v) -------------------------------------------------------------
    output reg         reg_we    = 1'b0,        // high for one clock
    output reg         reg_re    = 1'b0,        // high for one clock, for the registers whose reading holds another
    output wire [7:0]  reg_addr,
    output wire [7:0]  reg_wdata,
    input  wire [7:0]  reg_rdata,               // a clock after reg_addr

    // ---- What the LEDs and the logic analyser's header show ----------------------------------------------------------
    output wire        selected,                // `sel`
    output wire [7:0]  dbg
);

    // ---- The bytes a cycle moves ------------------------------------------------------------------------------------
    // From the byte that A1-A0 point at, as many as SIZ says (0 is four), but no further than the end of the
    // longword (the MC68030's dynamic bus sizing). [3] is D31-D24, at the lowest address.
    function [3:0] lanes(input [1:0] siz, input [1:0] a);
        case ({a, siz})
            4'b00_01: lanes = 4'b1000;
            4'b00_10: lanes = 4'b1100;
            4'b00_11: lanes = 4'b1110;
            4'b00_00: lanes = 4'b1111;
            4'b01_01: lanes = 4'b0100;
            4'b01_10: lanes = 4'b0110;
            4'b01_11,
            4'b01_00: lanes = 4'b0111;
            4'b10_01: lanes = 4'b0010;
            4'b10_10,
            4'b10_11,
            4'b10_00: lanes = 4'b0011;
            default:  lanes = 4'b0001;          // A1-A0 = 3: one byte, whatever the size
        endcase
    endfunction

    // ---- The select ------------------------------------------------------------------------------------------------------
    // Both selects read low while V4's FPGA hasn't loaded, so AS counts too (2.4, rule 1).
    wire as_on   = !s_as_n;
    wire sel_pin = (!s_vmem_n || !s_vio_n) && as_on;
    (* ASYNC_REG = "TRUE" *) reg [1:0] sel_s = 2'b00;
    always @(posedge clk) sel_s <= {sel_s[0], sel_pin};
    wire sel = sel_s[1];
    assign selected = sel;

    // ---- The cycle ----------------------------------------------------------------------------------------------------
    localparam [1:0] IDLE = 2'd0, WRITE = 2'd1, READ = 2'd2, ENDING = 2'd3;
    reg  [1:0]  state   = IDLE;
    reg  [3:0]  t       = 4'd0;                 // n at edge Tn, up to 15
    reg  [23:0] a_q     = 24'd0;                // the address, 0 between cycles
    reg         io_q    = 1'b0;                 // the registers' window
    reg  [31:0] w_q     = 32'd0;                // a write's data
    reg         taken   = 1'b0;                 // it has been taken
    reg         done    = 1'b0;                 // the write has gone to the card
    reg         got     = 1'b0;                 // a read's data is in s_d_out
    reg         pending = 1'b0;                 // a read of memory has gone, and its answer hasn't come
    reg  [3:0]  oe_q    = 4'd0;                 // the data drivers, before AS cuts them
    reg         ack_q   = 1'b0, den_q  = 1'b0;  // nEXP_ACK and nEXP_DATA_EN low, before AS releases them
    reg         ack_on  = 1'b0, den_on = 1'b0;  // the '125 drives them
    reg         waiting = 1'b0;                 // a write waits for room

    assign mem_addr  = a_q[23:2];
    assign mem_wdata = w_q;
    assign reg_addr  = a_q[7:0];
    assign reg_wdata = w_q[31:24];

    // At T0 nothing has been asked of the card yet, so mem_room speaks for the DDR3's write queue (mem_addr is 0).
    wire to_ddr  = s_vio_n && (s_a[23:21] != 3'b111);
    wire room_t0 = !to_ddr || mem_room;
    wire room    = io_q || mem_room;            // later in the cycle, mem_addr is the write's own

    always @(posedge clk) begin
        mem_rd <= 1'b0;
        mem_wr <= 1'b0;
        reg_we <= 1'b0;
        reg_re <= 1'b0;
        if (mem_valid) pending <= 1'b0;
        if (t != 4'd15) t <= t + 4'd1;

        case (state)
            IDLE: begin
                // a cycle; but an earlier read that's still on its way comes first
                if (sel && !pending) begin
                    t       <= 4'd1;
                    a_q     <= s_a;
                    io_q    <= !s_vio_n;
                    mem_be  <= lanes(s_siz, s_a[1:0]);
                    taken   <= 1'b0;
                    done    <= 1'b0;
                    got     <= 1'b0;
                    ack_on  <= 1'b1;            // nEXP_ACK is driven high until the card acknowledges
                    if (s_rw) begin
                        state   <= READ;
                        den_q   <= 1'b1;
                        den_on  <= 1'b1;
                        dat_dir <= 1'b0;        // the drivers are off, so DIR can turn
                        if (!s_vio_n) reg_re <= 1'b1;
                        else begin
                            mem_rd  <= 1'b1;
                            pending <= 1'b1;
                        end
                    end else begin
                        state   <= WRITE;
                        oe_q    <= 4'b1111;     // from the slot to the FPGA
                        ack_q   <= room_t0;
                        waiting <= !room_t0;
                    end
                end
            end

            WRITE: begin
                if (!ack_q && room) begin
                    ack_q   <= 1'b1;
                    waiting <= 1'b0;
                end
                if (t == 4'd4) begin
                    w_q   <= s_d_in;
                    taken <= 1'b1;
                end
                if (taken && ack_q && !done) begin
                    done <= 1'b1;
                    if (io_q) reg_we <= 1'b1;
                    else      mem_wr <= 1'b1;
                end
            end

            READ: begin
                if (t == 4'd1) s_d_oe <= 1'b1;  // DIR has turned: the '162245s' B side listens
                if (!got && ((io_q && t == 4'd2) || (!io_q && mem_valid))) begin
                    s_d_out <= io_q ? {4{reg_rdata}} : mem_rdata;
                    got     <= 1'b1;
                end
                // A byte every clock, D31-D24 first: from T3, and from the clock after the data came.
                if (got && t >= 4'd3) begin
                    oe_q <= {1'b1, oe_q[3:1]};
                    if (oe_q[0]) ack_q <= 1'b1; // all four are on: then the acknowledge
                end
            end

            default: begin                      // ENDING: one clock, while nEXP_ACK and nEXP_DATA_EN are driven high
                state  <= IDLE;
                ack_on <= 1'b0;
                den_on <= 1'b0;
                a_q    <= 24'd0;                // (a clock late, so that a write sent at the end has its address)
            end
        endcase

        // The end of a cycle, whatever it was doing: AS has already released the pins themselves.
        if ((state == WRITE || state == READ) && !sel) begin
            state   <= ENDING;
            oe_q    <= 4'd0;
            ack_q   <= 1'b0;
            den_q   <= 1'b0;
            s_d_oe  <= 1'b0;
            dat_dir <= 1'b1;
            waiting <= 1'b0;
            if (taken && ack_q && !done) begin  // (it can't happen: the 68030 takes 2.5 clocks to answer)
                if (io_q) reg_we <= 1'b1;
                else      mem_wr <= 1'b1;
            end
        end

        if (rst) begin
            state   <= IDLE;
            oe_q    <= 4'd0;
            ack_q   <= 1'b0;
            den_q   <= 1'b0;
            ack_on  <= 1'b0;
            den_on  <= 1'b0;
            s_d_oe  <= 1'b0;
            dat_dir <= 1'b1;
            pending <= 1'b0;
            waiting <= 1'b0;
            a_q     <= 24'd0;
            mem_rd  <= 1'b0;
            mem_wr  <= 1'b0;
            reg_we  <= 1'b0;
            reg_re  <= 1'b0;
        end
    end

    // ---- The pins: AS cuts what the flip-flops have turned on ------------------------------------------------------
    assign dat_oe_n = ~(oe_q & {4{as_on}});
    assign ack_n    = !(ack_q && as_on);
    assign ack_oe_n = !ack_on;
    assign den_n    = !(den_q && as_on);
    assign den_oe_n = !den_on;

    assign dbg = {pending, waiting, mem_valid, mem_wr || reg_we, mem_rd || reg_re, |oe_q, ack_q, sel};

endmodule
