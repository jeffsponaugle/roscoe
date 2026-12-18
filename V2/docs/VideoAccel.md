# Roscoe video card: graphics acceleration

**Version 0.2, 18 Dec 2026. Agreed, and written:** a fill and copy engine (a blitter), a mouse pointer, and a way to sprites, for the video card in [VideoCard.md](VideoCard.md). Jeff asked whether these are possible, with the blitter first. **They are,** and they fit easily. A trial showed it first. Jeff agreed the design on 18 Dec 2026, with the HDL written now rather than in phase 11 (Section 8). So phases 3 and 4's HDL in [`fpga/video`](../fpga/video) has the blitter and the pointer since revision 2. It was simulated against models of what they should do, and built with Vivado (Sections 1 and 7). Nothing has run on hardware yet. V4 needs no change.

**Short answers:**

| Question | Answer | Section |
|---|---|---|
| Can the card have a blitter? | Yes. It fills, copies, and turns 1-bit pictures such as fonts into colour. Source and destination each have their own address and pitch. It has all 16 raster operations, a key colour and see-through text, and keeps a queue of 16 blits. | 2 |
| How fast is it? | It clears a 1024 x 768 screen at 16 bits per pixel in 1.1 ms, and scrolls one in 2.3 ms. The 68030 alone needs 123 to 147 ms to clear it. A character from a font takes 1.75 us. | 2.6 |
| Does it slow the picture or the 68030? | No line of the screen came late in any simulation, with the screen at its most demanding. While blits ran, a 68030 read of graphics memory waited 2.4 us at most, with a stand-in for the DDR3 controller that stalls for 3 us now and then. V4 waits 15 us before a bus error. | 2.7 |
| A mouse pointer? | Yes: 64 x 64 pixels, with 14 colours of its own, see-through pixels and pixels that invert the screen. It goes over text and graphics, and one longword write moves it, at the next vertical blank. | 3 |
| Sprites? | Through the blitter first: a 32 x 32 sprite with a key colour takes about 5 us to draw. Hardware sprites, if a program ever needs them, would build on the pointer. | 4 |
| Does it all fit? | Yes. With the blitter and the pointer, the card uses 12.8 % of the FPGA's LUTs and 50 of its 135 block RAMs, against 9.2 % and 44 before, and meets its timing. | 5 |
| What changed? | The card's memory window has two new areas, for the new registers and the pointer's picture. VERSION is 2, and the interrupt registers have a bit for "a blit is done". V4 doesn't change. | 6 |

Jeff agreed the decisions in Section 8 on 18 Dec 2026.

## 1 The HDL

**It's in [`fpga/video`](../fpga/video),** written afresh after the trial, as decision 14 of VideoCard.md asks:

| File | What it is |
|---|---|
| [`blitter.v`](../fpga/video/blitter.v) | The blitter (Section 2) |
| [`pointer.v`](../fpga/video/pointer.v) | The pointer (Section 3) |
| [`gfxmem.v`](../fpga/video/gfxmem.v), revision 2 | Graphics memory, with a third port for the blitter and a new write path (2.5) |
| [`videocard.v`](../fpga/video/videocard.v), revision 2 | The card's logic for phases 3 and 4, with the new areas of the memory window and the new parts |
| [`slotregs.v`](../fpga/video/slotregs.v), [`card_top.v`](../fpga/video/card_top.v), revision 2 | Phase 4: the interrupt's bit 2, and VERSION 2 |
| [`gfx_test_top.v`](../fpga/video/gfx_test_top.v), `player_main.v`, `player_report.v`, `player_serial.v`, revision 2 | Phase 3's test: blits in half of the memory test's rounds, and the key p for the pointer (VideoCard.md 15.3) |
| `gen-gfx-data.ps1`, `gen-card-data.ps1`, revision 2 | The test's report with the key p, the pointer's picture and colours for phase 3, and the card's page with logic version 2 |
| `tb_blit.sv` | Checks the blitter against a model of every blit, with the screen running and the 68030 busy. It uses phase 3's stand-in for the DDR3 controller. |
| `tb_blit_ddr3.sv` | Times the blitter with AMD's real DDR3 controller and the DDR3 chip's model |
| `tb_pointer.sv` | Checks every pixel of the picture against a model of the pointer |
| `tb_gfxmem.sv`, `tb_videocard.sv`, `tb_gfx_test.sv`, `tb_ddr3.sv`, `tb_slot.sv`, revision 2 | The earlier benches, with the blitter's port, the new areas, the key p, and the interrupt's bit 2 |

[`check-video.ps1`](../fpga/video/check-video.ps1) runs them all with phases 3 and 4, and builds both (Section 7). The bitstreams are dated 18 Dec 2026. Those of 17 Dec are revision 1, without the blitter and the pointer.

**The trial** came first: a set of sketches written to answer Jeff's question, simulated and built into the whole card. They're in the notes of the session that wrote this, not in the repository. The repository's HDL differs from them in small ways, listed in 7.3. The figures in this document are the repository's own, unless they say otherwise.

## 2 The blitter

### 2.1 What it does

| Operation | Its source | What it writes |
|---|---|---|
| **FILL** | none | FG, or FG combined with what's there |
| **COPY** | another area of graphics memory | the source, or the source combined with what's there. It can leave out the source's pixels of one colour, KEY. |
| **EXPAND** | a 1-bit picture: a font, an icon's mask, a pattern | FG for each 1 bit and BG for each 0 bit, or FG alone, leaving the 0 bits' pixels as they were |

* **Both pixel sizes:** 8 and 16 bits.
* **Any rectangle:** up to 4,096 bytes across (4,096 pixels at 8 bits, 2,048 at 16) and 65,535 rows. Every address is a byte's, so a rectangle can start and end anywhere.
* **Pitches are signed,** 24 bits. A negative pitch walks up through memory, which draws a picture upside down.
* **Overlapping copies come out right,** as if the source had been copied somewhere else first, whenever source and destination have the same pitch: scrolling up, down, left or right, by any amount. The blitter chooses the order of the rows from the two addresses and the pitch's sign, and reads each row whole before it writes it.
* **At 16 bits per pixel** the destination's address and pitch must be even, and for COPY the source's too. EXPAND's source is bits, so any byte will do.
* **A blit that breaks a rule is refused:** STATUS says so, DONE counts it, and its interrupt comes as for any other.
* **Addresses are offsets in graphics memory,** as START's are: 0x000000 is 0x5000_0000 to the 68030. They're 24 bits, so a blit that runs off the end of the 16 MB wraps round to the start. The 68030 sees only the first 14 MB.
* **Before a blit starts,** every write the 68030 made before its GO has gone to the DDR3, and so have the blitter's own. A blit sees everything drawn before it.

### 2.2 Raster operations

GO's bits 7-4 choose how the source (S: FG for FILL, the source's pixel for COPY, FG or BG for EXPAND) combines with the destination's pixel (D). The codes are X11's ([the X protocol](https://xorg.freedesktop.org/archive/X11R7.7/doc/xproto/x11protocol.html), CreateGC's function), so a graphics library can pass them straight through.

| Code | Result | Name | Code | Result | Name |
|---|---|---|---|---|---|
| 0 | 0 | clear | 8 | NOT (S OR D) | nor |
| 1 | S AND D | and | 9 | NOT (S XOR D) | equiv |
| 2 | S AND NOT D | and reverse | 10 | NOT D | invert |
| **3** | **S** | **copy: the usual one** | 11 | S OR NOT D | or reverse |
| 4 | NOT S AND D | and inverted | 12 | NOT S | copy inverted |
| 5 | D | no-op | 13 | NOT S OR D | or inverted |
| **6** | **S XOR D** | **xor: rubber bands, and a cursor drawn twice goes away** | 14 | NOT (S AND D) | nand |
| 7 | S OR D | or | 15 | 1 | set |

* **They act on every bit,** so at 8 bits per pixel they act on palette indexes, not colours.
* **The destination is read only when the code needs it.** Codes 0, 3, 12 and 15 don't read it, so they're quicker: a FILL or an EXPAND with one of them takes half the time.

### 2.3 Registers

In the card's memory window, 32 bits wide. They keep their values after a GO, so a blit only needs what has changed since the last one.

| Address | Name | Bits | What |
|---|---|---|---|
| 0x50E5_0000 | SRC | 23-0, 26-24 | The source's first byte. For EXPAND, bits 26-24 say which bit of that byte is its first pixel: 0 for bit 7. |
| 0x50E5_0004 | SPITCH | 23-0 | Bytes from one source row to the next, signed |
| 0x50E5_0008 | DST | 23-0 | The destination's first byte |
| 0x50E5_000C | DPITCH | 23-0 | The same for the destination |
| 0x50E5_0010 | SIZE | 31-16, 12-0 | Rows, and pixels across |
| 0x50E5_0014 | FG | 15-0 | FILL's colour, and EXPAND's for 1 bits. At 8 bits per pixel, FG, BG and KEY use bits 7-0. |
| 0x50E5_0018 | BG | 15-0 | EXPAND's colour for 0 bits |
| 0x50E5_001C | KEY | 15-0 | The colour COPY leaves out, when GO's bit 9 asks |
| 0x50E5_0020 | GO | 11-0 | **Writing its last byte, at 0x50E5_0023, queues a blit,** made of the registers as they are. So a longword write does it, and so does a word write at 0x50E5_0022, or bytes written one at a time, the last at 0x23. Bits 1-0: the operation, 0 FILL, 1 COPY, 2 EXPAND, and 3 is refused. 7-4: the raster operation. 8: 16 bits per pixel. 9: COPY leaves out KEY. 10: EXPAND leaves 0 bits' pixels alone. 11: interrupt when this one is done. Reading gives the last value written. |
| 0x50E5_0024 | STATUS | 4-0, 8-10 | 4-0: places free in the queue, 0 to 16. 8: busy, with a blit under way or waiting. 9: a GO came while the queue was full, and was lost. 10: a blit was refused. Write 1 to bit 9 or 10 to clear it. |
| 0x50E5_0028 | DONE | 31-0 | Counts the blits finished or refused since the last reset |

The rest of 0x50E5_0000-0x50E5_00FF reads 0 and ignores writes.

**V4's reset** clears the registers, the queue and DONE, and stops a blit part way. The stopped blit isn't counted.

### 2.4 Using it

* **Before each GO, make sure the queue has room.** STATUS bits 4-0 say how many places are free. Only a GO makes that number smaller, so software can read STATUS once, send that many blits, and read it again only when they're used up. A GO into a full queue is lost: STATUS bit 9 records that it happened.
* **To know when a blit is done:** DONE counts up, STATUS bit 8 goes low when the queue is empty and the last blit is over, or GO's bit 11 asks for an interrupt. The interrupt comes on the card's line (VideoCard.md Section 9), as bit 2 of INT_STAT, and INT_EN's bit 2 lets it through.
* **Leave an area alone while a blit that uses it waits or runs.** The 68030 may read or write any other part of graphics memory meanwhile. Reading an area while a blit writes it gives old pixels, new ones, or a mix.
* **The screen shows a blit as it happens,** so a large one can tear. Draw into a hidden page and flip START, or blit during the vertical blank.
* **Fonts and pictures for EXPAND and COPY have to be in graphics memory.** The blitter can't read V4's memory, nor the text mode's fonts.

```text
BLT     equ     $50E50000           ; the blitter's registers
SCREEN  equ     $200000             ; START, an offset in graphics memory: 1024 x 768, 16 bits per pixel
PITCH   equ     2048

room:   move.l  BLT+$24,d0          ; STATUS
        andi.w  #$1F,d0             ; places free in the queue
        beq.s   room                ; none: wait
        rts

; scroll a 600 x 400 window at 100, 50 up by 16 lines, then clear the 16 lines at its foot
        bsr     room
        move.l  #SCREEN+66*PITCH+200,BLT+$00    ; SRC: 16 lines down
        move.l  #PITCH,BLT+$04                  ; SPITCH
        move.l  #SCREEN+50*PITCH+200,BLT+$08    ; DST
        move.l  #PITCH,BLT+$0C                  ; DPITCH
        move.l  #$01800258,BLT+$10              ; SIZE: 384 rows of 600 pixels
        move.l  #$131,BLT+$20                   ; GO: COPY, raster operation 3, 16 bits per pixel
        bsr     room
        move.l  #SCREEN+434*PITCH+200,BLT+$08   ; DST: the last 16 lines
        move.l  #$00100258,BLT+$10              ; SIZE: 16 rows of 600 pixels
        move.l  #$0000,BLT+$14                  ; FG: black
        move.l  #$130,BLT+$20                   ; GO: FILL
```

A character from a font of 8 x 16 cells, 16 bytes each, is an EXPAND: SRC at the character's first byte, SPITCH 1, SIZE 16 rows of 8, and GO $132, or $532 to leave the background as it was. Between characters, only SRC and DST change: three longword writes each.

### 2.5 Inside

**It shares the DDR3 through `gfxmem.v`,** which gets a third port. The order of VideoCard.md 6.1 stays, and the blitter comes last:
1. a line fetch that has waited 10 us;
2. the 68030's queued writes;
3. a read from the 68030, once every write that came before it has gone to the controller;
4. a line fetch;
5. the blitter's reads and writes.

**The new write path.** Revision 1 of `gfxmem.v` handed a write's data and its command to the controller together, which is all the 68030 needs. The blitter can write a block of 16 bytes every clock, so revision 2 hands over each block's data first, and sends its command after it from a list of up to 8. Write commands go before anything else, and a read or a line fetch waits until every write taken before it has had its command sent, so nothing overtakes a write. The 68030's read buffer is emptied whenever the blitter writes the block it holds.

**Batches.** A blit is cut into batches of whole rows: as many as fit into two buffers of 8 KB each, one for the source and one for the destination. A batch's rows are all read, then all written. Long runs of reads and of writes keep the DDR3's turnarounds few. A screen-wide row at 16 bits per pixel is 2 KB, so a batch holds three or four.

**The data path** handles a block of 16 bytes each clock, at 100 MHz: 1.6 GB/s, as much as the DDR3 can move. It has five stages:
1. the buffers are read;
2. the source's block goes into a window of two blocks;
3. the window is shifted so that the source's bytes line up with the destination's, for any two addresses;
4. EXPAND picks its 16 bits and turns them into pixels, or COPY compares its pixels with KEY;
5. the raster operation, and a mask of the bytes to write: those inside the rectangle, minus keyed and see-through pixels.

**The queue** holds 16 blits, each a copy of the registers at its GO. Two DSP blocks work out where a bottom-to-top copy starts: the address plus the rows times the pitch.

**V4's reset** stops a blit at once. The blitter waits for the reads it has already asked for, a few microseconds, and drops the writes it hasn't handed over.

### 2.6 How fast

Measured in simulation, with the screen showing 1024 x 768 at 16 bits per pixel all the while, in two ways:
* **with AMD's controller** and the DDR3 chip's model, which have its refresh, its banks and rows, and its turns between reads and writes. The blits were of 64 KB, and their times are scaled up to a whole screen.
* **with phase 3's stand-in** for the controller, in `tb_blit.sv`. It answers reads later than the real one, and has no refresh or banks. Its times are within 10 % of the real controller's.

| Blit | AMD's controller | The stand-in | The 68030 alone |
|---|---|---|---|
| Clear a 1024 x 768 screen at 16 bits per pixel: 1.5 MB | 1.1 ms | 1.04 ms | 123 to 147 ms |
| Scroll it up or down: a COPY of 1.5 MB | 2.3 ms | 2.44 ms | about 0.4 s |
| Scroll it left by a pixel | 2.3 ms | 2.50 ms | |
| XOR over it | 2.3 ms | 2.49 ms | |
| EXPAND a 1-bit picture over it | 1.2 ms | 1.20 ms | |
| A 16 x 16 square at 8 bits per pixel | | 0.44 us | |
| A 16 x 16 square at 16 bits per pixel, one after another, DST and GO for each | 0.84 us | | |
| A 32 x 32 sprite at 16 bits per pixel, with a key colour | | 4.7 us | |
| A character, 8 x 16 at 16 bits per pixel, from a font | 1.75 us | 1.74 us | at least 24 us |

* **AMD's controller's blits** were of 64 KB, in `tb_blit_ddr3.sv`: a FILL took 45.9 us, a COPY 96.3, an EXPAND 51.1, with the screen on. A whole screen is 24 times as much.
* **With the screen off,** AMD's controller was 6 to 9 % faster: a fill at 1,520 MB/s, and copies at 1,470, counting each byte read and each byte written.
* **The 68030's figures** are from VideoCard.md 8.3 and 6.3, bus time alone: 5 or 6 clocks for each longword written, and for a scroll, about 11 more to read it.
* **COPY and the raster operations that read the destination** move each byte twice, so they take twice as long as a FILL.
* **Small blits pay a fixed cost** for each row and each blit. A character's 16 rows of one block each take 1.75 us, where the bytes alone would take 0.2 to 0.3. That's still about 14 times as fast as the 68030 drawing it, and the 68030 only sends three longwords. A later revision could cut it (Section 9).
* **A text console in graphics mode** at 1024 x 768 has 128 x 48 characters. Redrawing all 6,144 takes about 11 ms. A scroll is one COPY and one FILL.

### 2.7 The screen and the 68030 while it works

* **No line came late** in either bench. `tb_blit.sv` sent 674 blits, with the stand-in answering irregularly and stalling for 3 us now and then. `tb_blit_ddr3.sv` ran its blits with AMD's controller through 36 lines of the picture, all that its 0.75 ms of simulated time had room for.
* **The longest line fetch** took 1.9 us with AMD's controller, and 4.9 us with the stand-in, its stalls included. A line lasts 20.7 us at 1024 x 768, and its fetch becomes urgent after 10.
* **A 68030 read of graphics memory** waited 2.4 us at most for the card's answer while blits ran, as WAIT_MAX would count it, with the stand-in and its stalls of 3 us. (The trial's bench saw 1.2 us at most; a read that meets a stall waits for it.) That's about 39 of the slot's clocks, and V4's bus error comes after 240 (VideoCard.md 6.3). The blitter never takes the DDR3 while the 68030 waits: a read waits only for what is already on its way to the controller, and for a line fetch that's late.

## 3 The mouse pointer

### 3.1 What it is

* **A picture of 64 x 64 pixels,** 4 bits each, that the card lays over the screen in every mode, text or graphics.
* **Pixel values:** 0 is see-through; 1 to 14 are colours from the pointer's own table, 24 bits each; 15 inverts the screen's colour, so the pointer shows on any background.
* **Its position is signed,** so it can hang off any edge of the screen. The picture's top left pixel goes where POS says. Software subtracts the hot spot from the mouse's position.
* **POS and CTRL act at the next vertical blank,** as START does, so the pointer never tears. One longword write moves it in X and Y together.
* **The picture and the colours act at once.** Change them while the pointer is hidden, or accept one frame with a part-changed pointer.

### 3.2 Registers

| Address | Name | What |
|---|---|---|
| 0x50E5_0100 | POS | 31-16: Y, 15-0: X, both signed, of the picture's top left pixel. The card uses the low 12 bits of each, so each can be from -2,048 to 2,047. |
| 0x50E5_0104 | CTRL | Bit 0: show the pointer. It's in the byte at 0x50E5_0107, which a longword write includes. |
| 0x50E5_0140-0x50E5_017F | COLOURS | 16 longwords, 0x00RRGGBB, for pixel values 0 to 15. Only 1 to 14 are used. |
| 0x50E6_0000-0x50E6_07FF | IMAGE | 64 rows of 32 bytes. Each byte holds two pixels, the left one in bits 7-4. |

The rest of 0x50E5_0100-0x50E5_01FF reads 0 and ignores writes. V4's reset hides the pointer and puts it at 0, 0. The colours and the image are 0 until they're written. (Phase 3's test starts with a picture and colours of its own.)

### 3.3 Inside

* **Seven stages** on the pixel clock work out the pointer's pixel beside `gfxmode.v`'s seven, and an eighth lays it over the picture. So the picture, DE and the syncs leave the card one pixel clock later than in revision 1: 15 to 40 ns, which no display can see.
* **The image and the colours are in block RAM with a port for each clock,** as the palette is. Nothing on the pixel clock reads a register written on the 68030's.
* **POS and CTRL cross to the pixel clock at the vertical blank** with the same handshake as the card's registers.

## 4 Sprites

**With the blitter, now.** A sprite is a keyed COPY from a sheet of sprites in graphics memory. To move it, the background is saved first with a plain COPY and put back afterwards. Each sprite then costs three blits a frame: about 15 us for 32 x 32 at 16 bits per pixel. 100 such sprites take about 1.5 ms of a frame's 16.7. Or a game redraws its whole scene in a hidden page each frame and flips START: then the sprites need no saving.

**In hardware, later, if a program needs it.** Two ways, both estimates that weren't built:
* **Several pointers:** copies of `pointer.v` with a priority order. Each 64 x 64 sprite at 4 bits per pixel needs a block RAM and about 250 LUTs, like the pointer. Eight would take about 2,000 LUTs and 8 or 9 block RAMs. Simple, but few sprites, each of a fixed size.
* **A line engine,** as games consoles have: during each line, it draws the next line's sprites into a line buffer from pictures in block RAM. At 1024 x 768 it would have time for about 2,000 sprite pixels a line, about 30 sprites of 64 pixels across. More logic: about 2,000 to 3,000 LUTs, and 4 to 8 block RAMs.

**Recommended:** the blitter for sprites, and the pointer for the one thing that has to follow the mouse without delay. Hardware sprites only for a program that needs them.

## 5 Size and timing

From `check-video.ps1 -Phase 4`'s build of the card, revision 2, with the slot's logic, AMD's DDR3 controller and Project F's HDMI output, placed and routed by Vivado 2026.2 for the Pt's XC7A100T-2:

| | Revision 1 | Revision 2, with the blitter and pointer | Of the FPGA |
|---|---|---|---|
| LUTs | 5,848 (9.2 %) | 8,127 (12.8 %) | 63,400 |
| Flip-flops | 5,757 (4.5 %) | 7,805 (6.2 %) | 126,800 |
| Block RAM (36 Kb) | 44 | 50 (37 %) | 135 |
| DSP blocks | 0 | 2 | 240 |

| Part | LUTs | Flip-flops | Block RAM | DSP |
|---|---|---|---|---|
| The blitter | 1,877 | 1,681 | 4: two 8 KB buffers | 2 |
| `gfxmem.v`, revision 2 against 1 | 466, against 285 | 623, against 519 | 2, as before | 0 |
| The pointer | 283 | 226 | 2: the image, and the colours | 0 |

The trial's build came out within 20 LUTs of these.

* **Timing is met.** The card's own clock has 1.4 ns to spare at 100 MHz (revision 1: 2.2). Its slowest path is still the slot's write into text memory, not the blitter: a wire of 7.5 ns from the slot's logic to the farthest of the text memory's 32 blocks, which the larger design spreads further. The pixel clock has 7.2 of its 15.4 ns at 65 MHz.
* **Phase 3's test** has its own build, 9,442 LUTs with the logic that plays the 68030. There the slowest path is the DDR3 controller's reset, on its way to the blitter's registers: a wire of 7.9 ns, with 0.9 ns to spare. If a later change makes that tight, the blitter can take the reset through a register of its own.
* **The slot's pins** are as fast as in revision 1: from AS at its pin to the pins it releases, 3.9 to 10.8 ns, where `card.xdc` allows 12.
* **Vivado's clock-crossing report** has nothing new but the pointer's position and its show bit, 25 bits that cross at the vertical blank with the same handshake as the card's other registers.
* **Vivado notes** that the blitter's two DSP blocks have no output register. They work out where a copy from the bottom up starts, once a blit, and the timing is met without one. `check-video.ps1` expects that note, and fails on any other.

## 6 What changed in the card

These changed in VideoCard.md (version 0.13) and in `fpga/video`:
* **The memory window (11.1)** has two new areas, which read 0 before: the blitter's and the pointer's registers at 0x50E5_0000-0x50E5_01FF, and the pointer's image at 0x50E6_0000-0x50E6_07FF.
* **The registers (11.2):** 40-5F, set aside for the engine, stay free, because its registers are 32 bits wide in the memory window. INT_EN and INT_STAT have bit 2, "a blit is done". VERSION is 2.
* **The HDL:** the files in Section 1. Phases 3 and 4 have new revisions, with their benches, and new bitstreams.
* **Phase 3's test (VideoCard.md 15.3):** in half of its rounds, the memory test has the blitter invert what it wrote before reading it back, and the key p shows the pointer, bouncing round the screen.
* **The build plan (15):** phase 11 was "5-clock cycles, then the fill and copy engine". It's now "5-clock cycles, then the blitter and the pointer through the slot".

## 7 The checks

### 7.1 The benches

`check-video.ps1 -Phase 3` and `-Phase 4` run them, beside the earlier benches (VideoCard.md 14.3 and 14.4):

| Bench | What it covers | Result |
|---|---|---|
| `tb_blit` | The blitter and `gfxmem.v`, with phase 3's stand-in for AMD's controller and the screen at 1024 x 768 x 16 all the while. Timed blits (2.6); 655 random ones, with every operation, both pixel sizes, all 16 raster operations, the key, see-through EXPAND, negative pitches and copies over themselves; a full queue and a lost GO; refused blits; the interrupt; GO written a byte at a time; V4's reset in the middle of a blit. Meanwhile the 68030 reads and writes graphics memory at random. After every group of blits, the bench compares graphics memory with its model: the rows written, and now and then all 4 MB that blits may touch. | 674 blits, and the 68030's 1,169 writes and 1,205 reads, all right. No line came late. |
| `tb_blit_ddr3` | The blitter with AMD's real controller and the DDR3 chip's model: the times in 2.6, with the screen off and then on, and a copy over itself whose result depends on the order of the reads and writes | The copy read back right. 36 lines of the picture during the blits with the screen on, none late; the longest line fetch 1.9 us. |
| `tb_pointer` | The pointer, against a model of every pixel: at 640 x 480 over graphics and over text, and at 1024 x 768; at places off every edge; POS written in the middle of a frame; the 68030 reading it back and writing a byte of a colour; V4's reset | 2,022,651 pixels right: 56,722 of them in a colour of the pointer's, and 4,011 inverted |
| `tb_slot` | The card in a V4 slot, as for phase 4, now also with a FILL that asks for an interrupt, GO by longword, word and bytes, the registers, colours and picture read back, and V4's reset | 4,761 reads compared, all right. The FILL's interrupt reached the 68030 0.34 us after its GO. |
| Phase 3's other benches | `tb_gfxmem`, `tb_videocard`, `tb_gfx_test`, `tb_gfx_hdmi` and `tb_ddr3`, with the blitter's port, the new areas of the memory window, the picture a clock later, the key p, and the memory test's rounds with the blitter | All pass (VideoCard.md 14.3). `tb_gfx_test` ran 100 whole rounds of the memory test with the blitter, all right, and compared 22,270 of the pointer's pixels. |

### 7.2 Planted faults

`faults.ps1`, in the notes, planted 30 mistakes in copies of the repository's files, one at a time, and ran the bench that should catch each. **It caught all 30.**
* **17 in the blitter and `gfxmem.v`,** caught by `tb_blit`: among them two bits of the raster operation swapped, a copy from the bottom up that starts at the destination's first row, a key compared on its low byte, a queue that's full at 15, GO queued by a write to any of its bytes, V4's reset leaving DONE as it was, and a blitter write that leaves the 68030's read buffer as it was.
* **8 in the pointer,** caught by `tb_pointer`: among them the pixels of a longword in the wrong order, value 15 shown as a colour, POS acting at once, a pointer 128 pixels wide, an X that isn't signed, and its colour a clock early.
* **5 in the slot's files,** caught by `tb_slot`: INT_STAT's bit 2 never set, VERSION still 1, the blitter's interrupt not wired to the registers, any byte of CTRL setting it, and the pointer's picture answering over 4 KB.

Each was caught within two minutes of starting, by a check that names what went wrong. The three benches pass without a fault. The whole run takes 12 minutes, three at a time.

### 7.3 What the checks caught

**While the repository's HDL was written:**
* **Phase 3's report** put one frame's figures under the wrong screen when another screen was picked during the vertical blank. Moving the pointer at the start of the blank had widened that window, and `tb_gfx_test` hit it. `player_report.v` now settles which screen a frame showed as the blank starts.
* **Vivado found** that two bits of each queued blit, GO's bits 3-2, mean nothing, and that the top 17 bits of the two multiplies were never used. Both were taken out.

**What changed from the trial,** besides being written afresh:
* GO queues a blit only when its last byte is written, so a write of bits 11-8 alone doesn't start one.
* V4's reset clears DONE. The trial kept its count.
* The rest of each register area reads 0. The trial's registers repeated every 64 bytes, and the pointer's every 128.
* POS uses 12 bits each of X and Y.
* A line fetch that isn't urgent waits, as the 68030's reads do, until every write taken before it has had its command sent.

**In the trial's sketches,** found by review and by the benches before they passed:
* A copy with a negative pitch went the wrong way round over itself. The rule now looks at the pitch's sign (2.1).
* An odd address at 16 bits per pixel would have split pixels. Such blits are now refused.
* The 68030's read buffer could have kept a block that the blitter had just written, when the 68030's read was already on its way. It now drops it.
* The pointer's colour table was first in distributed RAM, read on the pixel clock. Vivado's clock-crossing report flagged 24 bits as critical, so it moved to block RAM, as the palette is.
* The first bench sent GOs faster than the queue emptied, without looking at STATUS, and so lost some, as designed. Software has to look (2.4), and the bench now does.
* The real controller's bench first timed its blits "with the screen" in the 35 blank lines at the top of a frame, where no lines are fetched. It now starts them just before the first visible line.

**The trial's own checks:** its benches ran 702 blits and checked 1,666,179 pixels of the pointer, and they caught all 20 of the faults planted in its sketches.

## 8 Decisions

| # | Decision | Status |
|---|---|---|
| A1 | The blitter as in Section 2: FILL, COPY and EXPAND, X11's raster operations, a key colour, see-through EXPAND, a queue of 16, an interrupt | **Agreed 18 Dec 2026** |
| A2 | Its registers and the pointer's in the memory window, 32 bits wide, at 0x50E5_0000, rather than the byte registers 40-5F. Each register then takes one longword write, and GO is one cycle. | **Agreed 18 Dec 2026** |
| A3 | The pointer as in Section 3: 64 x 64, 4 bits per pixel, 14 colours, see-through and inverting pixels | **Agreed 18 Dec 2026** |
| A4 | Sprites through the blitter for now, and hardware sprites only when a program needs them | **Agreed 18 Dec 2026** |
| A5 | When: in phase 11, as the build plan had it, or sooner, as new revisions of phases 3 and 4's HDL, simulated now so that the card's first PCB can run it. Nothing on the PCB depends on it. | **Agreed 18 Dec 2026: sooner.** Written the same day (Section 1). |
| A6 | "A blit is done" as bit 2 of INT_EN and INT_STAT, on the card's one interrupt line, and VERSION 2 | **Agreed 18 Dec 2026** |

VideoCard.md records them as its decision 18.

## 9 Limits and open points

* **Simulation only.** The real controller's timing is AMD's model's. Nothing has run on hardware.
* **Revision 2's routed netlist wasn't simulated.** Phase 3's revision 1 was, once, from its pins (VideoCard.md 14.3). The benches simulate the HDL itself.
* **Small blits pay a fixed cost** of about 10 clocks a row. Rows of one or two blocks, such as characters, could go faster by reading and writing several rows in one go. That's a later improvement.
* **No line drawing, scaling, rotation or transparency.** Lines would be the next thing to add, if software needs them: about 500 LUTs, by estimate.
* **No copies from V4's memory.** Pictures still come in through the slot: 6.4 MB/s when the 68030 copies them from DRAM, 10.7 MB/s at most (VideoCard.md 8.3). EXPAND helps with 1-bit pictures, which are 16 times smaller than at 16 bits per pixel.
* **A blit can wrap past 16 MB,** and can write the DDR3 above 14 MB, which the 68030 can't see. Both are harmless, and software can avoid them.

## Sources

* **The card:** [VideoCard.md](VideoCard.md), and the HDL of phases 3 and 4 in [`fpga/video`](../fpga/video), revision 2 (Section 1).
* **The DDR3:** AMD's controller and the DDR3 chip's model, as `check-video.ps1` makes them from [`ddr3_pt.prj`](../fpga/video/ddr3_pt.prj).
* **The raster operations:** the [X Window System protocol](https://xorg.freedesktop.org/archive/X11R7.7/doc/xproto/x11protocol.html), X11R7.7: CreateGC's function, and its codes in Appendix B.
* **Sizes, timing and speeds:** `check-video.ps1`'s builds and simulations of revision 2, on 18 Dec 2026 (Sections 2.6, 2.7, 5 and 7), and the trial's where they say so.

## History

| Version | Date | Change |
|---|---|---|
| 0.1 | 17 Dec 2026 | First version, as Jeff asked: whether a blitter, a mouse pointer and sprites are possible. A trial of the blitter and the pointer was simulated and built into the whole card. Six decisions for Jeff (Section 8). |
| 0.2 | 18 Dec 2026 | **Agreed and written.** Jeff agreed A1-A6, with the HDL now. It's in `fpga/video` as revision 2 of phases 3 and 4 (Section 1), and the figures are now the repository's own: speeds (2.6, 2.7), size and timing (5), the benches and 30 planted faults (7). Changed from the trial: GO queues a blit when its last byte is written; V4's reset clears DONE; the rest of each register area reads 0; POS uses 12 bits each of X and Y; line fetches wait for write commands as reads do (2.3, 3.2, 2.5, 7.3). Section 6 says what changed in the card, and Section 9 no longer says that the interrupt's bit 2 wasn't simulated: `tb_slot` checks it. |
