// pin_test_top.v - phase 4's bench test of the Br: the Pt's 92 pins underneath it, seen at the Br's holes
//
// Revision 1, 17 Dec 2026. For an Alchitry Pt V2 on a Br V2 Wide, with nothing else on the Br's holes, powered over
// USB. Checked in simulation by tb_pins.sv; not yet run on hardware. docs/VideoCard.md 15.4 says how to use it.
//
// First it walks along the pins. With nothing driven, every pin should read low: the XDC gives each a pull-down. Then
// it drives one pin at a time high, looks at all the others, drives it low again and lets it go. What it finds goes
// out over the USB serial port, at 2,000,000 baud, 8N1:
//   "A3 and A4 are joined"                  two pins are shorted together, by solder for instance
//   "B33 is high with nothing driving it"   it's shorted to a supply, or something on it drives it
//   "L3 doesn't go high"                    it's shorted to ground, or held low
// Then every pin that passed toggles at a frequency of its own, from its label on the Br: a hole marked n on J7-J10
// (the Pt's connector A) gives n kHz, one marked n on J11-J14 (connector B) n + 100 kHz, and one marked Ln on J17-J20
// 200 + n kHz. So a scope or a frequency counter on each hole shows that it's connected, and to the right pin. Pins
// with a problem stay inputs, so that two of them never fight.
// The Pt's button, or any key over USB, walks the pins again and sends the report again.
//
// LEDs, in a row beside the Pt's button (0 is the farthest from it, 7 the nearest):
//   0-3  the number of problems, up to 15        5  every pin passed, and they all toggle
//   4    the report is going out                 6  a problem was found
//   7    blinks about once a second
//
// The pins, in pin[]: 0-51 are the Pt's A3-A78, 52-83 its B3-B48, and 84-91 the Br's L0-L7, which are the Pt's C29,
// C31, C33, C35, C30, C32, C34 and C36. On A and B they come in fours, A3-A6, A9-A12 and so on, so pin[i] is
// A(3 + 6 * (i / 4) + i % 4) for i up to 51. pin_test.xdc has the balls.

`timescale 1ns / 1ps

module pin_test_top #(
    parameter integer CLKS_PER_BIT  = 50,       // 2,000,000 baud
    parameter integer SETTLE        = 200,      // clocks for a pin to settle in the walk: 2 us
    parameter integer QUIET         = 2000,     // clocks with nothing driven before it: 20 us
    parameter integer DEBOUNCE_BITS = 20,       // 2^20 clocks of 10 ns: 10.5 ms
    parameter integer BLINK_BITS    = 26        // 2^26 clocks: 0.67 s
) (
    input  wire        clk100,                  // the Pt's oscillator
    input  wire        btn_n,                   // the Pt's button, low while it's pressed
    input  wire        usb_rx,                  // serial, from the PC
    output wire        usb_tx,
    output wire [7:0]  led,
    inout  wire [91:0] pin
);

    wire clk;
    BUFG u_bufg (.I(clk100), .O(clk));

    // ---- The labels and the frequencies ---------------------------------------------------------------------------
    function [6:0] label(input [6:0] p);        // the number on the pin's hole: 3-78 on A and B, 0-7 for L0-L7
        begin
            if (p < 7'd52)      label = 7'd3 + 7'd6 * (p >> 2) + p[1:0];
            else if (p < 7'd84) label = 7'd3 + 7'd6 * ((p - 7'd52) >> 2) + p[1:0];
            else                label = p - 7'd84;
        end
    endfunction
    function integer khz(input integer p);
        begin
            if (p < 52)      khz = 3 + 6 * (p / 4) + p % 4;
            else if (p < 84) khz = 100 + 3 + 6 * ((p - 52) / 4) + (p - 52) % 4;
            else             khz = 200 + p - 84;
        end
    endfunction
    function [31:0] step(input integer p);      // what a 32-bit phase gains in 10 ns, rounded
        reg [63:0] x;
        begin
            x = khz(p) * 64'd1000 * 64'h1_0000_0000 + 64'd50_000_000;
            step = x / 64'd100_000_000;
        end
    endfunction

    wire [91:0] wave;
    genvar g;
    generate for (g = 0; g < 92; g = g + 1) begin : g_wave
        localparam [31:0] STEP = step(g);
        reg [31:0] phase = 32'd0;
        always @(posedge clk) phase <= phase + STEP;
        assign wave[g] = phase[31];
    end endgenerate

    // ---- The pins -------------------------------------------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) reg [91:0] in_s1 = 92'd0, in_s2 = 92'd0;
    always @(posedge clk) begin
        in_s1 <= pin;
        in_s2 <= in_s1;
    end
    reg  [91:0] drive = 92'd0, level = 92'd0;   // during the walk
    reg  [91:0] bad   = 92'd0;                  // pins with a problem
    reg         running = 1'b0;                 // after the walk
    reg  [91:0] oe_q  = 92'd0, out_q = 92'd0;
    always @(posedge clk) begin
        oe_q  <= running ? ~bad : drive;
        out_q <= running ? wave : level;
    end
    generate for (g = 0; g < 92; g = g + 1) begin : g_pin
        assign pin[g] = oe_q[g] ? out_q[g] : 1'bz;
    end endgenerate

    // ---- The button and the keys -------------------------------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) reg [1:0] btn_s = 2'b11;
    always @(posedge clk) btn_s <= {btn_s[0], btn_n};
    reg                     btn   = 1'b1;       // the button's level, once it has been steady for 10 ms
    reg [DEBOUNCE_BITS-1:0] btn_t = {DEBOUNCE_BITS{1'b0}};
    reg                     press = 1'b0;
    always @(posedge clk) begin
        press <= 1'b0;
        if (btn_s[1] == btn) btn_t <= {DEBOUNCE_BITS{1'b0}};
        else begin
            btn_t <= btn_t + 1'b1;
            if (&btn_t) begin
                btn   <= btn_s[1];
                press <= btn;                   // it was up, so now it's down
            end
        end
    end
    wire key;
    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (.clk(clk), .rx(usb_rx), .data(), .valid(key));

    // ---- The walk -------------------------------------------------------------------------------------------------------------
    // The state machine decides what the pins do a clock ahead, in the w_ strobes below, and the pins act on them a clock
    // later. So everything that has to reach all 92 pins comes straight from a flip-flop: on a -1 part there's no time
    // for logic as well on the way across the chip. For the same reason a problem is kept a clock after it's seen (rec).
    localparam [1:0] JOINED = 2'd0, HIGH = 2'd1, LOW = 2'd2;
    localparam [3:0] S_QUIET = 4'd0, S_LOOK = 4'd1, S_STUCK = 4'd2, S_PIN = 4'd3, S_HIGH = 4'd4, S_CHECK = 4'd5,
                     S_SCAN = 4'd6, S_LOW = 4'd7, S_RUN = 4'd8;
    reg  [3:0]  state  = S_QUIET;
    reg  [6:0]  i = 7'd0, j = 7'd0;
    reg  [91:0] cur    = 92'd1;                 // pin i, one-hot, as the strobes see it: a clock behind i
    reg  [15:0] wait_t = 16'd0;
    reg  [91:0] stuck  = 92'd0, snap = 92'd0;
    reg  [15:0] probs [0:63];                   // {kind, the pin, the other pin}
    reg  [6:0]  nprob  = 7'd0;                  // how many, up to 127; the first 64 are kept
    reg         report = 1'b0;                  // high for one clock: send the report
    reg         rec    = 1'b0;                  // a problem, a clock after it was seen
    reg  [15:0] rec_v  = 16'd0;
    reg         w_clear = 1'b0;                 // nothing driven
    reg         w_look  = 1'b0;                 // stuck and bad take the pins in
    reg         w_home  = 1'b0, w_next = 1'b0;  // cur to the first pin, or to the next
    reg         w_high  = 1'b0, w_low = 1'b0;   // drive cur's pin high, or low
    reg         w_free  = 1'b0;                 // let it go
    reg         w_snap  = 1'b0;                 // snap takes the pins in
    always @(posedge clk) begin
        report <= 1'b0;
        rec    <= 1'b0;
        {w_clear, w_look, w_home, w_next, w_high, w_low, w_free, w_snap} <= 8'd0;
        if (w_clear) begin drive <= 92'd0; level <= 92'd0; end
        if (w_high)  begin drive <= drive | cur; level <= level | cur; end
        if (w_low)   level <= level & ~cur;
        if (w_free)  drive <= drive & ~cur;
        if (w_home)  cur <= 92'd1;
        if (w_next)  cur <= {cur[90:0], 1'b0};
        if (w_look)  begin stuck <= in_s2; bad <= in_s2; end
        if (w_snap)  snap <= in_s2;
        if (rec) begin
            if (!nprob[6]) probs[nprob[5:0]] <= rec_v;
            if (nprob != 7'd127) nprob <= nprob + 7'd1;
            if (rec_v[15:14] != HIGH)   bad[rec_v[13:7]] <= 1'b1;   // one that's high was marked as it was found
            if (rec_v[15:14] == JOINED) bad[rec_v[6:0]]  <= 1'b1;
        end
        case (state)
            S_QUIET: begin                      // nothing driven for a while
                running <= 1'b0;
                w_clear <= 1'b1;
                if (wait_t == QUIET) begin
                    w_look <= 1'b1;
                    wait_t <= 16'd0;
                    state  <= S_LOOK;
                end else wait_t <= wait_t + 16'd1;
            end
            S_LOOK: begin                       // stuck and bad take the pins in as this starts
                j     <= 7'd0;
                state <= S_STUCK;
            end
            S_STUCK: begin                      // one pin a clock
                rec   <= stuck[j];
                rec_v <= {HIGH, j, 7'd0};
                if (j == 7'd91) begin
                    i      <= 7'd0;
                    w_home <= 1'b1;
                    state  <= S_PIN;
                end
                j <= j + 7'd1;
            end
            S_PIN: begin
                if (i == 7'd92) begin
                    running <= 1'b1;
                    report  <= 1'b1;
                    state   <= S_RUN;
                end else if (stuck[i]) begin
                    i      <= i + 7'd1;         // it's high already: don't fight it
                    w_next <= 1'b1;
                end else begin
                    w_high <= 1'b1;
                    wait_t <= 16'd0;
                    state  <= S_HIGH;
                end
            end
            S_HIGH: begin                       // the pin goes high a clock from now
                if (wait_t == SETTLE - 1) w_snap <= 1'b1;
                if (wait_t == SETTLE) state <= S_CHECK;
                else wait_t <= wait_t + 16'd1;
            end
            S_CHECK: begin
                rec   <= !snap[i];
                rec_v <= {LOW, i, 7'd0};
                j     <= i + 7'd1;
                state <= S_SCAN;
            end
            S_SCAN: begin                       // the pins after it: those before have been driven themselves
                if (j >= 7'd92) begin
                    w_low  <= 1'b1;
                    wait_t <= 16'd0;
                    state  <= S_LOW;
                end else begin
                    rec   <= snap[j] && !stuck[j];
                    rec_v <= {JOINED, i, j};
                    j     <= j + 7'd1;
                end
            end
            S_LOW: begin                        // driven low, then let go
                if (wait_t == SETTLE) begin
                    w_free <= 1'b1;
                    w_next <= 1'b1;
                    i      <= i + 7'd1;
                    state  <= S_PIN;
                end else wait_t <= wait_t + 16'd1;
            end
            default: ;                          // S_RUN: the pins toggle
        endcase
        if (press || key) begin                 // again
            state   <= S_QUIET;
            running <= 1'b0;
            wait_t  <= 16'd0;
            nprob   <= 7'd0;
            bad     <= 92'd0;
            rec     <= 1'b0;
        end
    end

    // ---- The report -------------------------------------------------------------------------------------------------------------
    // Each line is a template of up to 72 characters, sent from its first character that isn't 0. In them, 1 stands for
    // the problem's pin, 2 for the other pin, 3 for the number of problems, and a line feed for CR LF.
    localparam [2:0] T_HEAD = 3'd0, T_JOINED = 3'd1, T_HIGH = 3'd2, T_LOW = 3'd3, T_OK = 3'd4, T_SOME = 3'd5,
                     T_KEY1 = 3'd6, T_KEY2 = 3'd7;
    function [7:0] text(input [2:0] t, input [6:0] k);
        reg [8*72-1:0] s;
        begin
            case (t)
                T_HEAD:   s = {"Roscoe video card, pin test: the Pt's 92 pins on the Br", 8'h0A};
                T_JOINED: s = {"  ", 8'h01, " and ", 8'h02, " are joined", 8'h0A};
                T_HIGH:   s = {"  ", 8'h01, " is high with nothing driving it", 8'h0A};
                T_LOW:    s = {"  ", 8'h01, " doesn't go high", 8'h0A};
                T_OK:     s = {"PINS OK. All 92 toggle now:", 8'h0A};
                T_SOME:   s = {"Problems found: ", 8'h03, ". The other pins toggle now:", 8'h0A};
                T_KEY1:   s = {"  a hole marked n on J7-J10 gives n kHz, on J11-J14 n + 100 kHz,", 8'h0A};
                default:  s = {"  and Ln on J17-J20 200 + n kHz. A key or the button tests again.", 8'h0A, 8'h0A};
            endcase
            text = s[8 * k +: 8];
        end
    endfunction
    function [25:0] name(input [6:0] p);        // {length, three characters}
        reg [6:0] n;
        reg [7:0] c;
        begin
            n = label(p);
            c = (p < 7'd52) ? "A" : (p < 7'd84) ? "B" : "L";
            if (n >= 7'd10) name = {2'd3, c, 8'h30 + n / 7'd10, 8'h30 + n % 7'd10};
            else            name = {2'd2, c, 8'h30 + n, 8'h00};
        end
    endfunction
    function [25:0] number(input [6:0] v);
        begin
            if (v >= 7'd100)     number = {2'd3, 8'h31, 8'h30 + (v - 7'd100) / 7'd10, 8'h30 + v % 7'd10};
            else if (v >= 7'd10) number = {2'd2, 8'h30 + v / 7'd10, 8'h30 + v % 7'd10, 8'h00};
            else                 number = {2'd1, 8'h30 + v, 16'h0000};
        end
    endfunction

    reg        sending = 1'b0;
    reg  [2:0] t   = T_HEAD;
    reg  [6:0] k   = 7'd71;
    reg  [6:0] p   = 7'd0;                      // the problem being sent
    reg  [13:0] pv = 14'd0;                     // the problem's two pins
    reg  [23:0] fld = 24'd0;                    // a name or number still to send, first character on top
    reg  [1:0]  fn  = 2'd0;
    reg         lf  = 1'b0;                     // a line feed is due
    reg         fin = 1'b0;                     // the last line has been read
    reg  [7:0]  tx_data = 8'd0;
    reg         tx_send = 1'b0;
    wire        tx_ready;
    wire [7:0]  ch = text(t, k);
    wire [6:0]  kept = nprob[6] ? 7'd64 : nprob;
    always @(posedge clk) begin
        tx_send <= 1'b0;
        if (press || key) begin                 // the walk starts again, and so will the report
            sending <= 1'b0;
        end else if (report) begin
            sending <= 1'b1;
            t       <= T_HEAD;
            k       <= 7'd71;
            p       <= 7'd0;
            fn      <= 2'd0;
            lf      <= 1'b0;
            fin     <= 1'b0;
        end else if (sending && tx_ready && !tx_send) begin
            if (fn != 2'd0) begin
                tx_data <= fld[23:16];
                tx_send <= 1'b1;
                fld     <= {fld[15:0], 8'h00};
                fn      <= fn - 2'd1;
            end else if (lf) begin
                tx_data <= 8'h0A;
                tx_send <= 1'b1;
                lf      <= 1'b0;
            end else if (fin) begin
                sending <= 1'b0;
            end else begin
                case (ch)
                    8'h00: ;
                    8'h01: {fn, fld} <= name(pv[13:7]);
                    8'h02: {fn, fld} <= name(pv[6:0]);
                    8'h03: {fn, fld} <= number(nprob);
                    8'h0A: begin tx_data <= 8'h0D; tx_send <= 1'b1; lf <= 1'b1; end
                    default: begin tx_data <= ch; tx_send <= 1'b1; end
                endcase
                if (k != 7'd0) k <= k - 7'd1;
                else begin                      // the end of a line: which comes next
                    k <= 7'd71;
                    if (t == T_HEAD || t == T_JOINED || t == T_HIGH || t == T_LOW) begin
                        if (p < kept) begin
                            pv <= probs[p[5:0]][13:0];
                            t  <= (probs[p[5:0]][15:14] == JOINED) ? T_JOINED :
                                  (probs[p[5:0]][15:14] == HIGH) ? T_HIGH : T_LOW;
                            p  <= p + 7'd1;
                        end else t <= (nprob == 7'd0) ? T_OK : T_SOME;
                    end else if (t == T_OK || t == T_SOME) t <= T_KEY1;
                    else if (t == T_KEY1)                  t <= T_KEY2;
                    else                                   fin <= 1'b1;
                end
            end
        end
    end
    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (.clk(clk), .data(tx_data), .send(tx_send), .ready(tx_ready), .tx(usb_tx));

    // ---- LEDs ---------------------------------------------------------------------------------------------------------------------
    reg [BLINK_BITS-1:0] blink = {BLINK_BITS{1'b0}};
    always @(posedge clk) blink <= blink + 1'b1;
    assign led = {blink[BLINK_BITS-1], nprob != 7'd0, running && nprob == 7'd0, sending,
                  (nprob > 7'd15) ? 4'd15 : nprob[3:0]};

endmodule
