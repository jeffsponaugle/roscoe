// text_console.v - plays the 68030 in phase 2's text test: eight screens, and a console you can type on
//
// Revision 1, 17 Dec 2026. Checked in simulation by tb_text_test.sv; not yet run on hardware.
//
// It reaches the card only as the 68030 will: through the registers, the memory and the reset. The button and
// the serial port tell it what to do.
//
// The button goes to the next screen:
//   0   80 x 25, with the registers as a reset leaves them
//   1   80 x 25 and a status line. The cursor goes through its six shapes by itself.
//   2   80 x 30                        3   100 x 37, at 800 x 600
//   4   128 x 48, at 1024 x 768        5   80 x 60, with a font of 8 lines
//   6   80 x 25, eight fonts           7   80 x 25, scrolling through all 256 rows under a status line
//
// What you type appears at the cursor. Enter starts a new line, and at the bottom the text scrolls, just as
// scroll_up() in docs/VideoCard.md 7.3 does it. Backspace works. A backslash starts a command:
//   \0 to \7   the screen with that number, as new
//   \c   the cursor's next shape: underline, half block or block, blinking or steady, or off
//   \s   the status line, on or off. Where the text fills the screen it gives up a row for it.
//   \p   type in the status line, and back
//   \f   the next font, for all of the text
//   \u   \d   look one row further up or down
//   \a   scroll by itself, or stop
//   \e   erase the screen
//   \b   blank the screen, and back
//   \\   a backslash
//
// Every screen starts from a copy of text_page.hex (gen-text-data.ps1), so nothing you do to one lasts. The
// clock in the status line counts from when the FPGA loaded.

`timescale 1ns / 1ps

module text_console #(
    parameter integer SECOND      = 100_000_000,    // clocks in a second
    parameter integer SCROLL_BITS = 23,             // scrolling by itself: a row every 2^23 clocks, 84 ms
    parameter integer SHAPE_BITS  = 28,             // the cursor's shapes: a new one every 2^28 clocks, 2.7 s
    parameter         PAGE_FILE   = "text_page.hex"
) (
    input  wire        clk,
    input  wire        next,                        // high for one clock: the button was pressed
    input  wire [7:0]  key,                         // from the serial port
    input  wire        key_valid,
    output reg         scrolling = 1'b0,            // by itself
    // the card, as the 68030 sees it
    output reg         card_rst  = 1'b0,
    output reg         reg_we    = 1'b0,            // registers, 8 bits (vidregs.v)
    output reg  [7:0]  reg_addr  = 8'd0,
    output reg  [7:0]  reg_wdata = 8'd0,
    output reg  [3:0]  mem_we    = 4'd0,            // memory, 32 bits (textmode.v)
    output reg  [16:0] mem_addr  = 17'd0,
    output reg  [31:0] mem_wdata = 32'd0,
    input  wire [31:0] mem_rdata
);

    // ---- What comes in, kept until there's time for it ---------------------------------------------------
    // The longest job takes 1.3 ms. The serial port brings 15 bytes in that time.
    reg  [7:0] fifo [0:63];
    reg  [5:0] fifo_in = 6'd0, fifo_out = 6'd0;
    always @(posedge clk) if (key_valid) begin
        fifo[fifo_in] <= key;
        fifo_in       <= fifo_in + 6'd1;
    end
    reg                   next_due = 1'b0, second_due = 1'b0, scroll_due = 1'b0, shape_due = 1'b0;
    reg [26:0]            second_t = 27'd0;
    reg [SCROLL_BITS-1:0] scroll_t = {SCROLL_BITS{1'b0}};
    reg [SHAPE_BITS-1:0]  shape_t  = {SHAPE_BITS{1'b0}};

    // ---- The eight screens ---------------------------------------------------------------------------------
    reg  [2:0] scene = 3'd0;
    reg  [1:0] s_res;
    reg  [7:0] s_border, s_cols, s_rows, s_first, s_top;
    reg        s_small;                             // rows of 8 lines, in font 7
    reg        s_full;                              // the text fills the screen
    always @* begin
        s_res = 2'd0;  s_border = 8'h01;  s_cols = 8'd80;  s_rows = 8'd25;  s_first = 8'd0;  s_top = 8'd0;
        s_small = 1'b0;  s_full = 1'b0;
        case (scene)
            3'd0: s_border = 8'h00;
            3'd2: begin s_full = 1'b1; s_border = 8'h00; s_rows = 8'd30; s_first = 8'd25; end
            3'd3: begin s_full = 1'b1; s_border = 8'h00; s_rows = 8'd37; s_first = 8'd55; s_cols = 8'd100; s_res = 2'd1; s_top = 8'd2; end
            3'd4: begin s_full = 1'b1; s_border = 8'h00; s_rows = 8'd48; s_first = 8'd92; s_cols = 8'd128; s_res = 2'd2; end
            3'd5: begin s_full = 1'b1; s_border = 8'h00; s_rows = 8'd60; s_first = 8'd140; s_small = 1'b1; end
            3'd6: s_first = 8'd200;
            default: ;
        endcase
    end

    // ---- What's on the screen now ------------------------------------------------------------------------------
    localparam [7:0] MARGIN = 8'd4;                 // typed text keeps this far from both sides
    localparam [6:0] FIELD = 7'd54, FIELD_END = 7'd68, CLOCK_AT = 7'd70;    // in the status line
    reg        status    = 1'b0;                    // it's shown
    reg        in_status = 1'b0;                    // what's typed goes there
    reg  [7:0] top  = 8'd0, back = 8'd0;            // the top row, and how many rows we're looking back
    reg  [7:0] crow = 8'd22, ccol = MARGIN;         // the cursor in the text,
    reg  [6:0] scol = FIELD;                        //                and in the status line
    reg  [2:0] shape     = 3'd0;
    reg        cycling   = 1'b0;                    // the cursor's shapes go by
    reg        blanked   = 1'b0;
    reg  [3:0] digit [0:5];                         // the clock: seconds, tens of seconds, minutes ... tens of hours
    integer k;
    initial for (k = 0; k < 6; k = k + 1) digit[k] = 4'd0;

    wire [7:0]  rows  = s_rows - {7'd0, s_full && status};
    wire [7:0]  below = crow + 8'd1 - top;          // the next row, counted from the top of the screen
    wire [7:0]  away  = crow - top;
    wire [16:0] here  = in_status ? {7'b1000000, 3'd0, scol} : {2'b00, crow, ccol[6:0]};
    wire [31:0] empty = {3'd0, {3{s_small}}, 26'h001B620};      // a space, light grey on black
    reg  [7:0]  cur_shape;
    always @* case (shape)
        3'd0:    cur_shape = 8'hCE;                 // underline, blinking
        3'd1:    cur_shape = 8'h8E;                 // underline
        3'd2:    cur_shape = 8'hC8;                 // half a block, blinking
        3'd3:    cur_shape = 8'hC0;                 // block, blinking
        3'd4:    cur_shape = 8'h80;                 // block
        default: cur_shape = 8'h00;                 // off
    endcase

    // ---- The pages, as the FPGA loaded them ---------------------------------------------------------------------
    reg  [15:0] n = 16'd0;                          // counts within each job
    (* rom_style = "block" *) reg [31:0] page [0:32767];
    initial $readmemh(PAGE_FILE, page);
    reg  [31:0] page_q = 32'd0, page_q2 = 32'd0;    // two clocks after n
    always @(posedge clk) begin
        page_q  <= page[n[15] ? {5'b11111, scene, n[6:0]} : n[14:0]];
        page_q2 <= page_q;
    end

    // ---- The jobs ---------------------------------------------------------------------------------------------------
    localparam [3:0] IDLE = 4'd0, KEY = 4'd1, LOAD = 4'd2, CLOCK = 4'd3, REGS = 4'd4, PUT = 4'd5, RUB = 4'd6,
                     NEWLINE = 4'd7, FILL = 4'd8, SHOW = 4'd9, FONT = 4'd10;
    reg  [3:0]  state  = LOAD;                      // it starts by loading screen 0
    reg  [1:0]  step   = 2'd0;                      // LOAD and FONT take four clocks for each longword
    reg         fresh  = 1'b1;                      // a screen has just been loaded
    reg  [7:0]  b      = 8'd0;                      // the byte at hand
    reg         escape = 1'b0, was_cr = 1'b0;
    reg  [16:0] fill_at    = 17'd0;
    reg  [15:0] fill_count = 16'd0;

    always @(posedge clk) begin
        reg_we   <= 1'b0;
        mem_we   <= 4'd0;
        card_rst <= 1'b0;
        scroll_t <= scroll_t + 1'b1;
        shape_t  <= shape_t + 1'b1;
        second_t <= (second_t == SECOND - 1) ? 27'd0 : second_t + 27'd1;

        case (state)
            IDLE: begin
                n    <= 16'd0;
                step <= 2'd0;
                if (next_due) begin
                    next_due <= 1'b0;
                    scene    <= scene + 3'd1;
                    state    <= LOAD;
                end else if (fifo_in != fifo_out) begin
                    b        <= fifo[fifo_out];
                    fifo_out <= fifo_out + 6'd1;
                    state    <= KEY;
                end else if (second_due) begin
                    second_due <= 1'b0;
                    digit[0] <= (digit[0] == 4'd9) ? 4'd0 : digit[0] + 4'd1;
                    if (digit[0] == 4'd9) begin
                        digit[1] <= (digit[1] == 4'd5) ? 4'd0 : digit[1] + 4'd1;
                        if (digit[1] == 4'd5) begin
                            digit[2] <= (digit[2] == 4'd9) ? 4'd0 : digit[2] + 4'd1;
                            if (digit[2] == 4'd9) begin
                                digit[3] <= (digit[3] == 4'd5) ? 4'd0 : digit[3] + 4'd1;
                                if (digit[3] == 4'd5) begin
                                    digit[4] <= (digit[4] == 4'd9) ? 4'd0 : digit[4] + 4'd1;
                                    if (digit[4] == 4'd9) digit[5] <= (digit[5] == 4'd9) ? 4'd0 : digit[5] + 4'd1;
                                end
                            end
                        end
                    end
                    state <= CLOCK;
                end else if (scroll_due) begin
                    scroll_due <= 1'b0;
                    if (scrolling) begin
                        back  <= back - 8'd1;
                        state <= REGS;
                    end
                end else if (shape_due) begin
                    shape_due <= 1'b0;
                    if (cycling) begin
                        shape <= (shape == 3'd5) ? 3'd0 : shape + 3'd1;
                        state <= REGS;
                    end
                end
            end

            // a byte from the serial port
            KEY: begin
                state  <= IDLE;
                escape <= 1'b0;
                was_cr <= !escape && b == 8'h0D;
                if (escape) begin
                    case (b)
                        "0", "1", "2", "3", "4", "5", "6", "7": begin
                            scene <= b[2:0];
                            state <= LOAD;
                        end
                        "c", "C": begin
                            cycling <= 1'b0;
                            shape   <= (shape == 3'd5) ? 3'd0 : shape + 3'd1;
                            state   <= REGS;
                        end
                        "s", "S": begin
                            status    <= !status;
                            in_status <= 1'b0;
                            state     <= SHOW;
                        end
                        "p", "P": begin
                            in_status <= !in_status;
                            status    <= 1'b1;
                            state     <= SHOW;
                        end
                        "f", "F": state <= FONT;
                        "u", "U": begin
                            scrolling <= 1'b0;
                            back      <= back + 8'd1;
                            state     <= REGS;
                        end
                        "d", "D": begin
                            scrolling <= 1'b0;
                            back      <= back - 8'd1;
                            state     <= REGS;
                        end
                        "a", "A": scrolling <= !scrolling;
                        "e", "E": begin
                            scrolling  <= 1'b0;
                            in_status  <= 1'b0;
                            back       <= 8'd0;
                            crow       <= top;
                            ccol       <= MARGIN;
                            fill_at    <= {2'b00, top, 7'd0};
                            fill_count <= {1'b0, rows, 7'd0};
                            state      <= FILL;
                        end
                        "b", "B": begin
                            blanked <= !blanked;
                            state   <= REGS;
                        end
                        "\\": state <= PUT;
                        default: ;
                    endcase
                end else if (b == "\\") begin
                    escape <= 1'b1;
                end else if (b == 8'h0D || (b == 8'h0A && !was_cr)) begin
                    state <= NEWLINE;
                end else if (b == 8'h08 || b == 8'h7F) begin
                    if (in_status ? scol != FIELD : ccol != MARGIN) begin
                        if (in_status) scol <= scol - 7'd1;
                        else           ccol <= ccol - 8'd1;
                        state <= RUB;
                    end
                end else if (b >= 8'h20) begin
                    state <= PUT;
                end
            end

            // 256 rows of text and one of status line, from the pages
            LOAD: begin
                step <= step + 2'd1;
                if (step == 2'd3) begin
                    mem_we    <= 4'b1111;
                    mem_addr  <= n[15] ? {7'b1000000, 3'd0, n[6:0]} : {2'b00, n[14:0]};
                    mem_wdata <= page_q2;
                    n         <= n + 16'd1;
                    if (n == 16'h807F) begin
                        n          <= 16'd0;
                        fresh      <= 1'b1;
                        status     <= scene == 3'd1 || scene == 3'd7;
                        in_status  <= 1'b0;
                        top        <= s_first;
                        back       <= 8'd0;
                        crow       <= s_first + s_rows - 8'd3;
                        ccol       <= MARGIN;
                        scol       <= FIELD;
                        shape      <= 3'd0;
                        cycling    <= scene == 3'd1;
                        scrolling  <= scene == 3'd7;
                        blanked    <= 1'b0;
                        scroll_t   <= {SCROLL_BITS{1'b0}};
                        shape_t    <= {SHAPE_BITS{1'b0}};
                        scroll_due <= 1'b0;
                        shape_due  <= 1'b0;
                        state      <= CLOCK;
                    end
                end
            end

            // the time, as eight characters: hh:mm:ss
            CLOCK: begin
                mem_we   <= 4'b0001;
                mem_addr <= {7'b1000000, 3'd0, CLOCK_AT + {4'd0, n[2:0]}};
                case (n[2:0])
                    3'd0:    mem_wdata <= {28'h0000003, digit[5]};
                    3'd1:    mem_wdata <= {28'h0000003, digit[4]};
                    3'd3:    mem_wdata <= {28'h0000003, digit[3]};
                    3'd4:    mem_wdata <= {28'h0000003, digit[2]};
                    3'd6:    mem_wdata <= {28'h0000003, digit[1]};
                    3'd7:    mem_wdata <= {28'h0000003, digit[0]};
                    default: mem_wdata <= {24'd0, ":"};
                endcase
                n <= n + 16'd1;
                if (n[2:0] == 3'd7) begin
                    n     <= 16'd0;
                    fresh <= 1'b0;
                    state <= IDLE;
                    if (fresh) begin
                        if (scene == 3'd0) card_rst <= 1'b1;        // the reset sets the registers
                        else               state    <= REGS;
                    end
                end
            end

            // all the registers
            REGS: begin
                reg_we <= 1'b1;
                case (n[3:0])
                    4'd0:    begin reg_addr <= 8'h08; reg_wdata <= {blanked, 1'b0, s_res, 4'd0}; end
                    4'd1:    begin reg_addr <= 8'h09; reg_wdata <= s_border; end
                    4'd2:    begin reg_addr <= 8'h18; reg_wdata <= s_cols; end
                    4'd3:    begin reg_addr <= 8'h19; reg_wdata <= rows; end
                    4'd4:    begin reg_addr <= 8'h1A; reg_wdata <= 8'd0; end
                    4'd5:    begin reg_addr <= 8'h1B; reg_wdata <= s_full ? s_top : status ? 8'd16 : 8'd20; end
                    4'd6:    begin reg_addr <= 8'h1C; reg_wdata <= top - back; end
                    4'd7:    begin reg_addr <= 8'h1D; reg_wdata <= cur_shape | {2'b00, in_status, 5'd0}; end
                    4'd8:    begin reg_addr <= 8'h1E; reg_wdata <= in_status ? 8'd0 : crow; end
                    4'd9:    begin reg_addr <= 8'h1F; reg_wdata <= in_status ? {1'b0, scol} : ccol; end
                    4'd10:   begin reg_addr <= 8'h20; reg_wdata <= s_small ? 8'd8 : 8'd16; end
                    default: begin reg_addr <= 8'h21; reg_wdata <= {7'd0, status}; end
                endcase
                n <= n + 16'd1;
                if (n[3:0] == 4'd11) state <= IDLE;
            end

            // A character: one byte, so the cell keeps its colours.
            PUT: begin
                mem_we    <= 4'b0001;
                mem_addr  <= here;
                mem_wdata <= {24'd0, b};
                state     <= SHOW;
                if (in_status) begin
                    if (scol != FIELD_END) scol <= scol + 7'd1;
                end else begin
                    scrolling <= 1'b0;
                    back      <= 8'd0;
                    if (ccol == s_cols - 8'd1 - MARGIN) state <= NEWLINE;
                    else                                ccol  <= ccol + 8'd1;
                end
            end

            RUB: begin
                mem_we    <= 4'b0001;
                mem_addr  <= here;
                mem_wdata <= {24'd0, " "};
                state     <= SHOW;
                if (!in_status) begin
                    scrolling <= 1'b0;
                    back      <= 8'd0;
                end
            end

            // A new line. If its row isn't on the screen yet, it's emptied first. In the status line, the field is.
            NEWLINE: begin
                state <= SHOW;
                if (in_status) begin
                    scol       <= FIELD;
                    fill_at    <= {7'b1000000, 3'd0, FIELD};
                    fill_count <= {9'd0, FIELD_END - FIELD + 7'd1};
                    state      <= FILL;
                end else begin
                    scrolling <= 1'b0;
                    back      <= 8'd0;
                    crow      <= crow + 8'd1;
                    ccol      <= MARGIN;
                    if (below >= rows) begin
                        fill_at    <= {2'b00, crow + 8'd1, 7'd0};
                        fill_count <= 16'd128;
                        state      <= FILL;
                    end
                end
            end

            // Empty cells in the text, or just spaces in the status line
            FILL: begin
                mem_we        <= in_status ? 4'b0001 : 4'b1111;
                mem_addr      <= fill_at;
                mem_wdata     <= empty;
                fill_at[14:0] <= fill_at[14:0] + 15'd1;         // after row 255 comes row 0
                fill_count    <= fill_count - 16'd1;
                if (fill_count == 16'd1) state <= SHOW;
            end

            // The cursor's row has to be on the screen. One row too low: scroll.
            SHOW: begin
                if (away >= rows) top <= crow - rows + 8'd1;
                state <= REGS;
            end

            // The next font: each cell is read, changed and written back.
            FONT: begin
                step <= step + 2'd1;
                if (step == 2'd0) mem_addr <= {2'b00, n[14:0]};
                if (step == 2'd3) begin
                    mem_we    <= 4'b1000;
                    mem_wdata <= {mem_rdata[31:29], mem_rdata[28:26] + 3'd1, mem_rdata[25:0]};
                    n         <= n + 16'd1;
                    if (n[14:0] == 15'h7FFF) state <= IDLE;
                end
            end

            default: state <= IDLE;
        endcase

        // Whatever comes due waits until IDLE gets to it.
        if (next)                   next_due   <= 1'b1;
        if (second_t == SECOND - 1) second_due <= 1'b1;
        if (&scroll_t)              scroll_due <= 1'b1;
        if (&shape_t)               shape_due  <= 1'b1;
    end

endmodule
