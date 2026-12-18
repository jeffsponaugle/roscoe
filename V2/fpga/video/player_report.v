// player_report.v - phase 3's 68030 at every vertical blank: measures, scrolls, and keeps the report up to date
//
// Revision 2, 18 Dec 2026. Checked in simulation by tb_gfx_test.sv; not yet run on hardware.
//   Revision 2: the mouse pointer (docs/VideoAccel.md). A frame's results go to the screen it showed, even when
//   another is picked while they're being read.
//   Revision 1, 17 Dec 2026.
//
// The 68030 will do such things in its interrupt routine. At each vertical blank this
//   * reads STATUS. If a line came late in this frame, it counts the frame and clears the bit;
//   * reads FETCH_MAX and WAIT_MAX, and keeps the longest for each of the seven screens;
//   * moves START one line down, or up again, if the picture is scrolling: from picture A to picture B and back;
//   * writes the mouse pointer's POS and CTRL, and moves it on for the next frame: 3 pixels across and 2 down or
//     up. It bounces off the edges of the screen, which it passes by 16 pixels. The key p shows it, or hides it;
//   * writes the numbers of the report into text memory, every 16th time.
// A new screen gets two frames to settle. Then this clears the three registers, and starts to measure. Which screen
// a frame showed, and whether to measure it, are settled as the blank starts.
//
// The page itself is in text memory from power-up (gfx_page.hex). gfx_fields.hex says which number goes where:
//   bits 23-22  how: 0 decimal, 1 decimal with two places, 2 hexadecimal, 3 decimal with leading zeros
//        21-16  which: 0-31 is the table, {screen, 0 longest fetch, 1 longest read, 2 late frames, 3 frames}
//        15-12  how many characters. 0 ends the list.
//        11-5   the column, and 4-0 the row
// A number that isn't there yet shows as a dash. Only the character's byte is written, so each cell keeps its
// colours. gen-gfx-data.ps1 makes both files.

`timescale 1ns / 1ps

module player_report #(
    parameter integer SECOND     = 100_000_000, // clocks in a second
    parameter         FIELD_FILE = "gfx_fields.hex"
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        vblank_start,            // high for one clock
    input  wire        shown,                   // the screen is on the display (player_main.v)
    input  wire [2:0]  screen,
    input  wire [1:0]  res,
    input  wire        scroll,                  // high for one clock: start scrolling, or stop
    input  wire        pointer,                 // high for one clock: show the pointer, or hide it
    input  wire        clear,                   // high for one clock: forget the results
    input  wire        hold,                    // leave the page as it is
    output wire        writing,                 // it's being written
    // what there is to report
    input  wire        timed,                   // ready_us is final
    input  wire [23:0] ready_us,                // how long the DDR3 took to start
    input  wire [11:0] temperature,             // from the FPGA's own sensor
    input  wire [31:0] rounds,
    input  wire [31:0] wrong,
    input  wire [23:0] bad_addr,
    input  wire [31:0] bad_read,
    input  wire [31:0] bad_want,
    output reg         any_late = 1'b0,         // since the last clear
    // the bus (player_bus.v)
    output reg         go    = 1'b0,
    output reg         regs  = 1'b0,
    output reg         write = 1'b0,
    output reg  [23:0] addr  = 24'd0,
    output reg  [3:0]  be    = 4'b0001,
    output reg  [31:0] wdata = 32'd0,
    input  wire        done,
    input  wire [7:0]  rdata                    // it reads only registers
);

    // ---- Time and temperature -----------------------------------------------------------------------------------
    reg  [26:0] second_t = 27'd0;
    reg  [5:0]  seconds = 6'd0, minutes = 6'd0;
    reg  [9:0]  hours   = 10'd0;
    always @(posedge clk) begin
        second_t <= (second_t == SECOND - 1) ? 27'd0 : second_t + 27'd1;
        if (second_t == SECOND - 1) begin
            seconds <= (seconds == 6'd59) ? 6'd0 : seconds + 6'd1;
            if (seconds == 6'd59) begin
                minutes <= (minutes == 6'd59) ? 6'd0 : minutes + 6'd1;
                if (minutes == 6'd59) hours <= hours + 10'd1;
            end
        end
    end

    // AMD's UG480: degrees = code * 503.975 / 4096 - 273.15. 504 is 512 - 8.
    reg  [20:0] kelvin  = 21'd0;                // 1/4096 of a degree each
    reg  [8:0]  degrees = 9'd0, hottest = 9'd0;
    always @(posedge clk) begin
        kelvin  <= {temperature, 9'd0} - {6'd0, temperature, 3'd0};
        degrees <= (kelvin[20:12] > 9'd273) ? kelvin[20:12] - 9'd273 : 9'd0;
        if (clear)                  hottest <= 9'd0;
        else if (degrees > hottest) hottest <= degrees;
    end

    // ---- The results of the seven screens ------------------------------------------------------------------------------
    (* ram_style = "distributed" *) reg [31:0] results [0:31];
    integer k;
    initial for (k = 0; k < 32; k = k + 1) results[k] = 32'd0;
    reg         r_we = 1'b0;
    reg  [4:0]  r_at = 5'd0;
    reg  [31:0] r_new = 32'd0;
    wire [31:0] r_old = results[r_at];
    always @(posedge clk) if (r_we) results[r_at] <= r_new;

    // ---- The fields ---------------------------------------------------------------------------------------------------------
    (* rom_style = "distributed" *) reg [23:0] fields [0:63];
    initial $readmemh(FIELD_FILE, fields);
    reg  [5:0]  f     = 6'd0;
    reg  [23:0] field = 24'd0;
    wire [1:0]  how   = field[23:22];
    wire [5:0]  which = field[21:16];
    reg  [31:0] value = 32'd0;
    reg         none  = 1'b0;                   // it isn't there yet
    reg  [3:0]  p     = 4'd0;                   // the characters still to be written, counted from the right
    reg  [6:0]  col   = 7'd0;

    // binary to decimal: a digit of 5 or more gets 3 added, and then all moves up by one bit. 32 bits make ten
    // digits, and the first of them is never more than 4.
    reg  [39:0] digits = 40'd0;
    reg  [5:0]  bits   = 6'd0;
    reg  [35:0] plus3;
    integer     a, b;                           // one for each block: if they shared it, each would wake the other
    always @* for (a = 0; a < 9; a = a + 1)
        plus3[4*a +: 4] = (digits[4*a +: 4] >= 4'd5) ? digits[4*a +: 4] + 4'd3 : digits[4*a +: 4];

    reg  [3:0]  top;                            // the highest digit that isn't 0
    always @* begin
        top = 4'd0;
        for (b = 1; b < 10; b = b + 1) if (digits[4*b +: 4] != 4'd0) top = b[3:0];
    end
    wire [3:0]  d     = (how == 2'd1 && p > 4'd2) ? p - 4'd1 : p;       // which digit goes here
    wire [3:0]  digit = digits[4*d +: 4];
    reg  [7:0]  char;
    always @* begin
        char = (digit > 4'd9) ? 8'h37 + {4'd0, digit} : 8'h30 + {4'd0, digit};
        if (none)                                                            char = (p == 4'd0) ? "-" : " ";
        else if (how == 2'd1 && p == 4'd2)                                   char = ".";
        else if (!how[1] && d > top && !(d == 4'd0 || (how == 2'd1 && d <= 4'd2))) char = " ";
    end

    // ---- The mouse pointer: its top left pixel is at (ptr_u - 16, ptr_v - 16) ---------------------------------------------------
    reg         ptr_on   = 1'b0;
    reg  [11:0] ptr_u    = 12'd116, ptr_v = 12'd76;
    reg         ptr_left = 1'b0, ptr_up = 1'b0;
    wire [11:0] u_max    = (res == 2'd1) ? 12'd768 : (res == 2'd2) ? 12'd992 : 12'd608;    // the width less 32
    wire [11:0] v_max    = (res == 2'd1) ? 12'd568 : (res == 2'd2) ? 12'd736 : 12'd448;    // the height less 32
    wire [11:0] u_now    = (ptr_u > u_max) ? u_max : ptr_u;                                 // after a larger screen
    wire [11:0] v_now    = (ptr_v > v_max) ? v_max : ptr_v;
    wire [11:0] ptr_x    = u_now - 12'd16, ptr_y = v_now - 12'd16;

    // ---- What it does at each vertical blank ------------------------------------------------------------------------------------
    localparam [3:0] IDLE = 4'd0, MEASURE = 4'd1, LONGEST = 4'd2, ADD = 4'd3, MOVE = 4'd4, SETTLE = 4'd5, FORGET = 4'd6,
                     FIELD = 4'd7, VALUE = 4'd8, CHECK = 4'd9, CONVERT = 4'd10, WRITE = 4'd11, POINT = 4'd12;
    reg  [3:0]  state   = IDLE;
    reg  [2:0]  scr     = 3'd0;                 // the screen this frame showed
    reg  [2:0]  n       = 3'd0;
    reg         due     = 1'b0;
    reg         forget  = 1'b0;
    reg  [1:0]  settle  = 2'd2;                 // frames to wait before measuring
    reg         late    = 1'b0;                 // in this frame
    reg  [7:0]  high    = 8'd0;
    reg  [3:0]  frames  = 4'd0;
    reg         scrolling = 1'b0, up = 1'b0;
    reg  [9:0]  line    = 10'd0;                // where the picture starts
    wire [9:0]  height  = (res == 2'd1) ? 10'd600 : (res == 2'd2) ? 10'd768 : 10'd480;
    wire [9:0]  moved   = up ? line - 10'd1 : line + 10'd1;
    assign writing = state >= FIELD && state <= WRITE;

    always @(posedge clk) begin
        r_we <= 1'b0;
        if (done) go <= 1'b0;

        if (go && !done) begin
            // the bus is at work
        end else case (state)
            IDLE: begin
                n <= 3'd0;
                f <= 6'd0;
                if (forget) begin
                    r_at  <= 5'd0;
                    r_new <= 32'd0;
                    r_we  <= 1'b1;
                    state <= FORGET;
                end else if (due) begin
                    due    <= 1'b0;
                    frames <= frames + 4'd1;
                    late   <= 1'b0;
                    scr    <= screen;
                    if (!shown)              state <= POINT;
                    else if (settle == 2'd0) state <= MEASURE;
                    else if (settle == 2'd1) state <= SETTLE;
                    else begin
                        settle <= settle - 2'd1;
                        state  <= POINT;
                    end
                end
            end

            // the pointer: POS and CTRL, as longwords, after the measuring
            POINT: begin
                go    <= 1'b1;
                regs  <= 1'b0;
                write <= 1'b1;
                be    <= 4'b1111;
                n     <= n + 3'd1;
                if (n == 3'd0) begin
                    addr  <= 24'hE50100;
                    wdata <= {{4{ptr_y[11]}}, ptr_y, {4{ptr_x[11]}}, ptr_x};
                end else begin
                    addr  <= 24'hE50104;
                    wdata <= {31'd0, ptr_on};
                    n     <= 3'd0;
                    // where it is in the next frame. At an edge it stops there, and turns round.
                    if (ptr_left) begin
                        ptr_u <= (u_now <= 12'd3) ? 12'd0 : u_now - 12'd3;
                        if (u_now <= 12'd3) ptr_left <= 1'b0;
                    end else begin
                        ptr_u <= (u_now + 12'd3 >= u_max) ? u_max : u_now + 12'd3;
                        if (u_now + 12'd3 >= u_max) ptr_left <= 1'b1;
                    end
                    if (ptr_up) begin
                        ptr_v <= (v_now <= 12'd2) ? 12'd0 : v_now - 12'd2;
                        if (v_now <= 12'd2) ptr_up <= 1'b0;
                    end else begin
                        ptr_v <= (v_now + 12'd2 >= v_max) ? v_max : v_now + 12'd2;
                        if (v_now + 12'd2 >= v_max) ptr_up <= 1'b1;
                    end
                    state <= FIELD;                     // and then the page
                end
            end

            // all the results go back to 0
            FORGET: begin
                r_we <= 1'b1;
                r_at <= r_at + 5'd1;
                if (&r_at) begin
                    r_we   <= 1'b0;
                    forget <= 1'b0;
                    state  <= IDLE;
                end
            end

            // the last of the two frames is over: clear STATUS bit 7, FETCH_MAX and WAIT_MAX
            SETTLE: begin
                go    <= 1'b1;
                regs  <= 1'b1;
                write <= 1'b1;
                addr  <= (n == 3'd0) ? 24'h05 : (n == 3'd1) ? 24'h30 : 24'h32;
                wdata <= 32'h80;
                n     <= n + 3'd1;
                if (n == 3'd2) begin
                    settle <= 2'd0;
                    n      <= 3'd0;
                    state  <= POINT;
                end
            end

            // STATUS, and then the two longest times, high byte first
            MEASURE: begin
                go    <= 1'b1;
                regs  <= 1'b1;
                write <= 1'b0;
                n     <= n + 3'd1;
                case (n)
                    3'd0:    addr <= 24'h05;
                    3'd1: begin
                        late  <= rdata[7];
                        wdata <= 32'h80;
                        if (rdata[7]) begin
                            any_late <= 1'b1;
                            write    <= 1'b1;
                        end else begin
                            go <= 1'b0;
                        end
                    end
                    3'd2:    addr <= 24'h30;
                    3'd3: begin high <= rdata; addr <= 24'h31; end
                    3'd4: begin
                        r_at  <= {scr, 2'd0};
                        r_new <= {16'd0, high, rdata};
                        addr  <= 24'h32;
                        state <= LONGEST;
                    end
                    3'd5: begin high <= rdata; addr <= 24'h33; end
                    default: begin
                        r_at  <= {scr, 2'd1};
                        r_new <= {16'd0, high, rdata};
                        go    <= 1'b0;
                        state <= LONGEST;
                    end
                endcase
            end
            LONGEST: begin
                r_we  <= r_new > r_old;
                state <= (n == 3'd5) ? MEASURE : ADD;
                n     <= (n == 3'd5) ? 3'd5 : 3'd0;
            end

            // one more frame, and perhaps one more with a late line
            ADD: begin
                n <= n + 3'd1;
                if (n[0] == 1'b0) begin
                    r_at <= {scr, 1'b1, n[1]};
                end else begin
                    r_new <= r_old + {31'd0, n[1] || late};
                    r_we  <= 1'b1;
                    if (n[1]) begin
                        n     <= 3'd0;
                        state <= (scrolling && scr != 3'd0) ? MOVE : POINT;
                    end
                end
            end

            // START, as a longword: 2,048 times the line
            MOVE: begin
                go    <= 1'b1;
                regs  <= 1'b1;
                write <= 1'b1;
                addr  <= {20'd0, 2'b11, n[1:0]};
                wdata <= (n[1:0] == 2'd1) ? {27'd0, moved[9:5]} : (n[1:0] == 2'd2) ? {24'd0, moved[4:0], 3'd0} : 32'd0;
                n     <= n + 3'd1;
                if (n[1:0] == 2'd3) begin
                    line  <= moved;
                    if (moved == height) up <= 1'b1;
                    if (moved == 10'd0)  up <= 1'b0;
                    n     <= 3'd0;
                    state <= POINT;
                end
            end

            // the page, one field after the other
            FIELD: begin
                field <= fields[f];
                state <= VALUE;
                if (frames != 4'd0 || hold) state <= IDLE;
            end
            VALUE: begin
                p    <= field[15:12] - 4'd1;
                col  <= field[11:5];
                f    <= f + 6'd1;
                bits <= 6'd32;
                none <= 1'b0;
                r_at <= which[4:0];
                case (which)
                    6'd32:   begin value <= {8'd0, ready_us};  none <= !timed; end
                    6'd33:   value <= {23'd0, degrees};
                    6'd34:   value <= {23'd0, hottest};
                    6'd35:   value <= {22'd0, hours};
                    6'd36:   value <= {26'd0, minutes};
                    6'd37:   value <= {26'd0, seconds};
                    6'd38:   value <= rounds;
                    6'd39:   value <= wrong;
                    6'd40:   begin value <= {8'd0, bad_addr};  none <= wrong == 32'd0; end
                    6'd41:   begin value <= bad_read;          none <= wrong == 32'd0; end
                    6'd42:   begin value <= bad_want;          none <= wrong == 32'd0; end
                    default: value <= 32'd0;
                endcase
                state <= (field[15:12] == 4'd0) ? IDLE : CHECK;
            end
            CHECK: begin                        // the table: a screen that hasn't been shown has no results
                if (!which[5]) value <= r_old;
                r_at[1:0] <= 2'd3;              // its frames
                digits    <= 40'd0;
                state     <= CONVERT;
            end
            CONVERT: begin
                if (bits == 6'd32 && !which[5]) none <= r_old == 32'd0;
                if (how == 2'd2) begin
                    digits <= {8'd0, value};
                    state  <= WRITE;
                end else if (bits != 6'd0) begin
                    digits <= {digits[38:36], plus3, value[31]};
                    value  <= {value[30:0], 1'b0};
                    bits   <= bits - 6'd1;
                end else begin
                    state  <= WRITE;
                end
            end
            WRITE: begin
                go    <= 1'b1;
                regs  <= 1'b0;
                write <= 1'b1;
                be    <= 4'b0001;
                addr  <= {4'hE, 6'd0, field[4:0], col, 2'b00};
                wdata <= {24'd0, char};
                col   <= col + 7'd1;
                p     <= p - 4'd1;
                if (p == 4'd0) state <= FIELD;
            end
            default: state <= IDLE;
        endcase

        if (vblank_start) due <= 1'b1;
        if (scroll)       scrolling <= !scrolling;
        if (pointer)      ptr_on <= !ptr_on;
        if (!shown) begin
            settle    <= 2'd2;
            scrolling <= 1'b0;
            up        <= 1'b0;
            line      <= 10'd0;
        end
        if (clear) begin
            forget   <= 1'b1;
            any_late <= 1'b0;
        end
        if (rst) begin
            state <= IDLE;
            go    <= 1'b0;
            due   <= 1'b0;
        end
    end

endmodule
