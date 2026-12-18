// player_main.v - the main program of phase 3's 68030: sets up a screen, draws its pictures, and tests the memory
//
// Revision 2, 18 Dec 2026. Checked in simulation by tb_gfx_test.sv and tb_ddr3.sv; not yet run on hardware.
//   Revision 2: rounds with the blitter (docs/VideoAccel.md).
//   Revision 1, 17 Dec 2026.
//
// The screens:
//   0   the report, in text mode (player_report.v writes its numbers)
//   1   640 x 480, 8 bits per pixel     2   640 x 480, 16 bits
//   3   800 x 600, 8 bits               4   800 x 600, 16 bits
//   5   1024 x 768, 8 bits              6   1024 x 768, 16 bits
//
// For a new screen it blanks the display, sets START to 0 and PITCH to 2,048, loads the palette that the card
// starts with, draws pictures A and B (picture.v) from address 0 on, and shows the first of them.
//
// Then it tests the memory, over and over, for as long as the screen is shown. The pictures have the first 4 MB
// to themselves, so a graphics screen tests the other 10. The report tests all 14. Each round first writes all of
// it, and then reads all of it back:
//   * Every longword gets a value made from its address and the number of the round.
//   * One in eight is written in pieces, as the 68030 writes bytes, words and what isn't aligned. The bytes that
//     a piece doesn't write have the wrong data on their lines, to see that they stay as they are.
//   * The order is either upwards, or with the address bits turned round, so that each access goes to another
//     row of the DDR3. Over four rounds, each order of writing meets each order of reading.
//   * Then come four rounds the same, but for the blitter: between the writing and the reading, it turns every
//     bit over, chunk by chunk, with a COPY onto itself of NOT the source (raster operation 12). So the reading
//     expects the opposite of what was written. Then four rounds without, and so on.
// It counts the rounds and the longwords that were wrong, and keeps the first wrong one. "plant" makes it write
// one wrong bit, which the next reading has to find.
//
// The blitter's registers are the main program's alone: the PC may read them, but what it writes there can spoil
// a round. Before it sets up a new screen, it waits until the blitter has finished, so that the pictures can't be
// spoilt by a blit that was still on its way.

`timescale 1ns / 1ps

module player_main #(
    parameter integer CHUNK_BITS = 19,          // the test's chunks: 2^19 longwords, 2 MB. At least 10.
    parameter integer BLITS      = 1            // 0: no rounds with the blitter
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        ddr_ready,
    input  wire        step,                    // high for one clock: the next screen
    input  wire        pick,                    // high for one clock: this one
    input  wire [2:0]  pick_screen,
    output reg  [2:0]  screen = 3'd0,
    output reg         shown  = 1'b0,           // it's on the display
    output wire [1:0]  res,                     // what it is
    output wire        deep,
    input  wire        clear,                   // high for one clock: forget the results
    input  wire        plant,                   // high for one clock: make a mistake
    output wire        blitting,                // it's at the blitter's registers
    output reg  [31:0] rounds   = 32'd0,
    output reg  [31:0] wrong    = 32'd0,
    output reg  [23:0] bad_addr = 24'd0,        // the first wrong one: where, what was read, and what was written
    output reg  [31:0] bad_read = 32'd0,
    output reg  [31:0] bad_want = 32'd0,
    // the bus (player_bus.v)
    output reg         go    = 1'b0,
    output reg         regs  = 1'b0,
    output reg         write = 1'b0,
    output reg  [23:0] addr  = 24'd0,
    output reg  [3:0]  be    = 4'd0,
    output reg  [31:0] wdata = 32'd0,
    input  wire        done,
    input  wire [31:0] rdata
);

    // ---- The screen ------------------------------------------------------------------------------------------
    wire graphics = screen != 3'd0;
    wire [2:0] nth = screen - 3'd1;
    assign res  = graphics ? nth[2:1] : 2'd0;
    assign deep = graphics && nth[0];
    wire [7:0] mode = {2'b00, res, 2'b00, deep, graphics && !deep};

    // ---- The pictures -----------------------------------------------------------------------------------------
    reg          draw = 1'b0, drawn = 1'b0;
    wire         word_there, word_last;
    wire [31:0]  word;
    wire [21:2]  word_at;
    picture u_picture (
        .clk(clk), .start(draw), .next(drawn), .res(res), .deep(deep),
        .valid(word_there), .word(word), .addr(word_at), .last(word_last)
    );

    // ---- The memory test: which longword, and what belongs there ------------------------------------------------
    reg  [31:0]           seed    = 32'd0;      // the number of the round, from power-up on
    reg                   reading = 1'b0;       // the second half of a round
    reg                   inverted = 1'b0;      // the blitter has turned this round's bits over
    reg  [2:0]            chunk   = 3'd0;
    reg  [CHUNK_BITS-1:0] i       = {CHUNK_BITS{1'b0}};
    reg  [CHUNK_BITS-1:0] i_turned;
    integer k;
    always @* for (k = 0; k < CHUNK_BITS; k = k + 1) i_turned[k] = i[CHUNK_BITS - 1 - k];
    wire                  turned  = reading ? seed[1] : seed[0];
    wire [CHUNK_BITS-1:0] j       = turned ? i_turned : i;
    // With smaller chunks, the gap is in the middle of the address, so that they still use all of it.
    wire [18:0]           spread  = {j[CHUNK_BITS-1:9], 9'd0} << (19 - CHUNK_BITS);
    reg  [23:2]           at      = 22'd0;
    reg  [31:0]           value   = 32'd0;

    function [31:0] mix(input [31:0] s);        // Marsaglia's xorshift: each bit of s changes many
        reg [31:0] t;
        begin
            t   = s ^ (s << 13);
            t   = t ^ (t >> 17);
            mix = t ^ (t << 5);
        end
    endfunction

    // the pieces of a longword: a byte and three, two words, three bytes and one, or four bytes
    reg  [1:0] piece = 2'd0;
    reg  [4:0] part;                            // whether it's the last, and which bytes
    always @* case ({value[9:8], piece})
        4'b00_00: part = 5'b0_1000;   4'b00_01: part = 5'b1_0111;
        4'b01_00: part = 5'b0_1100;   4'b01_01: part = 5'b1_0011;
        4'b10_00: part = 5'b0_1110;   4'b10_01: part = 5'b1_0001;
        4'b11_00: part = 5'b0_1000;   4'b11_01: part = 5'b0_0100;
        4'b11_10: part = 5'b0_0010;   4'b11_11: part = 5'b1_0001;
        default:  part = 5'b1_1111;
    endcase
    wire in_pieces = value[7:5] == 3'd0;
    wire [31:0] want = value ^ {32{inverted}};

    // ---- The blits: one for each chunk, of the rows that the test uses in it --------------------------------------------
    localparam [31:0] PITCH = 32'd2048 << (19 - CHUNK_BITS);       // bytes from one row to the next
    localparam [15:0] ROWS  = 16'd1 << (CHUNK_BITS - 9);           // of 2,048 bytes, 512 longwords

    // ---- The program -----------------------------------------------------------------------------------------------
    localparam [3:0] SETUP = 4'd0, COLOURS = 4'd1, DRAW = 4'd2, SHOW = 4'd3, WAIT = 4'd4, PLACE = 4'd5,
                     VALUE = 4'd6, SEND = 4'd7, NEXT = 4'd8, BLIT = 4'd9, POLL = 4'd10;
    reg  [3:0] state   = SETUP;
    reg  [7:0] n       = 8'd0;
    reg        restart = 1'b1;
    reg        planted = 1'b0;
    reg        then_setup = 1'b0;               // after POLL: a new screen, and not the reading
    assign blitting = state == BLIT || state == POLL;
    always @(posedge clk) begin
        draw  <= 1'b0;
        drawn <= 1'b0;
        if (done) go <= 1'b0;

        if (go && !done) begin
            // the bus is at work
        end else if (restart) begin
            restart    <= 1'b0;
            n          <= 8'd0;
            draw       <= 1'b1;
            then_setup <= 1'b1;
            state      <= (BLITS != 0) ? POLL : SETUP;
        end else case (state)
            // the registers, a byte at a time
            SETUP: begin
                go    <= 1'b1;
                regs  <= 1'b1;
                write <= 1'b1;
                n     <= n + 8'd1;
                case (n[2:0])
                    3'd0:    begin addr <= 24'h08; wdata <= {24'd0, graphics, mode[6:0]}; end      // blank
                    3'd1:    begin addr <= 24'h0C; wdata <= 32'd0; end
                    3'd2:    begin addr <= 24'h0D; wdata <= 32'd0; end
                    3'd3:    begin addr <= 24'h0E; wdata <= 32'd0; end
                    3'd4:    begin addr <= 24'h0F; wdata <= 32'd0; end
                    3'd5:    begin addr <= 24'h10; wdata <= 32'h08; end
                    default: begin addr <= 24'h11; wdata <= 32'd0; end
                endcase
                if (n == 8'd6) begin
                    n     <= 8'd0;
                    state <= graphics ? COLOURS : SHOW;
                end
            end

            // the palette, as after power-up: RRRGGGBB
            COLOURS: begin
                go    <= 1'b1;
                regs  <= 1'b0;
                write <= 1'b1;
                be    <= 4'b1111;
                addr  <= 24'hE30000 + {14'd0, n, 2'b00};
                wdata <= {8'd0, n[7:5], n[7:5], n[7:6], n[4:2], n[4:2], n[4:3], {4{n[1:0]}}};
                n     <= n + 8'd1;
                if (n == 8'hFF) state <= DRAW;
            end

            DRAW: if (word_there && !drawn) begin
                go    <= 1'b1;
                addr  <= {2'b00, word_at, 2'b00};
                wdata <= word;
                drawn <= 1'b1;
                if (word_last) state <= SHOW;
            end

            SHOW: begin
                go    <= 1'b1;
                regs  <= 1'b1;
                addr  <= 24'h08;
                wdata <= {24'd0, mode};
                state <= WAIT;
            end

            // the memory test
            WAIT: begin
                shown    <= 1'b1;
                reading  <= 1'b0;
                inverted <= 1'b0;
                chunk    <= graphics ? 3'd2 : 3'd0;
                i       <= {CHUNK_BITS{1'b0}};
                piece   <= 2'd0;
                if (ddr_ready) state <= PLACE;
            end
            PLACE: begin
                at    <= {chunk, spread[18:9], j[8:0]};
                state <= VALUE;
            end
            VALUE: begin
                value <= mix({10'd0, at} ^ {seed[15:0], seed[15:0]});
                state <= SEND;
            end
            SEND: begin
                go    <= 1'b1;
                regs  <= 1'b0;
                write <= !reading;
                addr  <= {at, 2'b00};
                be    <= 4'b1111;
                wdata <= value;
                state <= NEXT;
                if (!reading && in_pieces) begin
                    be    <= part[3:0];
                    wdata <= value ^ {{8{!part[3]}}, {8{!part[2]}}, {8{!part[1]}}, {8{!part[0]}}};
                    piece <= piece + 2'd1;
                    if (!part[4]) state <= SEND;
                end else if (!reading && planted) begin
                    planted  <= 1'b0;
                    wdata[0] <= !value[0];
                end
            end
            NEXT: begin
                piece <= 2'd0;
                if (reading && rdata != want) begin
                    if (wrong == 32'd0) begin
                        bad_addr <= {at, 2'b00};
                        bad_read <= rdata;
                        bad_want <= want;
                    end
                    if (!(&wrong)) wrong <= wrong + 32'd1;
                end
                i     <= i + 1'b1;
                state <= PLACE;
                if (&i) begin
                    chunk <= chunk + 3'd1;
                    if (chunk == 3'd6) begin
                        chunk   <= graphics ? 3'd2 : 3'd0;
                        reading <= !reading;
                        if (reading) begin
                            rounds   <= rounds + 32'd1;
                            seed     <= seed + 32'd1;
                            inverted <= 1'b0;
                        end else if (BLITS != 0 && seed[2]) begin
                            n          <= 8'd0;
                            then_setup <= 1'b0;
                            state      <= BLIT;
                        end
                    end
                end
            end

            // the blitter: SRC, SPITCH, DST, DPITCH, SIZE and GO for each chunk, as longwords
            BLIT: begin
                go    <= 1'b1;
                regs  <= 1'b0;
                write <= 1'b1;
                be    <= 4'b1111;
                n     <= n + 8'd1;
                addr  <= 24'hE50000 + {19'd0, n[2:0], 2'b00};
                case (n[2:0])
                    3'd0, 3'd2: wdata <= {8'd0, chunk, 21'd0};      // SRC and DST: the chunk's first byte
                    3'd1, 3'd3: wdata <= PITCH;                     // SPITCH and DPITCH
                    3'd4:       wdata <= {ROWS, 16'd2048};          // SIZE: the rows, 2,048 pixels across
                    default: begin                      // GO: COPY, NOT the source, 8 bits per pixel
                        addr  <= 24'hE50020;
                        wdata <= 32'h0000_00C1;
                        n     <= 8'd0;
                        chunk <= chunk + 3'd1;
                        if (chunk == 3'd6) begin
                            chunk <= graphics ? 3'd2 : 3'd0;
                            state <= POLL;
                        end
                    end
                endcase
            end

            // STATUS, until the blitter isn't busy: then the reading, or a new screen
            POLL: begin
                n <= 8'd1;
                if (n[0] && !rdata[8]) begin
                    if (then_setup) begin
                        n     <= 8'd0;
                        state <= SETUP;
                    end else begin
                        inverted <= 1'b1;
                        state    <= PLACE;
                    end
                end else begin
                    go    <= 1'b1;
                    regs  <= 1'b0;
                    write <= 1'b0;
                    addr  <= 24'hE50024;
                end
            end
            default: state <= SETUP;
        endcase

        if (step || pick) begin
            screen  <= pick ? pick_screen : (screen == 3'd6) ? 3'd0 : screen + 3'd1;
            shown   <= 1'b0;
            restart <= 1'b1;
        end
        if (plant) planted <= 1'b1;
        if (clear) begin
            rounds <= 32'd0;
            wrong  <= 32'd0;
        end
        if (rst) begin
            go      <= 1'b0;
            shown   <= 1'b0;
            restart <= 1'b1;
            planted <= 1'b0;
        end
    end

endmodule
