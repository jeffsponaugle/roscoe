# Roscoe video card

**Version 0.15, 18 Dec 2026. The design of a video card for V4's expansion slots.** Jeff has agreed every design decision in Section 16, and no question is open there: Jeff has all three Alchitry boards, and the Hd's 3D model and TI's data sheets for the three LVTH parts are in. Graphics acceleration, a blitter and a mouse pointer, was agreed on 18 Dec 2026 and is designed in [VideoAccel.md](VideoAccel.md). Phases 3 and 4's HDL has it since revision 2. The HDL for all four bench phases is written, in [`fpga/video`](../fpga/video): an HDMI test (15.1), the text engine (15.2), the DDR3 with the graphics modes (15.3), and the card's logic for the slot, with a test of the Br's pins (15.4). The card's pin list is settled ([`card_pins.csv`](../fpga/video/card_pins.csv)). Phase 5, the PCB, has started: [VideoCardPCB.md](VideoCardPCB.md) has the parts, every connection, a check for the schematic and the layout's rules, but the schematic isn't drawn yet. The card carries the three Alchitry boards Jeff chose:
* a **Pt**, with the FPGA and 256 MB of DDR3 memory;
* an **Hd** on top of it, for the HDMI output;
* a **Br V2** underneath, which joins them to the card's PCB.

It gives the 68030 a text mode (80 x 25, and larger) with hardware scrolling, a cursor and a status line, graphics at 640 x 480, 800 x 600 and 1024 x 768 in 8 or 16 bits per pixel, a blitter that fills and copies, a mouse pointer, and a refresh interrupt at every vertical blank. **V4 needs no change for it,** in hardware, HDL or CPLDs.

The design was checked against numbers as it went: the slot's wiring and timing, the Pt's pins, a trial build of the card's FPGA, and a simulation of the card in a slot, with V4's own HDL as the mainboard (Section 14). No results from hardware are in yet.

**Short answers:**

| Question | Answer | Section |
|---|---|---|
| Is there a library for the HDMI output? | Yes. Use Project F's, which Jeff has downloaded: MIT licence, SystemVerilog, any resolution. It works in the trial build and in all three bench tests, so far only in simulation. | 10 |
| 800 x 600 and 1024 x 768? | Yes, both, in 8 or 16 bits per pixel. Phase 3's test shows them all (15.3). It takes 11 % of the FPGA's logic and meets its timing. The slot limits how fast the 68030 can draw, not the resolution. | 8 |
| Can text scroll without being moved? | Yes. The text memory holds 256 rows, and one register says which of them is at the top of the screen. | 7.3 |
| Is there a text cursor? | Yes, drawn by the card. Registers set where it is, and whether it's on or off, a block or an underline, blinking or steady. | 7.4 |
| Can a status line stay put while the text scrolls? | Yes, up to eight rows of it, under the text. They have a memory of their own, so scrolling never touches them. | 7.5 |
| A font flash, or fonts loaded by the 68030? | Loaded, into memory inside the FPGA, with a default font already there at power-up. A parallel flash needs 27 pins, and 16 are spare. | 7.6 |
| Can the 68030 disturb the picture? | No. Each line is fetched from DDR3 a whole line early, and has priority if it runs late. | 6 |
| How long can a 68030 read take? | With phase 4's logic in a simulated slot, 6 or 7 clocks for registers and text, and 6 to 15 for graphics. 29 (1.8 us) in the worst case that the trial could force. V4 allows 240. | 6.3 |
| How does the refresh interrupt arrive? | On nEXP_IRQ3 (slot pin A24): level 3, vector 0xB4. | 9 |
| Can the card fill and copy for the 68030? | Yes, with a blitter, and it has a mouse pointer too ([VideoAccel.md](VideoAccel.md)). Agreed and written on 18 Dec 2026, in phases 3 and 4's revision 2. In simulation, the blitter clears a 1024 x 768 screen at 16 bits per pixel in 1.1 ms, where the 68030 needs 123 or more. | 8.3 |

Section 16 lists the decisions. None is open.

**Clocks and edges.** A clock here is one of the 68030's: 62.5 ns at 16 MHz. A cycle's length counts all of its clocks, so 3 is zero wait states. R1, R2 and so on are a cycle's rising clock edges, as in [the FPGA doc](../fpga/Roscoe_FPGA_Redesign.md): R1 is the first that sees AS low.

## 1 The design

```mermaid
flowchart LR
    SLOT(["V4 slot"])
    subgraph PCB["The card's PCB"]
        IN["2 x SN74LVTH162244<br/>address, control in"]
        DAT["2 x SN74LVTH162245<br/>data, both ways"]
        OUT["SN74LVTH125<br/>ACK, DATA_EN, IRQ3"]
    end
    subgraph PT["Alchitry Pt: the FPGA"]
        BUS["Slot interface<br/>100 MHz"]
        REG["Registers"]
        TXT["Text cells, fonts, palette<br/>block RAM"]
        WF["Write queue<br/>16 longwords"]
        RB["Read buffer<br/>16 bytes"]
        ARB["Arbiter and<br/>DDR3 controller"]
        LB["Two line buffers<br/>block RAM"]
        PIX["Pixel pipeline<br/>25.2, 40 or 65 MHz"]
        TMDS["HDMI encoders,<br/>serialisers"]
    end
    DDR[("DDR3, 256 MB<br/>on the Pt")]
    HD["Alchitry Hd<br/>micro HDMI"]
    SLOT --> IN --> BUS
    SLOT <--> DAT <--> BUS
    BUS --> OUT --> SLOT
    BUS <--> REG
    BUS <--> TXT
    BUS --> WF --> ARB
    ARB --> RB --> BUS
    ARB <--> DDR
    ARB --> LB --> PIX
    TXT --> PIX --> TMDS --> HD
    REG -- "vertical blank" --> OUT
```

1. **It uses the two windows V4 already decodes for a video card:** 16 MB of 32-bit memory at 0x5000_0000 and 256 bytes of registers at 0x3000_0500 (Section 2.2).
2. **The card ends its own cycles, and can stretch them** (2.3). That's what lets the 68030 read DDR3, which takes longer than a fixed cycle would allow.
3. **Graphics live in DDR3. Text cells, fonts and the palette live in the FPGA's block RAM** (5.1). Text mode therefore doesn't depend on DDR3, and works as soon as the FPGA has loaded.
4. **The screen is fed from line buffers,** so the 68030 and DDR3 can be late without anyone seeing it (6.1).
5. **Writes are queued.** The 68030 never waits for DDR3 when it writes (6.2).
6. **Five translator chips** stand between the 5 V slot and the 3.3 V FPGA (Section 4). The card uses 76 of the Pt's 92 bottom pins, and the other 16 go to a header for a logic analyser.
7. **The catch is height.** The stack stands about 28 mm above the card, and the slots are 20 mm apart. It fits in SLOT1, whose component side faces no other slot, as long as it sits higher than the SIMMs (3.2).

**What the numbers decided:**
* **Text and fonts in block RAM, not DDR3.** Even with 256 rows of text and a status line they take 41 of the FPGA's 135 blocks, and DDR3 stays out of text mode altogether.
* **No font flash.** With a 32-bit data bus there aren't enough pins left for one.
* **A late line fetch overtakes the 68030.** So no program can starve the screen.
* **AS itself releases nEXP_ACK.** The next cycle's first clock edge can come 69 ns after this one ends, which leaves little time for a state machine to notice.

## 2 The slot

From [`schematic/RoscoeMainboardV4Final.net`](../schematic/RoscoeMainboardV4Final.net), the board as ordered. The three slots, SLOT1-SLOT3 (U46-U48), are wired alike, pin for pin. They're 98-pin ISA sockets with Roscoe's own pinout.

### 2.1 Pins and levels

| Group | Slot pins | Signals | Levels |
|---|---|---|---|
| Address, to the card | A1-A9, A11-A15, A17, A18 (even bits); B1-B9, B11-B15, B17, B18 (odd bits) | EXP_A0-EXP_A31 | 5 V, from 74AHCT541s |
| Data, both ways | C1-C4, C6-C13, C15-C18 (even bits); the same D pins (odd bits) | EXP_D0-EXP_D31 | 5 V from the mainboard's 74AHCT245s, whose own inputs take TTL levels |
| Cycle, to the card | A19, A25, B24, B25 | EXP_RW, nEXP_CPU_AS, nEXP_CPU_SIZ0, nEXP_CPU_SIZ1 | 5 V. SIZ0 and SIZ1 aren't inverted, whatever their names say. |
| Selects, to the card | A21, A30 | nEXP_VMEM_CS, nEXP_VIO_CS | 5 V |
| Clock and reset, to the card | B27, B28 | EBUS_CPU_CLK (16 MHz), nEXP_SYS_RESET | 5 V |
| Answers, from the card | A26, A27 | nEXP_ACK, nEXP_DATA_EN | 1K pull-ups to +5 V on the mainboard (R10, R48) |
| Interrupts, from the card | B21, A23, A24 | nEXP_IRQ1, nEXP_IRQ2, nEXP_IRQ3 | Open-drain, with 10K pull-ups to +5 V |
| Power | A10, B10, C14, D14 | +5 V | The only supply: no 3.3 V and no 12 V |
| Ground | A16, B16, C5, D5 | GND | Only four |

The other pins are reserved or unused ([NextPCB.md](NextPCB.md) 8). The net names for the interrupt lines are still the old ones in the netlist (A24 is nEXP_INT2A there).

### 2.2 Address windows

| Window | Port | Select | Used for |
|---|---|---|---|
| 0x5000_0000-0x50FF_FFFF | 32 bits | nEXP_VMEM_CS | The card's memory |
| 0x3000_0500-0x3000_05FF | 8 bits, on D31-D24 | nEXP_VIO_CS | The card's registers |
| 0x5100_0000-0x5FFF_FFFF | 32 bits | none: a card decodes it | |
| 0x4100_0000-0x4FFF_FFFF | 16 bits | none | |
| 0x3000_0900-0x3FFF_FFFF | 8 bits | none | |

* **Both notes check out** in the HDL: VMEM is 16 MB ([`busctrl.v`](../fpga/hdl/busctrl.v)), and all slot interrupts are at level 3 ([`intctrl.v`](../fpga/hdl/intctrl.v)).
* **The selects cover A24-A31,** so the card only needs A0-A23.
* **Nothing here is cached.** V4 drives CIIN for 0x3, 0x4 and 0x5.
* **Any size at any address works.** The 68030 splits what doesn't fit the port. The card makes its byte enables from A1, A0, SIZ1 and SIZ0.
* **One clash on paper:** the memory-map workbook still has a NIC at 0x5020_0000, which is now inside VMEM. It has to move to 0x5100_0000 or above.

### 2.3 How a cycle runs

* **The card ends it.** V4's FPGA starts the cycle, then looks at nEXP_ACK on every rising edge. If it's low before edge Rk, the cycle takes k + 3 clocks.
* **The shortest cycle is 5 clocks.** Four would need nEXP_ACK before R1, and the card's select only comes after it.
* **The card can stretch it** by holding nEXP_ACK back. After 240 clocks (15 us) the mainboard ends the cycle with a bus error. The older card rules say 10 us at most ([changes.md](changes.md) 1.6), which leaves some margin.
* **While a cycle is stretched,** the mainboard's DRAM refresh carries on, but the 68030 can't take interrupts. So long waits should be rare.

What the card sees at the slot, at worst case:

| Event | Time from R1 |
|---|---|
| Address, R/W, SIZ0 and SIZ1 valid | 27 ns before |
| nEXP_CPU_AS low | 1 ns before |
| nEXP_VMEM_CS or nEXP_VIO_CS low | 30 ns after (typically 15) |
| Write data valid | 40 ns after |
| nEXP_ACK needed, for a 5-clock cycle | 54 ns after |
| nEXP_ACK needed, for a 6-clock cycle | 116 ns after |
| Read data needed, for a 5-clock cycle | 204 ns after |
| Read data needed, for a 6-clock cycle | 267 ns after |

These come from [`roscoe_timing.xdc`](../fpga/roscoe_timing.xdc)'s figures for the 68030 and the mainboard's buffers. At the end, write data goes away 10 ns after AS negates, and the next cycle's R1 can come 69 ns after it.

### 2.4 Rules for the card

[NextPCB.md](NextPCB.md) 8 says the old card rules need rewriting for V4 before the next card is designed. These are the ones this card follows, offered as that rewrite:
1. Answer only while nEXP_CPU_AS and a select are both low. While the Au is off or unloaded, both selects read low.
2. Once nEXP_ACK is low, hold it until AS negates. Never pulse it.
3. Let AS itself release nEXP_ACK, not a copy of AS that went through flip-flops. If it's still low at the next cycle's R1, it ends that cycle early.
4. Pull nEXP_DATA_EN low only while the 68030 is reading the card. Drive it high again, and don't leave that to the 1K pull-up.
5. Turn the data bus round in order. For a read: nEXP_DATA_EN low, 20 ns, then the card's data drivers on. Afterwards: drivers off, then nEXP_DATA_EN high.
6. Acknowledge within 10 us.
7. Hold the interrupt line low until software clears the request. One that goes away by itself gives a spurious interrupt.

**Phase 4's logic keeps them all, with one exception at the end of a read.** There AS turns off the data drivers and nEXP_DATA_EN together, so the two may overlap briefly. In the simulation they did, by 0.2 ns at most (0.7 with TI's figures), and both sides then carried the same data (14.4). Letting go of the bus quickly matters more here: the mainboard's buffers have to release the 68030's data bus within 50 ns of AS (the 68030's #29A). In the simulation's slowest case they did so in 48.6, with its own delays for the LVTH chips, which are up to 1.1 ns slower than TI's. With TI's figures in their place they did so in 46.7 (Section 4). The simulation gave the FPGA up to 12 ns from AS to the pins that let go; the build takes 10.8 at most (14.4).

## 3 The Alchitry stack

### 3.1 What each board brings

| Board | What matters here |
|---|---|
| **Pt V2** | XC7A100T-2FGG484I: 63,400 LUTs and 135 blocks of block RAM. 256 MB of DDR3L, 16 bits wide, at 800 Mb/s per pin. A 100 MHz oscillator, 4 MB of configuration flash, and USB for loading and a serial port. Takes 5-12 V and makes its own 3.3 V (4 A). 55 x 45 mm. |
| **Hd V2** | Two micro HDMI ports, each an output or an input by solder jumper. The video pairs go straight to the FPGA. The Hd turns the Pt's 3.3 V into the 5 V that a display needs. 55 x 45 mm, as the Pt, with its four holes in the same places. |
| **Br V2, Wide** | The breakout V4 already carries under its Au. Its drawing, pin list and DipTrace scripts are in `fpga/`. |

* **The Hd takes nothing from the slot side.** It uses 24 of the Pt's top pins, all in bank 35. The Pt's top and bottom connectors share no pins.
* **A port is an output when both of its jumpers are closed:** SJ1 and SJ2 for port 1, SJ3 and SJ4 for port 2. The first puts 5 V on the socket, and the second lets the FPGA see whether a display is plugged in. In [SparkFun's photo](https://www.sparkfun.com/alchitry-hd-v2.html) port 1's are closed and port 2's open, so port 1 should come as an output.
* **The Hd's sockets face the same edge as the Pt's USB socket,** side by side with it: along that edge the two HDMI sockets take 6.8 to 25.8 mm, and the Pt's USB-C 30.0 to 39.0, from the corner whose long edge has one DF40 socket, not two. The sockets stand 3.0 mm above the Hd, their mouths 0.3 mm in from its edge.
* **A notch in the Hd's opposite edge,** 4 mm deep and from 8 to 37 mm along it, leaves the Pt's eight LEDs uncovered. A 5.4 mm square part at the end of the notch, which I take to be the Pt's button, is half under the Hd's edge, so it may need a fingernail or a pointed tool (Section 17).
* **Those figures are from Alchitry's 3D models of the two boards,** which share one frame: their DF40 connectors are in the same places, to 0.01 mm.
* **The Br gets 92 I/O pins:** 48 in bank 16 and 44 in bank 34. The Pt's schematic and Vivado agree on every ball and bank, and the Br Wide brings all 92 out to holes.
* **All are 3.3 V, and none takes 5 V.** So every slot signal goes through a translator (Section 4). Bank 16's voltage is selectable, and it's 3.3 V while its two select pins are open. On the Br Wide those are the holes marked VS and 2.5. Connect neither: with a Pt, the one marked 2.5 isn't a supply.
* **Take the Wide version,** the one V4 has. Its holes lie outside the Pt's 45 mm, so the solder joints on its top keep clear of the parts under the Pt, which hang down 1.45 mm.
* **Which way up:** the Br lies right side up on the card, with its sockets facing up. The Pt plugs into them, also right side up, and the Hd into the Pt. **That's the other way from V4.** There the Br is upside-down, because the Au's only connectors are the sockets on its top. So V4's footprint is the mirror image of what this card needs (13.2).

Sources: Alchitry's schematics of the Pt and the Hd and its 3D model of the Pt (in `datasheets/`), its 3D model of the Hd ([`Hd (1).step`](Hd%20%281%29.step), from 6 Dec 2024), [SparkFun's Pt page](https://www.sparkfun.com/alchitry-pt-v2.html), [Core Electronics' Pt page](https://core-electronics.com.au/sparkfun-alchitry-pt-v2-xilinx-artix-7-fpga-development-board.html), Alchitry's [V2 announcement](https://alchitry.com/news/alchitry-v2/) and [pinout page](https://alchitry.com/tutorials/references/pinouts-and-custom-elements/), and the pin maps in [Alchitry-Labs-V2](https://github.com/alchitry/Alchitry-Labs-V2).

### 3.2 Height: SLOT1, above the SIMMs

| Layer | mm | From |
|---|---|---|
| Sockets and spacers under the Br | 11.0 | V4's mount ([CPUCard.md](CPUCard.md) 7) |
| Br board | 1.6 | its 3D model |
| Br to Pt | 4.0 | the Br's sockets, which are the 4 mm type |
| Pt board | 2.0 | its 3D model |
| Pt to Hd | 4.0 | the Pt's sockets, the same type |
| Hd board | 1.6 | its 3D model |
| The sockets on top of the Hd | 3.9 | its 3D model: three DF40 sockets, empty, along both long edges. They're its tallest parts. |
| **Above the card** | **about 28** | |

The Hd's HDMI sockets stand from 23.7 to 27.2 mm above the card, and the Pt's USB-C from 17.7 to 21.9.

* **Between two cards it doesn't fit.** The slots are 0.8 inch (20.3 mm) apart, which leaves 18.7 mm to the back of the next card.
* **SLOT1 has no slot on its component side.** It faces the mainboard's bus buffers, which are low, and then the SIMM in U18. On V4's Gerbers, U18's centre line is 33 mm from SLOT1's. That leaves 3.5 mm between the top of the stack and the SIMM's board, and a SIMM's larger chips (SOJ) need about that much themselves.
* **So use SLOT1, and put the stack on the card higher than the SIMMs' top edge.** That sets how tall the card has to be, so measure a SIMM in its socket before the layout.

| Alternative | Height | For | Against |
|---|---|---|---|
| Solder the Br straight to the card | 19.6 mm | Clears a SIMM in U18 | The Br can't come off again, and it's still 1 mm too high to fit between two cards |
| Leave the Br out, and put the Pt's mating sockets on the card | 15.5 mm | Fits any slot, and there's no Br to buy | The sockets' pins are 0.4 mm apart, which is hard to solder by hand |
| Use SLOT2 or SLOT3 and lose the slot in front | 28 mm | Nothing new to solve | Costs a slot |

Those mating sockets are Hirose's DF40HC(4.0)-80DS-0.4V(51), two of them, and one DF40HC(4.0)-50DS-0.4V(51). Alchitry's [drawing of the Au](../datasheets/AuDrawing.pdf) lists them as the ones it uses itself.

### 3.3 Power, loading and USB

* **The slot's +5 V feeds the Pt** through the Br's VCC hole, marked R. The Pt's regulators make the rest. Its 3.3 V, on the hole marked V+, also runs the card's translators.
* **Plan for 1 A at +5 V.** My estimate is 0.6 A (2.9 W). Vivado puts the FPGA at 1.24 W for the trial and 1.23 W for phase 3's design, without real activity figures. The DDR3, the Hd, the translators and the regulators' losses are guesses. Phase 3's test is the place to measure most of it (15.3).
* **USB can feed the mainboard.** The Pt's schematic has an ideal diode (an LM73100) from USB's 5 V to VCC, which is the Br's +5 V. On the card that would power Roscoe from the Pt's USB port, as the Au's does on V4. A jumper in the Pt's +5 V line (J1) prevents it: fit it for normal use, and take it out to work over USB with the mainboard off. The other way round is safe, because the diode keeps the slot's +5 V out of the USB port.
* **The Pt loads itself from its own flash.** Phase 3's bitstream compresses to 1.9 MB, which takes about 0.12 s at 33 MHz, four bits at a time. The FPGA makes that clock itself, and it can be up to 50 % off ([DS181](../fpga/ds181_Artix_7_Data_Sheet.pdf)). So expect 0.08 to 0.23 s. The Pt has all four data lines wired. Set compression, CONFIGRATE 33 and SPI_BUSWIDTH 4 for the bitstream: with Vivado's defaults it takes about 10 s.

### 3.4 Getting the boards

**Jeff has a Pt, an Hd, and a Br Wide besides V4's,** so the card has all three of its own (decision 1). Phases 1 to 4 can all run on the bench.
* **Another Hd,** if one is ever wanted: [SparkFun](https://www.sparkfun.com/alchitry-hd-v2.html) had it in stock on 17 Dec 2026, at $29.99.
* **Another Br V2, Wide,** if one is ever wanted: sold out in [Alchitry's shop](https://shop.alchitry.com/products/alchitry-br-v2) on 16 Dec 2026. **SparkFun's [Br V2](https://www.sparkfun.com/alchitry-br-v2.html) isn't the one to buy:** its photos show the standard board, with the holes under the Pt.

## 4 Pins and level translation

| Signals | Pt pins | Through | Pt bank |
|---|---|---|---|
| EXP_A0-EXP_A23 | 24 | Two SN74LVTH162244s | 34 |
| AS, R/W, SIZ0, SIZ1, the two selects, reset and the clock | 8 | The same two, which are then full | 34 |
| EXP_D0-EXP_D31 | 32 | Two SN74LVTH162245s | 16 |
| The data chips' direction, and an enable for each byte | 5 | | 16 |
| nEXP_ACK and nEXP_DATA_EN, each with its own enable | 4 | SN74LVTH125 | 16 |
| nEXP_IRQ3's enable | 1 | SN74LVTH125, with its input on GND | 16 |
| BUF_EN\*, which turns on the address and control chips | 1 | | 34 |
| D2, an LED | 1 | | 34 |
| **For the card** | **76** | | 42 of 48 in bank 16, 34 of 44 in bank 34 |
| J2, the logic analyser's header | 16 | | 6 in bank 16, 10 in bank 34 |
| **Total** | **92 of 92** | | |

**The pin list is [`card_pins.csv`](../fpga/video/card_pins.csv):** every one of the Br's 136 holes, with its ball, the port in [`card_top.v`](../fpga/video/card_top.v), the net on the card, and where that goes: a translator's channel and the slot's pin. [`gen-card-pins.ps1`](../fpga/video/gen-card-pins.ps1) makes it from V4's list of the Br's holes, the Pt's balls and the mainboard's netlist. [`check-video.ps1`](../fpga/video/check-video.ps1) checks `card.xdc` and the pin test against it, ball by ball. The holes marked 51 to 78 on J11-J14, the Pt's B51 to B78, are the FPGA's transceiver pins, not I/O: leave them open.

* **Why LVTH:** on a 3.3 V supply these parts take 5 V on their inputs, and on their outputs while those are off. TI's data sheets allow 5.5 V on an input and 7 V on an output that's off. Their outputs stay off while they have no power, and while it comes up.
* **Their data inputs have bus hold,** which keeps an input that nothing drives at its last level. TI advises against pull-ups or pull-downs on those, and the card has none there: only the enables and the direction are pulled up, and they have no bus hold.
* **They run from the Pt's 3.3 V,** so they can't drive an FPGA that's off.
* **Every enable has a 10K pull-up,** and so does the data chips' direction. Until the FPGA has loaded, the card drives nothing, on either side. Don't leave them out: the Pt ties PUDC_B high, so the FPGA's own pull-ups are off while it loads. TI's data sheets ask for the same pull-ups, to keep the outputs off while the power comes and goes.
* **The '125 drives two lines high against V4's pull-ups.** V4 pulls nEXP_ACK and nEXP_DATA_EN up to +5 V through 1K. U_OUT drives nEXP_ACK high from the start of a read until the card acknowledges, and for about 30 ns at the end of every cycle. It drives nEXP_DATA_EN high for about 30 ns at the end of a read. About 1.7 mA then flows from each pull-up into the output. TI allows 64 mA into an output that's high, and no more than VCC + 0.5 V on it, 3.8 V here. It doesn't say what level the output holds with that current flowing in, so Section 17 has a check for the first card.
* **BUF_EN\* settles a problem V4 has.** On V4 the wrong bitstream makes the Au fight its own translators ([NextPCB.md](NextPCB.md) 9). Here the input chips stay off until a bitstream pulls BUF_EN\* low, which one of Alchitry's demos is unlikely to do. Phase 4's pin test would, so it's for a bare Br only (15.4).
* **The slot has only four grounds.** All 32 data lines rising together would draw about 2 A for 5 ns (my estimate, at 100 pF a line). Three things soften that:
  * the '162245s have 22 ohm built into each output on their A side, so that side faces the slot;
  * the FPGA turns the four bytes on one after another, 10 ns apart;
  * nEXP_ACK goes out only once the data has settled.
* **The FPGA's own outputs are fine.** Vivado's switching-noise check leaves them 24 % of margin with fast edges and 53 % with slow ones.
* **The spare pins** go to a 2 x 10 logic-analyser header, J2, wired as V4's U71 (its part, LOGICA): DBGn is the analyser's Dn, on pin 19 - n ([VideoCardPCB.md](VideoCardPCB.md) 3.6). Phase 4's logic puts the slot's handshake on it ([`card_top.v`](../fpga/video/card_top.v) lists the 16 signals).

**Their delays,** from TI's data sheets in [`datasheets/`](../datasheets) (decision 2): the SN74 parts at 3.3 V ± 0.3 V with 50 pF, against what phase 4's simulation drew from (14.4). In ns:

| Part | Through | On or off | The simulation's ranges |
|---|---|---|---|
| [SN74LVTH162244](../datasheets/sn74lvth162244.pdf) | 1.2 to 4.0 | 1.2 to 5.1 | 1 to 5 through, 1 to 6 on or off |
| [SN74LVTH162245](../datasheets/sn74lvth162245.pdf) | 1.0 to 3.3 from A to B (the slot to the FPGA), 1.0 to 4.0 from B to A | 1.0 to 5.6 | 1 to 5 through, 1 to 6 on or off |
| [SN74LVTH125](../datasheets/sn74lvth125.pdf) | 1.0 to 3.9 | 1.0 to 4.5 | 1 to 4.8 through, 1 to 5.6 on or off |

* **TI's figures all lie inside the simulation's ranges.** The supply is the Pt's 3.3 V, so the data sheets' slower columns for 2.7 V don't apply. TI gives no figure for the '162245's direction pin, and the card turns it only while all the data drivers are off.
* **A second run of `tb_slot` with TI's ranges** in place of its own (18 Dec 2026, by hand, not in `check-video.ps1`) passed every check too. U54-U57 let go of the 68030's data bus within 46.7 ns of AS, where the simulation's own ranges gave 48.6 and the 68030 allows 50 (2.4). nEXP_ACK and nEXP_DATA_EN were high within 19.9 ns of AS, and the card's data drivers off within 21.6. The two sides overlapped on EXP_D for 0.7 ns at most, never with different data. 4,758 reads were compared, with no errors.
* **Neither run counts the traces,** or a load above TI's 50 pF. Fifteen centimetres of trace is about 1 ns.

**Alternatives:**
* **V4's own chips,** four 74LVC245ADs and four 74LVC541ADs. They're easier to solder (1.27 mm pitch, against 0.635) but take twice the chips, and arrays of 22 ohm on the data lines. The LVTH125 stays either way: TI promises 5 V only on the inputs of its [SN74LVC125A](https://www.ti.com/product/SN74LVC125A), and these lines are pulled up to +5 V.
* **A 16-bit card,** in the window at 0x4100_0000. It saves 18 pins and a data chip. But no select covers that window, so the card would need A24-A31 to find its own address: 8 more pins, and another input chip. Drawing would take twice as long.

## 5 Video memory

### 5.1 What lives where

| What | Size | Where | Why |
|---|---|---|---|
| Graphics | A 14 MB window | DDR3 | Too big for block RAM |
| Text cells | 128 KB: 256 rows of 128 cells | Block RAM, 32 blocks | It has two ports, so the 68030 and the screen never wait for each other |
| Status line | 4 KB: 8 rows of 128 cells | Block RAM, 1 block | The same |
| Fonts | 32 KB: 8 fonts | Block RAM, 8 blocks | The same |
| Palette | 256 colours | Block RAM, 1 block | The same |
| Line buffers | 2 lines of 2,048 bytes | Block RAM, 2 blocks | They keep DDR3's delays off the screen |

That's 44 of the FPGA's 135 blocks. The trial build and phase 3's both confirm it.

**Could graphics live in block RAM too?** At 640 x 480 and 8 bits per pixel, yes: that takes 75 blocks, and 91 are free. 800 x 600 needs 118 and 1024 x 768 needs 192, so DDR3 is the way to the larger modes. If the DDR3 gives trouble on the bench, block RAM is the way round it for 640 x 480.

### 5.2 What the 68030 sees

Ordinary memory. The window is a 32-bit port that takes bytes, words and longwords at any address, and reads back what was written. Pixel 0 is the byte at the lowest address. Section 11 has the map.

### 5.3 Is DDR3 fast enough?

Easily. It moves 1.6 GB/s at its peak: 16 bytes, the size of every access, in 10 ns. This is what one line asks of it:

| In one line | 640 x 480 | 800 x 600 | 1024 x 768 |
|---|---|---|---|
| Time available | 31.75 us | 26.40 us | 20.68 us |
| Fetching the next line, 8 / 16 bits per pixel | 0.40 / 0.80 us | 0.50 / 1.00 us | 0.64 / 1.28 us |
| The 68030, reading or writing without a break | 6.1 us | 5.1 us | 4.0 us |
| DDR3's own refresh | 0.7 us | 0.5 us | 0.4 us |
| **Total at 16 bits per pixel** | **7.6 us, 24 %** | **6.6 us, 25 %** | **5.7 us, 27 %** |

* **The 68030's share** assumes one access every 5 clocks, each in a different DDR3 row. I count 60 ns for each: the part's row cycle is 48.75 ns, and turning its bus round takes a little more.
* **Refresh** is 160 ns every 7.8 us.
* **In simulation,** with the 68030 busy all the time, the longest line fetch at 1024 x 768 took 1.57 us at 8 bits per pixel and 2.46 us at 16. That was the trial. Phase 3's own HDL took 2.65 us at 16 (14.3).

## 6 Arbitration

### 6.1 Keeping the screen fed

**The pixels never come straight from DDR3.** Two line buffers take turns. While the screen shows one line from the first, the card fetches the next line into the second:

```text
Screen   | line 100, from buffer A | line 101, from buffer B | line 102, from A ...
DDR3     | 101 -> B | 68030 ...    | 102 -> A | 68030 ...    | 103 -> B ...
           at most 2.5 of 20.7 us
```

So DDR3 only has to deliver one line at some point during a line's time. When several things want it, this is the order:
1. a line fetch that has waited 10 us;
2. the 68030's queued writes;
3. a read from the 68030;
4. a line fetch;
5. the blitter's reads and writes ([VideoAccel.md](VideoAccel.md) 2.5).

The 68030 normally goes first, which keeps its waits short. Rule 1 protects the screen whatever the 68030 or the blitter does. The blitter only gets what's left: it waits while the 68030 has anything queued, and until the line being fetched has been asked for in full. If a line did come late, STATUS would record it (11.2), and the card would drop the rest of that line so that the next one is in time.

### 6.2 The 68030's accesses

* **Writes are queued.** The card acknowledges a write as soon as there's room in a 16-longword queue, and takes the data 40 ns later. The queue can't fill: the 68030 adds a longword every 312 ns at most, and DDR3 takes one in about 60. Even if a line fetch holds them up for its longest 2.5 us, only 8 arrive.
* **Reads fetch 16 bytes** into a read buffer. The next reads from the same 16 bytes come from there, so three longwords out of four are quick when reading in sequence.
* **Reads always see earlier writes.** A DDR3 read waits until the write queue is empty, and a write drops the read buffer if it holds that address, the blitter's writes too.
* **Text cells, fonts, the palette and registers** don't wait for anything.

### 6.3 How long the 68030 waits

Simulated with V4's own bus controller, at the slow end of every buffer, and with the 68030 going flat out. The figures are whole cycles, in clocks:

| Access | Screen off | 1024 x 768, 8 bpp | 1024 x 768, 16 bpp |
|---|---|---|---|
| Any write | 6 | 6 | 6 |
| Longword reads in sequence, average | 7.25 | 7.22 | 7.22 |
| Random longword reads, average / longest | 11.01 / 12 | 11.02 / 13 | 11.04 / 12 |
| A read straight after a write elsewhere, average / longest | 10.45 / 11 | 10.64 / 13 | 10.84 / 11 |

Text cells and registers took 7 clocks to read and 6 to write. They don't use DDR3, so the screen makes no difference to them.

**The worst case.** A read could meet a whole line fetch that has priority. To force that, a second run always put the screen first, at 16 bits per pixel, and aimed each read at the start of a fetch. The longest read took **29 clocks, 1.8 us.** Against the mainboard's limits:
* the bus error comes after 240 clocks;
* the old card rule allows 10 us;
* an interrupt would be held up by the same 1.8 us.

Writes still took 6 clocks.

**Phase 4's own logic, in the same kind of simulation** (14.4). The chips' delays were drawn at random for every cycle and signal, then set to four corners: all at their slowest, all at their fastest, and the card's and the mainboard's at opposite ends. Accesses of every size, in clocks:

| Access | All slow | All fast | At random: range, average |
|---|---|---|---|
| Writes: graphics, text, fonts, palette, registers | 6 | 5 | 5 to 6, 5.11 |
| Reads of registers | 7 | 6 | 6 to 7, 6.37 |
| Reads of text, fonts, the palette and the status line | 7 | 6 | 7 |
| Reads of graphics | 7 to 13, 9.16 | 6 to 11, 8.41 | 6 to 15, 8.96, and one of 58 after the DDR3's stall below |
| Reads of graphics, with 1024 x 768 at 16 bits per pixel on the screen | | | 6 to 15, 9.42 |

These are revision 2's, with the blitter and the pointer. Revision 1's differed only as the random draws did: its graphics reads took 6 to 15 clocks in every column.

* **A graphics read** takes 6 or 7 clocks when the read buffer has its 16 bytes, and 10 to 15 when DDR3 has to fetch them. That's with the stand-in for AMD's controller, which answers later than the real one did (14.3).
* **A write is acknowledged at T0,** the first edge of the card's clock that sees the select, as long as the queue has room. It always had. The data is taken at T4, 40 ns later. So the chips' delays decide between 5 clocks and 6, not the logic.
* **A read the DDR3 doesn't answer** for 18 us ends in V4's bus error, after 15.1 us. The card holds the next cycle until the late answer has come and gone, so it can't be taken for the next read's. That next read took 3.6 us.

### 6.4 From 6 clocks to 5

The trial's figures above are for logic that answers from a state machine, which takes 6 clocks. Phase 4's logic is of that kind too, and makes 5 when the chips are quick (6.3). In a second version the select pulls nEXP_ACK low on its own, through a flag the FPGA has set beforehand. It works in simulation:
* all writes take 5 clocks, and so do reads of text cells and registers (fonts and the palette go the same way);
* DDR3 reads stay at 6 when the read buffer has them, and 11 when it hasn't.

Whether it works in the slot depends on the worst-case delays, in ns from R1:

| Step | 6 clocks | 5 clocks | From |
|---|---|---|---|
| The select is low at the slot | 30 | 30 | 2.3 |
| Through the '162244 | 4.0 | 4.0 | TI's data sheet, the slower edge (Section 4) |
| Through the FPGA | 42.4 | 9.8 | the trial builds |
| Through the '125 | 4.0 | 4.0 | TI's data sheet: 3.9 through, 4.0 when it turns on low |
| **nEXP_ACK is low at the slot** | **80.4** | **47.8** | |
| It's needed by | 116 | 54 | 2.3 |
| **Margin** | **35.6** | **6.2** | |

With 5 ns assumed for each chip, as this table had before the data sheets came, the margins were 34 and 4. Neither set of figures counts the card's traces: 15 cm is about 1 ns.

* **At the other end,** nEXP_ACK is gone from the mainboard's FPGA about 36 ns after the 68030 negates AS, and the next R1 is at least 69 ns after it. That holds for both versions.
* **The PCB is the same.** So start with 6 clocks, and go to 5 once the signals have been seen on a scope.

## 7 Text mode

### 7.1 80 x 25 in 480 lines

Twenty-five rows of 16 lines use 400 of the 480. By default they're centred, with 40 lines of border above and below:

| Option | For | Against |
|---|---|---|
| **Centre 25 rows (chosen)** | Each character looks as it was drawn, and a status line fits under them (7.5) | A sixth of the height is border |
| Show 30 rows | Fills the screen. The earlier CPLD card did this. | Software has to know about 30 rows |
| Stretch each row to 19 lines | 25 rows fill 475 lines | Box-drawing lines break between rows |
| 640 x 400 at 70 Hz, as a PC's VGA | 25 rows fill it exactly | Not every HDMI display takes it |

The first three are only register settings, so software can choose. The same text engine also does **100 x 37 at 800 x 600, and 128 x 48 at 1024 x 768,** which fills that screen exactly. The text memory is laid out for 128 columns from the start.

### 7.2 Cells and colours

**A cell is one longword, as on the earlier CPLD card** ([`plds/VIDEO`](../plds/VIDEO)):

| Bits | Field |
|---|---|
| 7-0 | Character |
| 10-8, 13-11, 16-14 | Foreground red, green, blue |
| 19-17, 22-20, 25-23 | Background red, green, blue |
| 28-26 | Font, 0-7 |
| 29, 30, 31 | Blink, invert, cursor |

* **512 colours** for each, in every cell.
* **Cell address:** 0x50E0_0000 + row x 512 + column x 4. The character is the byte at + 3, so a byte write changes it and leaves the colours alone.
* **Blinking** is 16 frames on and 16 off, about twice a second, with all cells in step. The character comes and goes, and its background stays.
* **Bit 31** was the CPLD card's cursor: a blinking block on that cell. It still works, but the cursor in 7.4 replaces it.
* **A full 80 x 25 screen** is 2,000 longwords: 0.6-0.75 ms to write.

The alternative is a PC's 16-bit cell, with a character and 16 colours. It halves the writes, but loses the colours and the eight fonts.

### 7.3 Scrolling

**The text memory holds 256 rows, and the register T_FIRST says which one is at the top of the screen.** To scroll, software writes that register. No text moves.

* **It's a ring.** Row 0 follows row 255, so the screen can scroll on for ever. A row number is a byte, so it wraps round by itself in software too.
* **To scroll up one row,** blank the row that's about to appear, then add 1 to T_FIRST. In simulation that took 32 us on the bus. Copying 24 rows up took 1.6 ms, 50 times as long.
* **To look back,** set T_FIRST back. With 25 rows on the screen, the 231 before them are still there.
* **It acts at the next vertical blank,** so no frame shows half of each, and software doesn't have to wait.
* **It can also hold ten separate screens** of 25 rows, with T_FIRST to switch between them.

| Rows kept | Memory | RAM blocks | Rows to look back at, with 25 on the screen |
|---|---|---|---|
| 128 | 64 KB | 16 | 103 |
| **256 (chosen)** | 128 KB | 32 | 231 |
| 512 | 256 KB | 64 | 487 |

128 rows would do for a history of 100 lines. But the RAM is there, and 256 is the most that fits a one-byte register.

### 7.4 The cursor

**The card draws it, from three registers,** so moving it never touches the text. CUR_ROW and CUR_COL say where it is, and CUR_SHAPE what it looks like:

| CUR_SHAPE | The cursor |
|---|---|
| 0x00 | Off |
| 0x8E | Underline, steady |
| 0xCE | Underline, blinking (after reset) |
| 0x80 | Block, steady |
| 0xC0 | Block, blinking |

Bit 7 turns it on, and bit 6 makes it blink. Bits 4-0 are the line of the cell where it starts, and it runs from there to the bottom. So 0 is a block, 14 an underline two lines thick, and 8 a half block. Bit 5 puts the cursor in the status line (7.5).

* **Its row is counted in text memory,** as T_FIRST is. So the cursor scrolls with its text, and is hidden while its row is off the screen. A PC's VGA does the same.
* **It inverts the colours** of the cell it's on, so it shows over any text and on an empty cell. It's weakest on mid-grey.
* **It blinks about twice a second,** 16 frames on and 16 off. When it moves, it shows at once.
* **One longword write sets T_FIRST and all three,** and they act together. A word write to CUR_ROW sets just the position.

```c
#define TEXT     ((volatile uint32_t *)0x50E00000)   /* 256 rows of 128 cells */
#define T_FIRST  (*(volatile uint8_t  *)0x3000051C)
#define CUR_POS  (*(volatile uint16_t *)0x3000051E)  /* row * 256 + column */
#define BLANK    0x0001B620                          /* a space, light grey on black */

uint8_t top;                         /* the row at the top of the screen: 255 + 1 is 0 */

void scroll_up(void)                 /* by one row */
{
    uint8_t row = top + 25;          /* the row that's about to appear */

    for (int col = 0; col < 80; col++)
        TEXT[row * 128 + col] = BLANK;
    T_FIRST = ++top;
}

void cursor_to(int y, int x)         /* a place on the screen */
{
    CUR_POS = (uint8_t)(top + y) << 8 | x;
}
```

### 7.5 The status line

**Up to eight rows under the text stay put while it scrolls.** The register SL_ROWS says how many: 1 is a status line, and 0, as after reset, is none.

* **They have a memory of their own,** 4 KB at 0x50E4_0000, with the same cells as the text. So scrolling can't reach them, and the text keeps all of its 256 rows.
* **The text doesn't move when the status line appears.** It takes 16 of the 40 border lines under the 25 rows. Set T_TOP to 16 to centre all 26.
* **Where the text fills the screen,** give up one row of it: T_ROWS is then 29 at 640 x 480, 36 at 800 x 600 and 47 at 1024 x 768.
* **Writing a whole line takes 30 us.** A clock in its corner, eight characters, takes 3.
* **The cursor can go there too,** for a prompt. Add 0x20 to CUR_SHAPE (bit 5), and CUR_ROW counts the status rows instead, from 0.

```c
#define STATUS_LINE ((volatile uint32_t *)0x50E40000)  /* 8 rows of 128 cells */
#define SL_ROWS     (*(volatile uint8_t *)0x30000521)

void status(const char *s)           /* up to 80 characters, black on light grey */
{
    for (int col = 0; col < 80; col++)
        STATUS_LINE[col] = 0x4001B600 | (uint8_t)(*s ? *s++ : ' ');
    SL_ROWS = 1;                     /* show it; 0 takes it away */
}
```

**The alternative,** a row set aside in the text memory, would save one RAM block of the 135. But the ring would shrink to 255 rows, and row numbers would no longer wrap round by themselves.

**Possible later, with a register or two more:** a fixed row above the text as well, and smooth scrolling by screen lines.

### 7.6 Fonts: loaded, with one built in

| Option | Pins | For | Against |
|---|---|---|---|
| **One built into the FPGA, the rest loaded by the 68030 (chosen)** | 0 | Text shows before any software runs. A font is a 4 KB copy, 0.4 ms at most. | Loaded fonts go at power-off |
| Parallel flash, read live, as the CPLD card's SST39SF010A | 27 | Fonts stay | Doesn't fit: 16 pins are spare. It's a 5 V part, so it needs more translators, and a way to program it. |
| Serial flash, copied in at start-up | 4 | Fits, and fonts stay | The Pt's own flash does this already: the built-in font loads with the bitstream |
| Fonts in DDR3 | 0 | Room for any number | Every character on every line becomes a DDR3 read, and text would need DDR3 to work |

* **Font 0 is built in and can't be overwritten.** So a crash or a reset always leaves readable text. Fonts 1-7 are the 68030's.
* **Any font can be built in.** The bitstream can fill all eight at power-up, so a font that's always wanted needs no loading.
* **The layout is the CPLD card's font ROM,** byte for byte: 16 bytes per character, 256 characters per font, 4 KB per font. The leftmost dot is bit 7.
* **Where to get them:** [the VGA font archive in `fonts/`](../fonts/VGAfonts-20-11-25-NO-previews.zip).
  * **Its 625 `.F16` files are in exactly this layout,** so loading one is a plain 4 KB copy. The simulated card showed eight of them on one screen.
  * **`PC-IBM/VGA8.F16`** is IBM's own VGA font at 8 x 16, and the one to build in.
  * **The `.F08` and `.F14` files** are 8 and 14 lines high. Start each character on a 16-byte boundary, and set T_HEIGHT to match. At 640 x 480 an 8-line font gives 60 rows. Fonts taller than 16 lines don't fit.
  * **Licences:** the archive has none of its own, and its FONTS.TXT says where each font comes from. If the card's files are ever published with a font inside, two sources are clear: GNU Unifont 13.0.06 (SIL Open Font Licence 1.1), already in Jeff's tree with the SDL sources, and [Spleen](https://github.com/fcambus/spleen) (BSD). Phase 2's test has eight of the archive's fonts inside, so the same goes for its bitstream and its `text_font.hex`.

## 8 Graphics modes

### 8.1 The three resolutions

| | 640 x 480 | 800 x 600 | 1024 x 768 |
|---|---|---|---|
| Pixel clock | 25.2 MHz | 40 MHz | 65 MHz |
| Each HDMI pair | 252 Mb/s | 400 Mb/s | 650 Mb/s |
| Refresh | 60.0 Hz | 60.3 Hz | 60.0 Hz |
| One screen at 8 / 16 bits per pixel | 300 / 600 KB | 469 / 938 KB | 768 / 1,536 KB |
| Horizontal: visible, front porch, sync, back porch | 640, 16, 96, 48 | 800, 40, 128, 88 | 1024, 24, 136, 160 |
| Vertical: the same | 480, 10, 2, 33 | 600, 1, 4, 23 | 768, 3, 6, 29 |
| Sync polarity | negative | positive | negative |

These are the VESA timings, from [Project F](https://projectf.io/posts/video-timings-vga-720p-1080p/) and checked against [LiteX's](https://github.com/enjoy-digital/litex/blob/master/litex/soc/cores/video.py).

**One clock generator makes all three pixel clocks.** To change resolution, the card rewrites that generator's registers while it runs ([`pixclk.v`](../fpga/video/pixclk.v)). The clocks come to 25.185, 40 and 65 MHz, and VESA's figure for 640 x 480 is 25.175. A change takes about 0.1 ms at most, and then the display needs a moment to find the new picture.

**What limits each:**
* **The FPGA's outputs** stop at 1,250 Mb/s per pair ([DS181](../fpga/ds181_Artix_7_Data_Sheet.pdf), speed grade -2), a 125 MHz pixel clock. All three are far below. 1280 x 720 and 1280 x 1024 would fit too. 1080p at 60 Hz doesn't.
* **DDR3** limits none of them (5.3).
* **The FPGA's logic:** in phase 3's build, as in the trial's, the 65 MHz pixel clock has 7.4 of its 15.4 ns to spare.
* **The slot** limits how fast the picture can change (8.3). It's the only real limit.
* **The display:** any HDMI display should take 640 x 480. 800 x 600 and 1024 x 768 are computer-monitor timings, and some televisions may refuse them. Try the monitor first (15.1).

### 8.2 Pixels

| Mode | Format | Address of pixel x, y |
|---|---|---|
| 8 bits per pixel | An index into 256 colours of 24 bits each. The palette starts as RRRGGGBB. | START + y x PITCH + x |
| 16 bits per pixel | RRRRRGGG GGGBBBBB | START + y x PITCH + 2x |

* **The leftmost pixel is at the lowest address,** which is the natural order for the 68030. The CPLD card had it the other way round within each longword, because of its shift registers.
* **PITCH starts at 2,048 bytes** for every mode, so a line's address is a shift and not a multiplication. While START is a multiple of 2,048, each line also stays in one DDR3 row. The window holds nine 1024 x 768 screens even at 16 bits per pixel.
* **START** moves the picture: one register write scrolls it or flips to another page, at the next vertical blank.
* **At 16 bits per pixel** red and blue have 32 levels, and green has 64. The card fills each up to 8 bits by repeating its highest bits, so full white is full white.
* **Keep the whole picture inside the 14 MB.** What a line reads beyond them is DDR3 that the 68030 can't write, so it shows whatever is there.

### 8.3 How fast can the 68030 draw?

| Filling | Bytes | At 5 clocks a longword | At 6 |
|---|---|---|---|
| 640 x 480, 8 bpp | 307,200 | 24 ms | 29 ms |
| 800 x 600, 8 bpp | 480,000 | 38 ms | 45 ms |
| 1024 x 768, 8 bpp | 786,432 | 61 ms | 74 ms |
| 1024 x 768, 16 bpp | 1,572,864 | 123 ms | 147 ms |

That's bus time alone: 12.8 MB/s at 5 clocks, 10.7 at 6. A copy from DRAM adds 4 clocks to each longword. A frame lasts 16.7 ms, so the 68030 can't redraw a full screen every frame in any mode. What helps:
* **now:** START for scrolling and page flips, and 8 bits per pixel where movement matters;
* **the blitter,** which fills and copies in graphics memory while the 68030 does something else ([VideoAccel.md](VideoAccel.md)). DDR3 is idle about three quarters of the time, and the blitter uses that. In simulation, with AMD's controller and the screen on at 1024 x 768 x 16, it filled 64 KB in 45.9 us and copied 64 KB in 96.3. So it clears a whole screen at 16 bits per pixel in 1.1 ms, and scrolls it in 2.3, where the 68030 would take 123 ms to clear it.

## 9 The refresh interrupt

**Source.** When the last visible line ends, the card sets the VBL flag in INT_STAT. If INT_EN allows it, the card pulls nEXP_IRQ3 low and holds it until software clears the flag.

**The path on V4:** slot pin A24 goes to the FPGA's interrupt controller: mask bit 3 of 0x3000_0201, **level 3, vector 0xB4.** The old plan gave A24 to the video interrupt too, and the slot symbol still names it EXP_nVIDRFSH_INT. Software can see the request at 0x3000_0205, masked or not.

```text
        move.b  #$01,$30000507      ; card: clear any old vertical-blank flag
        move.b  #$01,$30000506      ; card: interrupt at each vertical blank
        bset    #3,$30000201        ; mainboard: let slot line 3 through
        ...                         ; and let the 68030 take level 3

vbl:    move.b  #$01,$30000507      ; clear the flag first: the line needs up to 1 us to rise
        ...
        rte
```

The handler's address goes at VBR + 0x2D0. Clear the flag at the start of the handler, because the line rises slowly, through a 10K resistor. If a very short handler returns while it's still low, the 68030 takes a second interrupt: the same one, or a spurious one (vector 0xB0). Reading INT_STAT back before the RTE helps to avoid that.

| | 640 x 480 | 800 x 600 | 1024 x 768 |
|---|---|---|---|
| Vertical blank lasts | 1.43 ms | 0.74 ms | 0.79 ms |
| The 68030 can write in that time | 18 KB | 9.5 KB | 10 KB |

* **A whole 80 x 25 text screen** (8,000 bytes) fits into the vertical blank at 640 x 480.
* **A second source, the raster line,** interrupts at a line software picks. It shares the same line and the same two registers: bit 1 of each.
* **A third, the blitter,** sets bit 2 when a blit that asked for an interrupt is over ([VideoAccel.md](VideoAccel.md) 2.4).
* **The raster line is set in RASTER (0A-0B),** and counted as LINE counts them: 0 is the first visible line, and the blank's lines follow the last (11.2). The interrupt comes as that line begins, with its sync. Its first pixel follows 5.7 us later at 640 x 480, 5.4 at 800 x 600 and 4.6 at 1024 x 768.
* **In phase 4's simulation** (14.4), IPL 3 reached the 68030 0.23 us after the last visible line ended, and 0.34 to 0.35 us after a raster line began. The handler then read LINE and found the line it had asked for. A write that cleared INT_STAT took the request away 0.46 us later, with the line's slow rise.

## 10 HDMI output: the library

**Yes, there are several.** What the card needs is the simple core of HDMI, which is the same as DVI: three data pairs and a clock, with no sound.

| Library | Licence | Language | Resolutions | Notes |
|---|---|---|---|---|
| [Alchitry's](https://github.com/alchitry/Alchitry-Labs-V2) (`hdmi_encoder`, `dvi_encoder`, `serdes_ddr_10_to_1`) | MIT in the files; the repository is GPL-3.0 | Lucid, with two Verilog files | Any, up to a 125 MHz pixel clock | Made for the Hd, with its pin file and working examples ("Hd Source", "Hd GPU") |
| **[Project F's](https://github.com/projf/projf-explore/tree/main/lib/display) (chosen)** | MIT | SystemVerilog | Any | `dvi_generator` with the 7-series serialisers. Five small files. Last changed in Feb 2024. |
| [hdl-util/hdmi](https://github.com/hdl-util/hdmi) | MIT or Apache-2.0 | SystemVerilog | Television formats. 800 x 600 and 1024 x 768 need edits. | The only one here with sound. Active. Its README warns that selling HDMI products needs a licence from the HDMI organisation. |
| [Digilent's rgb2dvi](https://github.com/Digilent/vivado-library) | MIT; the source says BSD | VHDL, as a Vivado block | Set for one range of clocks at build time | DVI only. Last changed in 2020. |
| [LiteX](https://github.com/enjoy-digital/litex) | BSD | Python | Includes all three of ours | Needs the LiteX tools |

* **On the bench, start with our own test** (15.1). It begins at 640 x 480, which any display should take. Alchitry's example for the Hd, "Hd Source", sends 1080p at 50 Hz. That's 1,485 Mb/s on each pair, more than the FPGA is rated for (8.1), so keep it for a second opinion.
* **On the card, use Project F's.** It's plain SystemVerilog, which Vivado mixes with Roscoe's Verilog, and it doesn't care which resolution it gets.
* **It works in the trial,** in place of the small encoder of my own that the trial had before. The build met its timing at 1024 x 768, and in simulation a model of a display read the picture back from the HDMI pins without an error (Section 14).
* **The card needs five of its files,** 323 lines. Jeff's copy is in [`fpga/projectf`](../fpga/projectf):
  * `dvi_generator`, `oserdes_10b` and `tmds_out`, in `lib/display/xc7`;
  * `tmds_encoder_dvi`, in `lib/display`;
  * `async_reset`, in `lib/essential/xc7`. Vivado's simulator, run by hand, takes this one only with `--relax`.
* **The pixel clock has to be ours.** Project F's clock modules are fixed, and of our three resolutions they cover only 640 x 480. The card has to change resolution at run time, and phase 1's `pixclk.v` does that (8.1). It works in simulation (14.1).
* **For sound later,** hdl-util/hdmi could replace it.

## 11 Memory and register map

The decisions in Section 16 shaped both. Phase 4's HDL has all of it: the memory and registers 05, 08, 09, 0C-11, 18-21 and 30-33 since phase 3 ([`cardregs.v`](../fpga/video/cardregs.v)), the rest with the slot's logic ([`slotregs.v`](../fpga/video/slotregs.v)), and the blitter and the mouse pointer since revision 2 ([`blitter.v`](../fpga/video/blitter.v), [`pointer.v`](../fpga/video/pointer.v)).

### 11.1 Memory: 0x5000_0000, 32 bits wide

| Address | Size | What |
|---|---|---|
| 0x5000_0000-0x50DF_FFFF | 14 MB | Graphics (DDR3) |
| 0x50E0_0000-0x50E1_FFFF | 128 KB | Text cells: 256 rows of 128 longwords |
| 0x50E2_0000-0x50E2_7FFF | 32 KB | Fonts 0-7, 4 KB each. Writes to font 0 are ignored. |
| 0x50E3_0000-0x50E3_03FF | 1 KB | Palette: 256 longwords, 0x00RRGGBB |
| 0x50E4_0000-0x50E4_0FFF | 4 KB | Status line: 8 rows of 128 longwords, the same cells as the text |
| 0x50E5_0000-0x50E5_00FF | 256 bytes | The blitter's registers ([VideoAccel.md](VideoAccel.md) 2.3) |
| 0x50E5_0100-0x50E5_01FF | 256 bytes | The mouse pointer's registers and colours (VideoAccel.md 3.2) |
| 0x50E6_0000-0x50E6_07FF | 2 KB | The mouse pointer's picture |
| The rest, up to 0x50FF_FFFF | | Reads 0 and ignores writes, but still answers |

### 11.2 Registers: 0x3000_0500, 8 bits wide

The 68030 turns a word or longword access into byte cycles, highest byte first. So wider registers can be written with one instruction.

**When they act:**
* **Everything that shapes the picture,** apart from the resolution, acts together at the next vertical blank: the other bits of MODE, BORDER, START, PITCH, and the text and cursor registers (18-21). The bytes of one longword are never split between two frames.
* **They wait for a pause,** 1 us without a write to any register. If none comes in the first 0.25 ms of the blank (0.65 at 640 x 480), that frame keeps the old values, and the next one gets the new.
* **The resolution in MODE** changes at once. The screen goes dark until the monitor has found the new picture.
* **START's bytes wait for the last one.** Until 0F is written, the old START counts, and reads back.
* **Graphics memory, text, fonts and the palette** have no such wait. What's written shows as soon as the screen gets to it.

| Offset | Name | Access | After reset | What it does |
|---|---|---|---|---|
| 00-03 | ID | R | "RVID" | Says the card is there and its FPGA has loaded |
| 04 | VERSION | R | 2 | The logic's version: 2 since the blitter and the pointer, 1 before |
| 05 | STATUS | R/W | | Bit 0: DDR3 is ready. 1: the pixel clock is stable. 2: in vertical blank. 3: the write queue is empty. 4: a display is connected. 7: a line came late; write 1 to clear. |
| 06 | INT_EN | R/W | 0 | Bit 0: vertical blank may interrupt. 1: the raster line may. 2: the blitter may, when a blit that asked is over. |
| 07 | INT_STAT | R/W | 0 | The same bits, set when it happens, enabled or not. Write 1 to clear. A bit that's set again in the same clock stays set. |
| 08 | MODE | R/W | 0 | Bits 1-0: 0 text, 1 graphics at 8 bits per pixel, 2 at 16. Bits 5-4: 0 640 x 480, 1 800 x 600, 2 1024 x 768. In both, 3 does the same as 0. Bit 7: blank the screen. |
| 09 | BORDER | R/W | 0 | Colour around the text, RRRGGGBB |
| 0A-0B | RASTER | R/W | 0 | The line for the raster interrupt, numbered as in LINE. Writing 0B takes both bytes, so one word write sets it. |
| 0C-0F | START | R/W | 0 | Where the picture starts in graphics memory, a multiple of 16. Writing 0F takes all four bytes, at the next vertical blank. |
| 10-11 | PITCH | R/W | 2048 | Bytes from one line to the next, a multiple of 16 |
| 12-13 | LINE | R | | The line on the screen now. 0 to 479 (599, 767) are the visible lines, then come the front porch, the sync and the back porch, up to 524 (627, 805). Reading 12 holds 13. |
| 14-17 | FRAMES | R | 0 | Counts frames, as each one's last visible line ends. Reading 14 holds the rest. |
| 18, 19 | T_COLS, T_ROWS | R/W | 80, 25 | Text columns and rows |
| 1A, 1B | T_LEFT, T_TOP | R/W | 0, 20 | Margins: left in 8 pixels, top in 2 lines |
| 1C | T_FIRST | R/W | 0 | The row of text memory at the top of the screen (7.3) |
| 1D | CUR_SHAPE | R/W | 0xCE | The cursor (7.4). Bit 7: on. Bit 6: blink. Bit 5: in the status line. Bits 4-0: its first line. |
| 1E, 1F | CUR_ROW, CUR_COL | R/W | 0, 0 | The cursor's cell, its row counted in text memory, or in the status line's |
| 20 | T_HEIGHT | R/W | 16 | Screen lines per row. A character has 16 at most, so a higher row has empty lines under it. |
| 21 | SL_ROWS | R/W | 0 | Rows of status line under the text, 0-8 (7.5) |
| 24 | DDC | R/W | 3 | The display's data lines, for software that wants to read what it supports. Bit 0 is SDA and bit 1 SCL. Reading gives their levels. Writing 0 to a bit pulls its line low, and 1 lets it go, for the pull-up on the Hd. |
| 28 | SCRATCH | R/W | 0 | For bus tests |
| 30-33 | FETCH_MAX, WAIT_MAX | R/W | 0 | The longest line fetch and the longest 68030 read of graphics memory so far, in 10 ns. Both stop at 65,535. Reading 30 holds 31, and reading 32 holds 33. Writing either byte clears both. |

The other offsets read 0 and ignore writes. 40-5F were set aside for a fill and copy engine. The blitter's registers are 32 bits wide in the memory window instead (11.1), so these stay free.

## 12 Start-up and reset

| Stage | What the 68030 sees |
|---|---|
| **The Pt hasn't loaded:** the first 0.25 s or so after power-on, by calculation | The card drives nothing, so every access ends in a bus error after 15 us |
| **Loaded, DDR3 not ready** | Registers, text, fonts and the palette work, and the screen shows the card's own banner from the built-in font. Graphics memory answers, but reads 0 and drops writes, and a graphics mode shows only colour 0. STATUS bit 0 is 0. |
| **DDR3 ready** | Everything works, and STATUS bit 0 is 1 |

* **The mainboard doesn't wait for the card.** It releases reset 64 us after its own Au has loaded. So boot code should read the ID with a bus-error handler in place, and try for a second before it decides there's no card.
* **Don't clear video memory blindly at boot.** With no card, every access takes 15 us and a bus error ([V3ToV4.md](V3ToV4.md) 4.3).
* **How long DDR3 takes to get ready** isn't known for real hardware. Phase 3's test measures it, and shows it on its first screen (15.3). The DDR3 chip alone asks for 0.7 ms before its first command.
* **nEXP_SYS_RESET** puts the registers back: text mode, 80 x 25 starting at row 0, the cursor at the top left, no status line, interrupts off, FRAMES at 0, and both DDC lines let go. The blitter stops, its registers, queue and DONE go back to 0, and the mouse pointer is hidden at 0, 0. The 68030's RESET instruction does the same. Text, the status line, fonts, the palette, the pointer's picture and colours, and graphics memory keep their contents. Phase 4's simulation checks the registers and the memory across a reset (14.4).
* **As the FPGA starts,** BUF_EN\* stays high until the DDR3 controller's clock runs and its reset is over. Only then do the input translators come on. Until then the card is still invisible, as before it loaded. In the simulation that took 0.7 us, but the real controller's clock may take longer to start.

## 13 The card

### 13.1 Parts

| Ref | Part number | Qty | Package | Notes |
|---|---|---|---|---|
| FPGA | Alchitry Pt V2 | 1 | Module | Right side up on the Br (3.1) |
| | Alchitry Hd V2 | 1 | Module | On top of the Pt |
| | Alchitry Br V2, Wide | 1 | Module | Right side up on the card, which isn't as on V4 (3.1) |
| U_IN1, U_IN2 | SN74LVTH162244DLR | 2 | SSOP-48 (DL) | TI, [active](https://www.ti.com/product/SN74LVTH162244); [data sheet](../datasheets/sn74lvth162244.pdf) SCBS258N, whose list of packages gives the DL as active. 22 ohm built into its outputs, so the FPGA's inputs need no resistors. |
| U_DAT1, U_DAT2 | SN74LVTH162245DLR | 2 | SSOP-48 (DL) | TI, [active](https://www.ti.com/product/SN74LVTH162245); [data sheet](../datasheets/sn74lvth162245.pdf) SCBS260Q, whose list of packages (18 Sep 2026) gives the DLR as active; [DigiKey](https://www.digikey.ca/en/products/detail/texas-instruments/SN74LVTH162245DLR/374400). A side to the slot: the data sheet puts its 22 ohm on that side. |
| U_OUT | SN74LVTH125DR | 1 | SOIC-14 | TI, [active](https://www.ti.com/product/SN74LVTH125); [data sheet](../datasheets/sn74lvth125.pdf) SCBS703I, whose list of packages (11 Nov 2025) gives the DR as active; [DigiKey](https://www.digikey.ca/en/products/detail/texas-instruments/SN74LVTH125DR/374380). One of its four gates is spare. |
| RN1 | YC358TJK-0710KL | 1 | 10-pad array | 10K x 8, as on V4: exactly the eight enables |
| R1 | 10K | 1 | 0805 | Pull-up on the data chips' direction |
| J1 | 1 x 2 pin header, 0.1", and a shunt | 1 | Through-hole | +5 V to the Pt (3.3) |
| J2 | 2 x 10 pin header, 0.1" | 1 | Through-hole | The spare pins, for a logic analyser, wired as V4's U71 |
| D1, D2 | LEDs, with their resistors | 2 | 0805 | One on the Pt's 3.3 V, one driven by the FPGA |
| The Br's sockets | PPPC142LFBN-RC, PPPC062LFBN-RC | 4, 2 | Through-hole, 8.5 mm tall | As V4, with Alchitry's header kit and M2 standoffs ([CPUCard.md](CPUCard.md) 8.2) |
| | 100 nF, X7R | 17 | 0805 | Four at each 16-bit chip, one at U_OUT |
| | 10 uF | 2 | 1206 | 3.3 V, by the translators |
| | 100 uF | 1 | 1206 | +5 V, at the edge connector |
| Lead | Micro HDMI to HDMI, panel-mount | 1 | | Brings the picture to the bracket. Such leads exist ([an example](https://www.innov8wholesale.com/products/micro-hdmi-to-hdmi-female-panel-mount-extension-cable-4k-60hz)); none is picked. |

* **DipTrace's vendor libraries** hold the two 16-bit parts as SN74LVTH162244DL and SN74LVTH162245DL, the tube versions. They don't hold the SN74LVTH125. The 74LVT125D,118 there has the standard '125 pinout too. [VideoCardPCB.md](VideoCardPCB.md) 2 gives every part's DipTrace source. The three parts' pinouts, and the card's netlist, agree with TI's data sheets, and so do their land patterns (VideoCardPCB.md 2).
* **The bracket** has no part number yet. I couldn't check one.
* **The resistor and capacitor counts** are a starting point.

### 13.2 Layout

* **Edge connector:** the earlier VGA card has one ready, the pattern `16BIT_ISA_EDGE` in [`schematic/VGA`](../schematic/VGA). Its rows A and C are on the component side, as on an ISA card.
* **Br:** its DipTrace part is in the repository: [`Card_BrWide.elixml`](../fpga/video/Card_BrWide.elixml), the symbol with its footprint, and [`Card_BrWide.libxml`](../fpga/video/Card_BrWide.libxml), the footprint alone. [`gen-card-diptrace.ps1`](../fpga/video/gen-card-diptrace.ps1) makes both from the card's pin list. It runs V4's two scripts as they are, the first with `-Mount Upright`, since their default is V4's mirrored pattern for an upside-down Br. Then it puts right the words they write for an Au underneath, and outlines the Br's DF40 plugs. The part was checked against the pin list on 17 Dec 2026, but hasn't been imported into DipTrace. From `V2`:

  ```powershell
  powershell -ExecutionPolicy Bypass -File fpga\video\gen-card-diptrace.ps1
  ```

* **Pins:** inside each bank they can be swapped to suit the layout, except the slot clock, which wants a clock-capable pin. After a swap, change the lists in `gen-card-pins.ps1` and run it, then `gen-card-net.ps1` and `gen-card-diptrace.ps1`, and change `card.xdc` to match. `check-video.ps1` compares them. The pin test stays as it is: it checks the Pt's pins, whatever the card puts on them.
* **The stack's HDMI and USB sockets are on one edge** (3.1), so turn that edge towards the bracket.
* **Translators** by the edge connector, over solid ground. Four layers.
* **[VideoCardPCB.md](VideoCardPCB.md) 5 has the rest:** which way round the card is, how tall it is, where each part goes, and the nets to keep short.

## 14 The trial build and the simulations

Both used a throwaway sketch of the card's logic, kept outside the repository. The checks on the HDL in `fpga/video` are in 14.1 to 14.4.

**The build:** Vivado 2026.2, XC7A100T-2, 1024 x 768, with real pins for the slot, the Hd and the DDR3, 256 rows of text and the status line.

| Result | |
|---|---|
| LUTs | 5,596 of 63,400 (8.8 %). The DDR3 controller is 4,410 of them. |
| Block RAM | 44 of 135 |
| Clock generators | 3 of 6 MMCMs, 1 of 6 PLLs |
| Timing | Everything met. The slot's 100 MHz logic has 2.3 ns to spare, the pixel clock 7.4. |
| Pins | All legal, with no errors in Vivado's checks. They all match Alchitry's schematics of the Pt and the Hd, and each HDMI pair reaches the Hd's socket the right way round. |
| Pad to pad | AS to nEXP_ACK released 11.8 ns; AS to the data drivers off 11.4 ns |

**Built again with Project F's library** in place of my own HDMI encoder, it came out the same size: 5,591 LUTs, of which the library takes 165, and 44 block RAMs. Everything was met again, with 7.7 ns to spare on the pixel clock.

**The simulations:** V4's own `roscoe_top.v` ran the bus. A model of the 68030 ran the cycles, with the slowest delays from `roscoe_timing.xdc`. The DDR3 was the model that comes with Vivado's controller.

| Run | What it checked | Result |
|---|---|---|
| Main | The accesses in 6.3, with the screen off, then at 1024 x 768 in 8 and 16 bits per pixel | 0 errors. All 512 reads of known data were right, and so were all 18,504 pixels compared. |
| Screen first | The 68030's worst case | 0 errors. Longest read 29 clocks, longest write 6. |
| 5 clocks | The faster acknowledge (6.4) | 0 errors in 272 reads. nEXP_ACK never dropped out, and was always gone by the next cycle. |
| Text | Text cells, the status line, fonts and the palette through the slot, in every size and at every alignment. The refresh interrupt. Scrolling, the cursor and the status line, in whole frames at all three resolutions. | 0 errors. All 3,028 reads were right, and so were all 6.9 million pixels compared. |
| HDMI | Project F's library, with Vivado's models of the FPGA's serialisers. A model of a display found the words in the bit streams, decoded them, and compared every pixel and sync with what went in: text at 25.2 MHz, then random colours at 65 MHz. | 0 errors in 696,320 pixels. All 256 levels of red, green and blue came through. Five deliberate mistakes, such as two swapped colours or an inverted pair, all showed up. |

**The text run** compared each pixel with a separate model of what the registers and the text memory should show:
* It scrolled over the end of the ring, and rewrote the registers half-way down a frame, which left that frame whole.
* It had the cursor on, off, steady and blinking, with random shapes and places, in the text, in the status line and out of view.
* It had no status rows, all eight, and every number between. The status line stayed where it was when the text scrolled, and a reset took it away.
* Of 400 longwords written across the start of the vertical blank, none was split between two frames.
* Eight fonts from `fonts/`, copied in as they are, came out right.
* DDR3 never became ready in it, so text mode works without it.
* **It does notice mistakes:** five faults put into the status line's logic on purpose, one at a time, all showed up.

The first three runs are older. They had 64 rows of text and no status line.

**What they don't show:** the LVTH chips' real delays, ringing and ground bounce in the slot, real DDR3 start-up, or a real display.

**What they left out:** bytes and words in graphics memory. Every access to DDR3 was an aligned longword. Phase 3's checks have them (14.3), and phase 4's try them through the slot (14.4).

**A note for the DDR3 controller:** Alchitry's own project sets a CAS latency of 5. At 800 Mb/s that's 12.5 ns, and the -125 grade it names needs 13.75. The trial used 6, and so does phase 3.

### 14.1 Phase 1's HDL

[`check-video.ps1 -Phase 1`](../fpga/video/check-video.ps1) runs these and prints PASS or FAIL, in about 3 minutes:

| Check | What it covers | Result |
|---|---|---|
| `tb_testcard` | Two whole frames in each resolution: every sync against VESA's table, and every pixel against a model that works out its colour from its place | 0 errors in 3,147,264 pixels |
| `tb_pixclk` | The pixel clock, with Vivado's model of the clock generator. Every change of resolution, requests in the middle of a change, a lock that's lost, and one that doesn't come. | 0 errors. Every register is written with what Vivado itself would use, and the pixel clock never gives a short pulse. |
| `tb_hdmi_test` | The whole design, from the button and the serial line to the LEDs and the HDMI pins, with a model of a display on those pins | 0 errors in 195,495 pixels |
| The build | XC7A100T-2, with the real pins | 518 LUTs, 320 flip-flops and no block RAM. 7.4 of 15.4 ns to spare on the pixel clock at 65 MHz. It would meet its timing at speed grade -1 too. |

Two more checks were done once, outside the script:
* **Deliberate mistakes:** 38 of them, one at a time, such as a porch a pixel short, a wrong register value or two swapped colours. Two got past `tb_hdmi_test` at first, so it was made stricter. It now catches those too.
* **The finished design:** Vivado's netlist of the placed and routed logic, simulated from its pins for one whole frame in each resolution. 0 errors in 1,573,632 pixels.

**What they don't show:** a real clock generator's lock, the Hd, a lead or a display.

### 14.2 Phase 2's HDL

`check-video.ps1 -Phase 2` runs these, in about 4 minutes. Without `-Phase` it checks every phase.

| Check | What it covers | Result |
|---|---|---|
| `tb_textmode` | The text engine and its registers. Reads and writes of any bytes, anywhere in the memory map. Whole frames in all three resolutions, with random text, fonts and registers, and new registers written in the middle of each. Blinking. | 0 errors in 19,974,656 pixels and 62,100 reads. Of 600 longwords written to the registers across the start of the vertical blank, none was split between two frames. |
| `tb_text_test` | The whole test, from the button and the keyboard up to the HDMI library: every screen and every command, then 600 random keys. After each key it compares all of the text, the status line and the registers with what they should be. | 0 errors in 1,571 such comparisons and 26 whole frames |
| `tb_text_hdmi` | The way from the text in memory to the HDMI pins, with a model of a display on them: the top of a screen in each resolution | 0 errors in 103,621 pixels |
| The build | XC7A100T-2, with phase 1's pins | 1,061 LUTs and 1,031 flip-flops. 41 block RAMs for the text engine, as in 5.1, and 32 for the test's own copy of its screens. 6.8 of 15.4 ns to spare on the pixel clock at 65 MHz. It would meet its timing at speed grade -1 too. |

The pictures are compared with a separate model. It finds the character and the dot under each pixel by division, where the design counts its way down the screen.

Two more checks were done once, outside the script:
* **Deliberate mistakes:** 85 of them, one at a time, such as a wrong font bit, a cursor that starts a line late, or a new row that isn't emptied. Four got past the benches at first, so those were made stricter. They now catch all 85.
* **The finished design:** Vivado's netlist of the placed and routed logic, simulated from its pins for one whole frame of four screens, one of them with typed text and the status line. 0 errors in 1,880,832 pixels.

**What they don't show:** a real monitor, or the slot. The test reaches the card's memory and registers inside the FPGA, not through the slot's handshake.

### 14.3 Phase 3's HDL

`check-video.ps1 -Phase 3` runs these, in about 45 minutes, most of it `tb_blit_ddr3`. First Vivado makes AMD's DDR3 controller, from [`ddr3_pt.prj`](../fpga/video/ddr3_pt.prj). So none of AMD's files are in the repository. The figures are revision 2's, with the blitter and the mouse pointer, from 18 Dec 2026. The benches of the blitter and the pointer themselves, `tb_blit`, `tb_blit_ddr3` and `tb_pointer`, are in [VideoAccel.md](VideoAccel.md) 7.1.

| Check | What it covers | Result |
|---|---|---|
| `tb_gfxmem` | Graphics memory: how the 68030 and the screen share the DDR3. All of its 1,048,576 blocks of 16 bytes have places of their own. Reads, and writes of any bytes, on their own and against line fetches. A DDR3 that stalls. Resets while everything is under way. The blitter's port is tied off here; `tb_blit` uses it. | 0 errors in 27,041 reads and writes. However busy the 68030 was, a line that had waited 10 us went first. Even with writes as fast as the queue would take them, far faster than the slot allows, no line fetch took more than 12.2 us. |
| `tb_videocard` | The card without its slot: the whole memory map and every register, before the DDR3 is ready and after. Whole frames in all three resolutions, each with random modes, places, colours and pictures, while the 68030 reads and writes as fast as it can. New registers in the middle of a frame. The picture comes through the pointer, hidden. | 0 errors in 23,104,129 pixels and 46,797 reads and writes. Of 900 longwords written to the registers across the start of the vertical blank, none was split between two frames. |
| `tb_gfx_test` | The whole test, from the button, the keys and the PC's commands up to the HDMI library: all seven screens, scrolling, the report's numbers, the memory test with and without the blitter, the mouse pointer at the edges and over text, and mistakes for it to find. The bench draws the pointer over every frame of its own model. | 0 errors in 28 whole frames, 14,124,288 pixels, and 394 rounds of the memory test, 200 of them whole, half of those with the blitter |
| `tb_gfx_hdmi` | The way from the DDR3 to the HDMI pins, with a model of a display on them: the top of the report and of five graphics screens | 0 errors in 137,483 pixels |
| `tb_ddr3` | The same test with AMD's real DDR3 controller, and the model of the DDR3 chip that comes with it. The memory test at the slot's full speed, then the top of a picture at 1024 x 768 and 16 bits per pixel. To be quick enough, the memory test does only 8 longwords of every 2 MB, without the blitter's rounds, which would take hours here (`tb_blit_ddr3` has the blitter with this controller), and the picture only 4 lines. | 0 errors in 1,336 longwords and 4,096 pixels. The longest line fetch took 2.69 us, the longest read 0.47 us, and no line came late. |
| The build | XC7A100T-2, with phase 1's pins and the DDR3's 48 | 9,442 LUTs, 8,673 flip-flops, 50 block RAMs and 2 DSP blocks (revision 1: 6,987, 6,581, 44 and none). The card's 100 MHz logic has 0.9 of 10 ns to spare, and the pixel clock 7.6 of 15.4. The slowest path is the DDR3 controller's reset, on its way to the blitter's registers: a wire of 7.9 ns. |

The first four use a stand-in for AMD's controller, because whole frames take too long to simulate with the real one. The stand-in keeps the same rules, and reports a design that breaks one. It answers irregularly, and later than the real one did in `tb_ddr3`.

**Three things about the build:**
* **Vivado warns that it ignores the DDR3's reference voltage,** the 0.675 V that the data inputs of bank 15 compare with. It doesn't ignore it. I had it write the same design with 0.600, 0.675 and 0.750 V and without any, and each of the four bitstreams has a setting of its own for that bank.
* **It's for speed grade -2 only.** AMD makes the -1 for DDR3 at 667 Mb/s, and this runs at 800. A Pt with a -1 would need a build of its own (Section 17).
* **AMD's controller brings findings of its own** in Vivado's checks. The script knows them by name, and fails on any other. Since revision 2 it also knows one of the blitter's: its two DSP blocks have no output register ([VideoAccel.md](VideoAccel.md) 5).

Two more checks were done once, outside the script:
* **Deliberate mistakes:** 112 of them in revision 1, one at a time, such as a read that overtakes the writes before it, a line that's asked for too late, or a green that never gets full. Eight got past the benches at first, so those benches were made stricter, and three more mistakes like them were added. They now catch all 112. Revision 2 had 30 more, in the blitter, `gfxmem.v`'s new port, the pointer and the slot's new bits ([VideoAccel.md](VideoAccel.md) 7.2).
* **The finished design:** Vivado's netlist of revision 1's placed and routed logic, simulated from its pins with the stand-in in place of AMD's controller. The first 200 lines of the report at 640 x 480, of a picture at 800 x 600 and 8 bits per pixel, and of one at 1024 x 768 and 16 bits. All 492,800 of their pixels came out right. Revision 2's netlist hasn't been simulated.

**What they don't show:** whether real DDR3 works at this speed on a real Pt, how long it takes to start, or the heat. That's what the bench is for (15.3). And the slot, as in phase 2: the logic that plays the 68030 keeps to the slot's speed, but not to its handshake.

### 14.4 Phase 4's HDL

`check-video.ps1 -Phase 4` runs these, in about 14 minutes. There are two designs this time: the card itself, and the test of the Br's pins (15.4). The figures are revision 2's, with the blitter and the mouse pointer ([VideoAccel.md](VideoAccel.md)), from 18 Dec 2026.

| Check | What it covers | Result |
|---|---|---|
| The pins | `card.xdc` and `pin_test.xdc` against [`card_pins.csv`](../fpga/video/card_pins.csv), ball by ball | Both agree on all 92 |
| `tb_slot` | The card in a slot of V4, run by V4's own HDL from [`fpga/hdl`](../fpga/hdl), unchanged. A model of the 68030 runs the cycles, and every chip in between has the delays its data sheet gives, or for the card's LVTH chips a wider range (Section 4), drawn at random for each cycle and then set to four corners (6.3). Every size at every alignment, in every part of the memory map, then 1,500 random accesses. Every register, and a reset from V4. Both interrupts, each with a handler that reads LINE. A DDR3 that stops answering for 18 us. 1024 x 768 at 16 bits per pixel on the screen. The blitter and the pointer: a FILL with its interrupt, GO by longword, word and bytes, their registers, colours and picture. The slot's rules (2.4) on every cycle. | 0 errors in 4,761 reads compared, and the right bytes taken by every write |
| `tb_pins` | The pin test, on a Br with nothing on its holes: first clean, then with two pairs of pins joined (one of them across two connectors), a pin on a supply and one on ground, then clean again | Each report named what it should. Every pin that should toggle did, at its own frequency: 92 pins, then 86, then 92 again. |
| The card's build | XC7A100T-2, with the pins in `card.xdc` | 8,127 LUTs, 7,805 flip-flops, 50 block RAMs and 2 DSP blocks (revision 1: 5,848, 5,757, 44 and none). The card's 100 MHz logic has 1.4 of 10 ns to spare, and the pixel clock 7.2 of 15.4. From AS at its pin to the pins it releases, 3.9 to 10.8 ns, where `card.xdc` allows 12. For speed grade -2 only, as in 14.3. |
| The pin test's build | XC7A100T-2, with the pins in `pin_test.xdc` | 1,918 LUTs, 4,017 flip-flops and no block RAM. 2.7 of 10 ns to spare, and 1.1 at speed grade -1. Its first build missed the -1 by 0.6 ns, so its walk now decides what the pins do a clock ahead. |

**What `tb_slot` saw,** besides the cycle lengths in 6.3 and the interrupts in Section 9:
* **Before the FPGA had loaded,** the card drove nothing, and a read of its registers ended in V4's bus error after 15.2 us. BUF_EN\* came on 0.7 us after it loaded.
* **Before the DDR3 was ready,** the ID, the version, the power-up page, font 0 and the palette all read right. Graphics memory read 0, and dropped writes.
* **A reset from V4** put every register back, and left the memory as it was.
* **When AS rose,** nEXP_ACK was released within 21.8 ns, nEXP_DATA_EN within 21.8, and the card's data drivers were off within 23.0. V4's buffers (U54-U57) then let go of the 68030's data bus within 48.6 ns of AS. The 68030 allows 50 (#29A). With TI's figures for the LVTH chips, in a second run, these were 19.9, 19.9, 21.6 and 46.7 ns (Section 4).
* **The card's data drivers and V4's buffers** were both on EXP_D for 0.2 ns at most (0.7 in the second run), and always with the same data.
* **The blitter's interrupt:** a FILL of 3 rows that asked for one brought IPL 3 to the 68030 0.34 us after the GO's write.

Two more checks, outside the script, as for the other phases:
* **Deliberate mistakes:** 20 of them, one at a time, in revision 1. 15 were in the card's logic, such as a write's data taken too early, nEXP_ACK held past AS, the wrong byte lanes for a word, or the raster interrupt a line late. 5 were in the pin test, such as two joined pins that it doesn't notice, or the pins read a clock too late. All 20 showed up. One got past `tb_slot` at first: a read that could take the late answer to the read before it. The bench now reads another block after the stall, and catches it. Two more showed up only at the end of a long run, so both benches now stop as soon as the result is plain. Revision 2 had 30 more, in the blitter, the pointer and the slot's new bits ([VideoAccel.md](VideoAccel.md) 7.2).
* **The finished design: not done this time.** In 14.1 to 14.3 Vivado's netlist of the routed logic was simulated from its pins. `tb_slot` reaches inside the card in some 40 places, mostly to skip to the end of a frame, so that needs a version of the bench of its own.

**What they don't show:** the slot on real hardware. That's the traces and their real loads, ringing and ground bounce, and V4's own timing as built. The LVTH chips' delays are TI's, at its 50 pF (Section 4). The DDR3 is the stand-in, as in 14.3. And the Br's real holes: that's the pin test's job.

## 15 Build plan

**On the bench, with only the Pt and the Hd, powered over USB.** This proves the picture, the memory and the arbitration before any PCB is made:

| Phase | What | What it settles |
|---|---|---|
| 1 | An HDMI test of our own, with Project F's library: one picture in all three resolutions (15.1). **Written and simulated on 17 Dec 2026; not yet run on hardware.** | The library, the Hd's jumpers, changing the pixel clock at run time, and whether the monitor takes 800 x 600 and 1024 x 768 |
| 2 | The text engine, with the built-in font and eight test screens (15.2). **Written and simulated on 17 Dec 2026; not yet run on hardware.** | Cells, colours, scrolling, the cursor, the status line, the 25-row layout, and the larger text screens |
| 3 | DDR3 and graphics. Logic in the FPGA plays the 68030 and reads and writes at the slot's full speed. Pictures can come over USB (15.3). **Written and simulated on 17 Dec 2026; revision 2, with the blitter and the mouse pointer, on 18 Dec 2026. Not yet run on hardware.** | DDR3's start-up time and memory test, the blitter on real DDR3, no late lines over hours, loading time, the real current at 5 V, and temperature |
| 4 | The slot logic, in simulation against V4's HDL, with the real pins. Then the Br on the Pt, with a different frequency on each pin, checked at the Br's holes (15.4). **Written and simulated on 17 Dec 2026; the card's revision 2, with the blitter and the mouse pointer, on 18 Dec 2026. Neither bitstream has run on hardware yet.** | Every size and byte lane, fonts and the palette, reset, interrupts and timing; and the pin list, before the PCB is ordered |

**The bench can't show** the translators, the slot's timing on real hardware, or ground bounce. Phases 6 to 10 do.

**Then the PCB:**

| Phase | What | What it settles |
|---|---|---|
| 5 | Schematic and layout, in DipTrace. **Started 17 Dec 2026:** [VideoCardPCB.md](VideoCardPCB.md) has the parts, every connection, a check for the schematic's netlist, and the layout's rules. | The schematic can be drawn now. The layout needs only Section 17's measurement of the SIMM: the Hd's model and TI's data sheets are in. |
| 6 | The bare card on a bench supply, then with the Pt | No shorts, 3.3 V at the translators, every enable high until the FPGA loads |
| 7 | In SLOT1, with phase 4's bitstream: the ID and SCRATCH registers | The slot's handshake. Scope nEXP_ACK and nEXP_DATA_EN, or put a logic analyser on J2. Section 17's two checks on the slot go here. |
| 8 | Text memory, then a scrolling console from the BIOS | 32-bit writes, and a useful screen |
| 9 | The refresh interrupt | Section 9 |
| 10 | Graphics memory: a full test through the slot, with the screen on | All sizes and lanes, and ground bounce with every data line switching |
| 11 | 5-clock cycles, then the blitter and the mouse pointer through the slot ([VideoAccel.md](VideoAccel.md)). Phase 4's bitstream has both. | Speed |

### 15.1 Phase 1: the HDMI test

You need the Pt, an Hd, a USB-C cable, a micro HDMI to HDMI lead and a computer monitor. Nothing of Roscoe is involved.

**Without an Hd, the Pt can be tried alone.** Load the file as below. LEDs 3, 5 and 7 then show that the FPGA runs, LEDs 0 to 2 step through the resolutions, and the button and the serial port work. LED 4 stays off.

- [ ] **Check the Hd's jumpers.** Both of port 1's, SJ1 and SJ2, have to be closed with solder. The key beside them shows closed as Tx and open as Rx. They probably are closed (3.1).
- [ ] **With the USB cable out, plug the Hd onto the Pt,** with both logos the same way up. The notch in the Hd's edge goes over the Pt's LEDs.
- [ ] **Connect the monitor to port 1,** the HDMI socket nearer the Pt's USB socket. The two are only about 12 mm apart, so slim plugs help.
- [ ] **Plug in the USB cable, and load [`hdmi_test_2026-12-17.bin`](../fpga/video/bitstream)** with Alchitry's loader. Choose the Pt, and load the FPGA only, not its flash. The test is then gone at power-off.
  * The Pt's status LED, marked Done, turns from red to green. It's under the Hd's corner by the USB socket, so look in from the side.
- [ ] **Compare the screen with the picture below.** Left alone, it goes to the next resolution every 10.7 seconds. The screen goes dark each time, until the monitor has found the new picture.
- [ ] **Press the Pt's button,** marked Reset. Each press goes to the next resolution, and stays there.
- [ ] **Try the serial port:** 115,200 baud, 8N1. The keys `1`, `2` and `3` pick a resolution, and `a` lets it go round again. It echoes what you type. If Windows shows two ports for the Pt, try the higher one first.
- [ ] **Note for each resolution** what the monitor says it's getting, and whether the white line shows on all four sides. Then try a television, if one should work too.

![The test picture at 1024 x 768, from the simulation](../fpga/video/testcard_1024.png)

What the picture shows, from the top:
* **a white line round the edge,** one pixel wide (on a white page you can't see it above);
* **eight colour bars:** white, yellow, cyan, green, magenta, red, blue, black;
* **four ramps,** red, green, blue and grey, each rising evenly through all 256 levels;
* **white squares at the bottom left:** one for 640 x 480, two for 800 x 600, three for 1024 x 768;
* **a small white bar** that creeps right from the middle, one pixel a frame, and jumps back after about 4 seconds.

The eight LEDs are in a row beside the button. LED 0 is the farthest from it.

| LED | What it shows |
|---|---|
| 0, 1, 2 | The resolution: 640 x 480, 800 x 600, 1024 x 768 |
| 3 | The pixel clock is running |
| 4 | A display is plugged in |
| 5 | It's going round by itself |
| 6 | The button is down |
| 7 | Blinks about once a second, counting frames |

**If something's wrong:**

| Symptom | Likely cause | Check |
|---|---|---|
| The status LED stays red | The load failed | Load it again, with the Pt chosen in the loader |
| LED 4 is off | SJ1 or SJ2 is open, or the lead is in port 2. Some monitors also drop this signal while they're asleep. | Both jumpers, the port, and the monitor's input |
| LED 4 is on, but there's no picture in any resolution | The monitor is set to another input, or the lead is bad | The monitor's input; another lead |
| No picture in one resolution | The monitor doesn't take it | Try another monitor. This is what the test is for, so note it. |
| Sparkling dots, or a picture that comes and goes | The lead, or the Hd not fully seated | 640 x 480 first, then a shorter lead |
| A side of the white line is missing | The monitor enlarges the picture (overscan) | Its picture size: 1:1, or "just scan" |
| The ramps are flat at both ends | The monitor expects a television's range of levels | Its HDMI range: full, or PC |
| LED 3 is off, or a colour is wrong | A fault in the design | Note which, and in which resolution |

**To build it again** after a change, run `fpga/video/check-video.ps1 -Phase 1` until it prints PASS. It leaves the new bitstream in `%TEMP%\roscoe-check-video\impl`.

### 15.2 Phase 2: the text engine

It needs the same things as phase 1. Do phase 1 first, because it shows which resolutions the monitor takes.

The text engine and its registers are the card's own. In this test a small console inside the FPGA, [`text_console.v`](../fpga/video/text_console.v), does the 68030's part. It reaches them only as the 68030 will: through the card's memory, its registers and its reset.

- [ ] **Load [`text_test_2026-12-17.bin`](../fpga/video/bitstream)** as in 15.1, into the FPGA only. A page of text appears, with the cursor blinking in its top left corner.
- [ ] **Press the button once, and compare the screen with the picture below.** That's screen 1.
- [ ] **Step through all eight screens** with the button, and check each against the first table.
- [ ] **Type something over the serial port,** at 115,200 baud, 8N1. It appears after the `>` near the bottom of the screen, and the cursor goes with it. Enter starts a new line, Backspace works, and at the bottom the text scrolls.
- [ ] **Try the commands** in the second table.
- [ ] **Note** which screens are easy to read on your monitor, and any character or colour that looks wrong.

![Screen 1, from the simulation](../fpga/video/textscreen_640.png)

| Screen | What it shows | What to check |
|---|---|---|
| 0 | The test page at 80 x 25, with the registers as a reset leaves them | It's centred, with black above and below. The word "blinking" and the block after "a cell's own cursor" come and go together. |
| 1 | The same page, with a blue border and a status line. The cursor goes through its six shapes, 2.7 seconds each. | Blinking underline, underline, blinking half block, blinking block, block, and no cursor. The clock counts from when the FPGA loaded. |
| 2 | 80 x 30, which fills 640 x 480 | The white line shows on all four sides |
| 3 | 100 x 37 at 800 x 600 | The same |
| 4 | 128 x 48 at 1024 x 768 | The same |
| 5 | 80 x 60, with a font of 8 lines | The same |
| 6 | Eight fonts from `fonts/` | Each sentence is in the font named above it |
| 7 | All 256 rows of the text memory scroll by, 12 rows a second | The text moves cleanly, and the status line stays put |

| Type | What it does |
|---|---|
| `\0` to `\7` | Goes to that screen, as new |
| `\c` | The cursor's next shape. On screen 1 this also stops the shapes from changing by themselves. |
| `\s` | The status line, on or off. Where the text fills the screen, it gives up its last row. |
| `\p` | Type in the status line, and back |
| `\f` | The next font, for all of the text |
| `\u`, `\d` | Look one row further up or down |
| `\a` | Scroll without stopping, or stop |
| `\e` | Erase the screen |
| `\b` | Blank the screen, and back |
| `\\` | A backslash |

Every screen starts from a copy that the FPGA keeps, so nothing you type or erase lasts. The LEDs are as in 15.1, except that LED 5 shows that the text is scrolling by itself.

**If something's wrong,** look in 15.1's table first. What phase 1 gets right and phase 2 doesn't is probably a fault in the design, so note the screen's number and what it looks like.

**To build it again** after a change, run `fpga/video/check-video.ps1 -Phase 2`. The new bitstream is then in `%TEMP%\roscoe-check-video\impl2`. The screens and fonts come from [`gen-text-data.ps1`](../fpga/video/gen-text-data.ps1). Run that first if you change them.

### 15.3 Phase 3: DDR3 and graphics

It needs the same things as phases 1 and 2, and a USB power meter if you have one. Do those two first: this test sends its picture the same way, and its first screen is text.

The card's side is the card's own logic: graphics memory, the graphics modes, the registers and the text engine. Beside it, more logic plays the 68030 ([`player_main.v`](../fpga/video/player_main.v)). It draws the pictures, and then tests the DDR3 without a pause, at the slot's full speed: an access every 310 ns. In four rounds of every eight, the blitter turns every bit over between the writing and the reading, so the blitter is tested on real DDR3 too ([VideoAccel.md](VideoAccel.md)). At every vertical blank it also does what an interrupt routine would: it reads the registers, scrolls, moves the mouse pointer, and keeps a report up to date.

- [ ] **Load [`gfx_test_2026-12-18.bin`](../fpga/video/bitstream)** as in 15.1, into the FPGA only. The report appears, as in the first picture below. (`gfx_test_2026-12-17.bin` is revision 1, without the blitter and the pointer.)
  * Use a USB 3 port, or one made for charging. A plain USB 2 port only has to give 0.5 A, and this test may want more.
- [ ] **Read the report.**
  * "DDR3 ready after" is how long the DDR3 took to start. Write it down: nobody knows it yet.
  * LED 5 is on, and LED 6 is off.
  * The memory test finishes a round about every 3 seconds, and there are 0 wrong longwords.
- [ ] **Make a mistake on purpose,** to see that the test finds one. Over the serial port, at **2,000,000 baud**, 8N1, type `e`. Within a round or two the report shows 1 wrong longword and where it was, and LED 6 goes on. `c` clears it.
- [ ] **Step through the six graphics screens** with the button. Compare each with the second picture below.
- [ ] **Type `s` on each of them.** The picture glides up until the other one has taken its place, and back. It should move evenly, and never tear.
- [ ] **Type `p`,** on the report and on a graphics screen. The mouse pointer appears, an arrow, and moves 3 pixels across and 2 down or up each frame. It bounces off the edges, which it passes by 16 pixels, so part of it hangs off each edge in turn. It should glide evenly and never tear, over text and graphics alike. `p` again hides it.
- [ ] **Show a picture of your own,** from a PowerShell window in `V2`. Put in the Pt's port and your file:

  ```powershell
  powershell -ExecutionPolicy Bypass -File fpga\video\gfx-test.ps1 -Port COM5 -Screen 5 -Picture photo.jpg -Verify
  ```

- [ ] **Leave it on screen 6 for some hours,** overnight if you can, and scrolling. That's the mode that asks most of the DDR3. This adds the report to a file every ten minutes, until you press Ctrl+C:

  ```powershell
  powershell -ExecutionPolicy Bypass -File fpga\video\gfx-test.ps1 -Port COM5 -Log night.txt
  ```

  Afterwards, go back to screen 0. There must be 0 wrong longwords, and 0 late frames on every screen.
- [ ] **Measure the current** with the USB meter: before you load the test, on the report, and on screen 6.
- [ ] **Time the loading, if you like.** This one needs the test in the Pt's flash, in place of what's there now. Then film the status LED in slow motion while you plug the USB cable in, and count the frames from red to green.

![The report, from a simulation](../fpga/video/gfxreport_640.png)

The numbers in this picture come from a simulation with a stand-in for the DDR3, so yours will differ.

![Pictures A and B at 8 bits per pixel (left) and 16 (right), from a simulation](../fpga/video/gfxscreens_640.png)

Screens 1 to 6 each have two pictures, A and, right below it in memory, B. Here are both at 640 x 480, with 8 bits per pixel on the left and 16 on the right:
* **A, at the top:** eight colour bars; red, green, blue and grey, each rising to the right; a fine chessboard of single pixels; and two thin diagonals. The diagonals are straight only if every line is in its place. At 8 bits per pixel there are 8 steps of red and green and 4 of blue, so the greys have a tint. That's the palette, and not a fault.
* **B, below:** all 256 colours of the palette, or at 16 bits per pixel a smooth field.
* **A white line** runs round both, one pixel wide.

| Screen | Mode |
|---|---|
| 0 | The report, in text mode at 640 x 480 |
| 1, 2 | 640 x 480, at 8 and 16 bits per pixel |
| 3, 4 | 800 x 600, the same |
| 5, 6 | 1024 x 768, the same |

| Key | What it does |
|---|---|
| `0` to `6` | Goes to that screen |
| `s` | Scrolls from A to B and back, or stops |
| `r` | Sends the report as text |
| `c` | Clears the results: the rounds, the wrong longwords, and the times and frames of every screen |
| `e` | Makes one mistake, for the memory test to find |
| `p` | Shows the mouse pointer, or hides it |

**What to write down,** and what to expect:

| What | Expect | Goes into |
|---|---|---|
| DDR3 ready after | More than 0.7 ms. How much more isn't known. | Section 12 |
| Wrong longwords | 0, however long it runs | |
| The longest line fetch | Well under 20 us, which would be too late. On screen 6 AMD's controller took 2.69 us in simulation, and the others need less. | 5.3 |
| The longest 68030 read | Under 1.8 us, the worst case in 6.3. AMD's controller took 0.47 us in simulation. The test doesn't read graphics memory while it blits: it waits for the blitter to finish. This is the card's part of a read; the 68030's whole cycle is a little longer. | 6.3 |
| Late frames | 0 | 6.1 |
| The FPGA's temperature, after an hour | Below 85 C, the limit for a commercial-grade part ([DS181](../fpga/ds181_Artix_7_Data_Sheet.pdf)) | |
| The current at 5 V | Under 0.6 A, my estimate for the whole card, with its translators | 3.3 |
| The loading time | 0.08 to 0.23 s | 3.3, Section 12 |

The LEDs are as in 15.1, except for two: **LED 5** shows that the DDR3 is ready, and **LED 6** that something went wrong, a wrong longword or a late line.

**If something's wrong,** look in 15.1's table first. Then:

| Symptom | Likely cause | Check |
|---|---|---|
| LED 5 stays off, and "DDR3 ready after" shows a dash | The DDR3 didn't start | Load it again. If that doesn't help, the FPGA's speed grade comes first (Section 17). |
| Wrong longwords | The DDR3 is at its limit, or the design is wrong | Note the address and both values. The same wrong bit every time points to one data line, and errors that only come when it's warm point to timing. If it read the exact opposite of what it expected, every bit turned over, the blitter missed that part: in half of the rounds the blitter turns every bit over before the reading. |
| Late frames | A line took more than 20 us to arrive | Note the screen and its longest fetch |
| A jagged diagonal, or a picture that jumps | A fault in the design | Note the screen |
| No answer to the keys | The terminal program can't do 2,000,000 baud, or it's the wrong port | `gfx-test.ps1 -Port COM5 -Key 1`, and the other port |

[`gfx-test.ps1`](../fpga/video/gfx-test.ps1) has been tried only against the simulation, not on a real serial port. Its commands can also write and read the card's memory and registers at any address ([`player_serial.v`](../fpga/video/player_serial.v)).

**To build it again** after a change, run `fpga/video/check-video.ps1 -Phase 3`. The new bitstream is then in `%TEMP%\roscoe-check-video\impl3`. The report's text and the palette come from [`gen-gfx-data.ps1`](../fpga/video/gen-gfx-data.ps1). Run that first if you change them.

### 15.4 Phase 4: the slot's logic, and the Br's pins

Two bitstreams this time. The first is the card itself, for its PCB. The second tests the Br's holes before the PCB is drawn.

**The card, [`card_top.v`](../fpga/video/card_top.v),** is phase 3's memory and picture with the slot's handshake ([`slot.v`](../fpga/video/slot.v)) and the rest of the registers ([`slotregs.v`](../fpga/video/slotregs.v)), in place of the logic that played the 68030. It was checked in a simulated V4 slot (14.4), and its real test comes with the PCB, in phases 6 to 10. On the Pt and the Hd alone it can only show that it loads:

- [ ] **Load [`card_2026-12-18.bin`](../fpga/video/bitstream)** into the FPGA only, as in 15.1. The screen shows the card's own page at 640 x 480: "Roscoe video card" in a blue bar, then "Logic version 2" and its addresses, the blitter's and the pointer's among them. (`card_2026-12-17.bin` is revision 1, without the blitter and the pointer.)
  * LEDs 3, 4 and 5 are on: the pixel clock, the display and the DDR3. LED 7 blinks.
  * LEDs 1, 2 and 6 are off. The FPGA's pull-ups on AS, the two selects and the reset keep the slot's logic idle. LED 0 may light or flicker: it watches the slot clock's pin, which is open.
  * Its real work starts in the slot, at phase 7. [`card_top.v`](../fpga/video/card_top.v) says what each LED means there, and what J2 carries.

**The pin test, [`pin_test_top.v`](../fpga/video/pin_test_top.v),** checks the 92 pins under the Pt, at the Br's holes. So a bad joint, a bridge or a wrong pin shows up before the card is made. You need the Pt, a Br Wide with nothing on its holes (Jeff's own, not V4's), the USB-C cable, a 1K resistor, and a scope or a frequency counter. **Only on a bare Br:** not on V4's, and not on the card once it's built. Their holes are wired to chips, and this test drives every pin.

- [ ] **Put the Pt on the Br,** right side up, as on the card (3.1). The Hd can stay on top or come off. Power it over USB.
- [ ] **Load [`pin_test_2026-12-17.bin`](../fpga/video/bitstream)** into the FPGA only.
- [ ] **Open the serial port** at 2,000,000 baud, 8N1, and press the Pt's button or any key. With nothing wrong, the report says:

  ```text
  Roscoe video card, pin test: the Pt's 92 pins on the Br
  PINS OK. All 92 toggle now:
    a hole marked n on J7-J10 gives n kHz, on J11-J14 n + 100 kHz,
    and Ln on J17-J20 200 + n kHz. A key or the button tests again.
  ```

  LED 5 is on and LED 6 off. A problem is listed by its pins, as "A3 and A5 are joined", "B33 is high with nothing driving it" or "L3 doesn't go high". Then LEDs 0-3 count the problems, and LED 6 is on.
- [ ] **Check every hole** with the scope or the counter, against the table below. A hole with a frequency of its own is connected, and to the right ball.
- [ ] **Make a fault on purpose.** Put the 1K resistor between the hole marked 3 on J7 and the one marked 5 on J8, its neighbour, and press the button. The report says "A3 and A5 are joined", LEDs 0-3 show 1, and both holes stop toggling. Take the resistor away and press again. The 1K keeps the current small, even while both pins toggle.

| Holes | The Pt's pins | Frequency |
|---|---|---|
| J7-J10, marked 3 to 78 | A3-A78 | The number, in kHz: 3 to 78 |
| J11-J14, marked 3 to 48 | B3-B48 | 100 kHz more: 103 to 148 |
| J17-J20, marked L0 to L7 | C29-C36 | 200 to 207 kHz |
| J11-J14, marked 51 to 78 | The FPGA's transceiver pins | None. They aren't I/O, and the card leaves them open (Section 4). |
| The rest: G, V+, R, RS, PR, DN, VS, 2.5, AP, AN, AR, AV, AG, and 43 to 49 on J17-J18 | Ground, power, configuration, the analogue inputs, and JTAG | Not tested |

The LEDs: 0-3 count the problems, up to 15. 4 is on while the report goes out. 5 means every pin passed, and 6 that one didn't. 7 blinks.

**If something's wrong:**

| Symptom | Likely cause | Check |
|---|---|---|
| "... and ... are joined" | A bridge between them, on the Br or on the Pt's connector | The two holes, and the socket pins under them |
| "... is high with nothing driving it" | It touches 3.3 V, or something on the hole drives it | Nothing may be on the holes |
| "... doesn't go high" | It touches ground | The hole and its socket pin |
| A hole is silent | A joint on the Br, or the Pt isn't seated | The joint. Push the Pt down. |
| A hole has another one's frequency | The list is wrong for that pin | Note the hole, and the frequency it has |
| No report | The terminal can't do 2,000,000 baud, or it's the wrong port | The other port |

**To build them again** after a change, run `fpga/video/check-video.ps1 -Phase 4`. The new bitstreams are then in `%TEMP%\roscoe-check-video\impl4` (the card) and `impl4p` (the pin test). The card's page comes from [`gen-card-data.ps1`](../fpga/video/gen-card-data.ps1), and the pin list from [`gen-card-pins.ps1`](../fpga/video/gen-card-pins.ps1). Run them first if you change them.

## 16 Decisions

**No question is open.** Every decision here is agreed or answered.

| # | Decision | Status |
|---|---|---|
| 1 | You have a Pt, and a Br Wide besides V4's. Do you also have an Hd? | **Answered:** the Br Wide on 17 Dec 2026, and on 18 Dec Jeff has an Hd too. So phases 1 to 4 can all run on the bench (3.4). |
| 2 | The Pt's and the Hd's schematics and the Pt's 3D model are in. Two things are still wanted: Alchitry's 3D model of the Hd, from its [pinout page](https://alchitry.com/tutorials/references/pinouts-and-custom-elements/), and TI's data sheets for the three LVTH parts, from its product pages (13.1). Will you download those too, or shall I? | **Answered 18 Dec 2026.** Jeff downloaded the Hd's model ([`Hd (1).step`](Hd%20%281%29.step); 3.1, 3.2 and [VideoCardPCB.md](VideoCardPCB.md) 5.2-5.3 use it), then TI's data sheets for the [SN74LVTH162244](../datasheets/sn74lvth162244.pdf), the [SN74LVTH162245](../datasheets/sn74lvth162245.pdf) and the [SN74LVTH125](../datasheets/sn74lvth125.pdf). Their delays are in Section 4: all inside what the simulation assumed, which leaves 3.3 ns of the 68030's #29A to spare (2.4) and 6.2 ns for the 5-clock cycle (6.4). Their pinouts and land patterns agree with the netlist and DipTrace's parts ([VideoCardPCB.md](VideoCardPCB.md) 2). |
| 3 | The card goes in SLOT1, with the stack on sockets and above the SIMMs | **Agreed 17 Dec 2026.** The Br can come off again, and no slot is lost (3.2). |
| 4 | No font flash: one font is built in, IBM's `VGA8.F16`, and the 68030 loads the other seven | **Agreed 17 Dec 2026** (7.6) |
| 5 | 25 rows, centred by default | **Agreed 17 Dec 2026.** Software can change it (7.1). |
| 6 | The text cell is the CPLD card's, 32 bits | **Agreed 17 Dec 2026** (7.2) |
| 7 | 8 bits per pixel go through a 256-colour palette, and the leftmost pixel is at the lowest address | **Agreed 17 Dec 2026** (8.2). Both differ from the CPLD card. |
| 8 | Three fixed resolutions, chosen at run time: 640 x 480, 800 x 600 and 1024 x 768 | **Agreed 17 Dec 2026** (8.1) |
| 9 | The interrupt is on A24 (nEXP_IRQ3) | **Agreed 17 Dec 2026** (Section 9), as the old plan had it |
| 10 | Project F's library drives the HDMI output, and the rest is in Verilog | **Agreed 17 Dec 2026** (Section 10) |
| 11 | A jumper in the Pt's +5 V line on the first card, not an ideal diode | **Agreed 17 Dec 2026** (3.3) |
| 12 | LVTH chips in SSOP-48, not V4's SOIC parts | **Agreed 17 Dec 2026** (Section 4). It's half the chips, and the resistors are inside. |
| 13 | The picture leaves the case through a panel-mount HDMI socket in the slot's bracket, on a short lead from the Hd | **Agreed 17 Dec 2026** (13.1) |
| 14 | The HDL goes in a new folder, `fpga/video`. It's written afresh, with ideas from the trial sketch. | **Agreed 17 Dec 2026.** It has the HDL of phases 1 to 4. |
| 15 | Scrolling: 256 rows of text memory, and one register for the row at the top | **Agreed 16 Dec 2026** (7.3) |
| 16 | The cursor: its row is counted in text memory, and one register sets on, blink and shape | **Agreed 16 Dec 2026** (7.4) |
| 17 | The status line: under the text, up to eight rows, in a memory of its own | **Agreed 17 Dec 2026** (7.5) |
| 18 | Graphics acceleration: a blitter, a mouse pointer, and sprites through the blitter, in new revisions of phases 3 and 4's HDL now, rather than in phase 11 ([VideoAccel.md](VideoAccel.md) decisions A1 to A6) | **Agreed 18 Dec 2026.** Phases 3 and 4 have it since revision 2. |

## 17 Still to check

* **On the Hd:** that port 1's two jumpers are closed, as they are in SparkFun's photo (3.1), and which of the two sockets is port 1. The 3D model doesn't say.
* **On the Pt, with the Hd on:** that its button can still be pressed. The models put it half under the Hd's edge (3.1).
* **On the Pt:** the FPGA's speed grade. The shops list a -2, and the trial used that. It isn't printed on the chip: AMD stopped that in 2017, and its lookup tool reads it from the square code on the chip ([XTP424](https://docs.amd.com/v/u/en-US/xtp424)). A -1 would run the DDR3 at 667 Mb/s instead of 800 ([DS181](../fpga/ds181_Artix_7_Data_Sheet.pdf)), which would still be enough. But phase 3's bitstream is for a -2, so if its memory test finds errors, this is the first thing to look into.
* **On the first card, in the slot** (phase 7): how soon after AS U54-U57 let go of the 68030's data bus. With TI's delays the simulation left 3.3 ns of the 68030's 50 (#29A, 2.4), and it doesn't count the traces or a load above TI's 50 pF (Section 4).
* **On the first card, in the slot** (phase 7): the high level on nEXP_ACK and nEXP_DATA_EN while U_OUT drives them against V4's 1K pull-ups to +5 V (Section 4). It should stay under 3.8 V, TI's limit for a '125 output that's high. The data sheet doesn't say what the output holds with current flowing into it, so this is unverified until then. If it's higher, look again before the card runs for long.
* **On the mainboard:** how high a SIMM's top edge stands in its socket, and the gap from SLOT1 to U18.
* **The Br's DipTrace part:** once it's imported, that its 3D model's holes sit on its pads in DipTrace's 3D view ([VideoCardPCB.md](VideoCardPCB.md) 5.3).
* **The power figure** (3.3), the DDR3's start-up time, and the loading time: all measured on the bench, in phase 3 (15.3).

**Noticed on the way,** and not changed:
* the NIC's address in the memory-map workbook, now inside VMEM (2.2);
* the card rules in [changes.md](changes.md) 1.4 and 1.6, which describe V3. Section 2.4 could replace them.

## Sources

* **The slot:**
  * wiring: [`schematic/RoscoeMainboardV4Final.net`](../schematic/RoscoeMainboardV4Final.net);
  * positions: V4's Gerbers (`RoscoeV4PCBFinal_gerber.zip`);
  * cycles and interrupts: [`busctrl.v`](../fpga/hdl/busctrl.v), [`dramctrl.v`](../fpga/hdl/dramctrl.v) and [`intctrl.v`](../fpga/hdl/intctrl.v);
  * delays: [`roscoe_timing.xdc`](../fpga/roscoe_timing.xdc);
  * rules and names: [NextPCB.md](NextPCB.md) 8 and [changes.md](changes.md) 1.6.
* **The boards:**
  * Alchitry's files: the schematics of the [Pt, Rev B](<../datasheets/Alchitry Platinum Rev B.pdf>), the [Hd](../datasheets/HdSchematic.pdf) and the [Br Wide](../fpga/BrWideSchematic.pdf), and the 3D models of the [Pt](<../datasheets/Alchitry Platinum v2.step>) and the [Br Wide](../fpga/BrWide.step);
  * the Alchitry, SparkFun and Core Electronics pages linked in Section 3, with SparkFun's photos of the Pt, the Hd and the Br;
  * the pin maps in [Alchitry-Labs-V2](https://github.com/alchitry/Alchitry-Labs-V2), checked against the schematics and Vivado's pin list. The Br Wide's holes are in [`BrWide_pinlist.csv`](../fpga/BrWide_pinlist.csv).
* **The FPGA's limits:** [`ds181_Artix_7_Data_Sheet.pdf`](../fpga/ds181_Artix_7_Data_Sheet.pdf). Its marking: AMD's [XTP424](https://docs.amd.com/v/u/en-US/xtp424).
* **DDR3's timing:** the model that comes with Vivado's controller, for a 2 Gb, -125 part: row cycle 48.75 ns, refresh 160 ns, CAS at least 13.75 ns.
* **Resources, pad delays and waits:** the trial build and the simulations (Section 14).
* **Phases 1 to 4:** the sources, testbenches and bitstreams in [`fpga/video`](../fpga/video). Phase 4's simulation runs V4's own HDL from [`fpga/hdl`](../fpga/hdl), unchanged.
* **The blitter and the mouse pointer:** [VideoAccel.md](VideoAccel.md), and [`blitter.v`](../fpga/video/blitter.v) and [`pointer.v`](../fpga/video/pointer.v) with their benches.
* **The libraries and fonts:** the archive and the repositories linked in Sections 7.6 and 10, and Jeff's copy of [Project F's library](../fpga/projectf/projf-explore-main/lib/display).
* **The chips:** TI's data sheets, which Jeff downloaded to [`datasheets/`](../datasheets): the [SN74LVTH162244](../datasheets/sn74lvth162244.pdf) (SCBS258N), the [SN74LVTH162245](../datasheets/sn74lvth162245.pdf) (SCBS260Q) and the [SN74LVTH125](../datasheets/sn74lvth125.pdf) (SCBS703I). TI's and DigiKey's pages linked in Section 13.1, and DipTrace's vendor libraries.
* **The earlier CPLD card:** [`plds/VIDEO`](../plds/VIDEO) and [`schematic/VGA`](../schematic/VGA).
* **The PCB's parts and rules** ([VideoCardPCB.md](VideoCardPCB.md)): DipTrace's vendor libraries, V4's library and the VGA card's, and V4's Gerbers and drill file.

## History

| Version | Date | Change |
|---|---|---|
| 0.1 | 16 Dec 2026 | First version: the slot as ordered, the Alchitry stack, pins, memory, arbitration, text and graphics modes, the interrupt, the HDMI libraries, a register map, parts and a build plan. Checked with a trial build and three simulations. |
| 0.2 | 16 Dec 2026 | Section 14 now says what the simulations left out: byte and word accesses to the card's memory, fonts and the palette through the slot, and the refresh interrupt. Phase 4 names the fonts and palette too. The design hasn't changed. |
| 0.3 | 16 Dec 2026 | **Hardware scrolling and a text cursor,** as Jeff asked (7.3, 7.4, decisions 15 and 16). The text memory grows from 64 rows to 256, so the fonts and the palette move to 0x50E2_0000 and 0x50E3_0000, and registers 1A-20 have a new order. Both features were simulated and the trial was built again (Section 14). Fonts now come from the archive in `fonts/` (7.5). **Two mistakes corrected,** found in Alchitry's schematics and 3D models: the Br lies right side up on this card, not upside-down (3.1), and the stack is 28 mm high, not 25, so in SLOT1 it has to sit above the SIMMs (3.2). The pins were all right. The Au V2 fallback is gone, because Jeff has a Pt. |
| 0.4 | 16 Dec 2026 | **A status line that doesn't scroll,** as Jeff asked (7.5, decision 17): register 21, SL_ROWS, and 4 KB of memory at 0x50E4_0000. Bit 5 of CUR_SHAPE, spare until now, puts the cursor in it. It was simulated, and the trial was built again (Section 14). Jeff agreed the scrolling and the cursor (decisions 15 and 16). Fonts are now Section 7.6. **Project F's HDMI library,** which Jeff downloaded, works in the trial build and in simulation (Sections 10 and 14). The card needs five of its files, not four. |
| 0.5 | 17 Dec 2026 | **Jeff agreed the rest of the design:** decisions 3 to 14 and 17. Section 16 now records what was decided, and only questions 1 and 2 are open. Sections 7.1, 7.3, 7.6, 10, 11 and 15 no longer call these points proposals. The design itself hasn't changed. |
| 0.6 | 17 Dec 2026 | **Phase 1's HDL,** which Jeff asked for: an HDMI test for the Pt and the Hd, in `fpga/video`. Section 15.1 has its bench steps and 14.1 its checks. It hasn't run on hardware. The pixel clock now changes at run time (8.1). Our own test comes first on the bench, because Alchitry's example runs faster than the FPGA is rated for (Section 10). **A mistake corrected:** the FPGA's speed grade isn't printed on the chip (Section 17). SparkFun's photos show how the Hd's jumpers are set and which way its sockets face (3.1). SparkFun has the Hd, but its Br V2 isn't the Wide one (3.4). |
| 0.7 | 17 Dec 2026 | **Phase 2's HDL,** which Jeff asked for: the text engine, its registers, and a test with eight screens and a console, in `fpga/video`. Section 15.2 has its bench steps and 14.2 its checks. It hasn't run on hardware. Writing it settled three details: when the registers act (11.2), how cells blink (7.2), and what a row of more than 16 lines shows (11.2). The design is otherwise the same. |
| 0.8 | 17 Dec 2026 | **Phase 3's HDL,** which Jeff asked for: the DDR3, all six graphics modes, the registers they need, and a test with a report, a memory test and pictures over USB, in `fpga/video`. Section 15.3 has its bench steps and 14.3 its checks. It hasn't run on hardware. Writing it settled some details: when each register acts and what START does until its last byte (11.2), what happens to a line that comes late (6.1), and what a reset keeps (Section 12). The design is otherwise the same. |
| 0.9 | 17 Dec 2026 | **Phase 4's HDL,** which Jeff asked for: the card's logic for the slot, with the rest of the registers, simulated in a slot of V4 run by V4's own HDL; the card's pin list ([`card_pins.csv`](../fpga/video/card_pins.csv)); and a test of the Br's pins, in `fpga/video`. Section 15.4 has its bench steps, and 14.4 its checks. Neither has run on hardware. It brings measured cycle lengths (6.3), the timing of both interrupts (Section 9), and the start-up and reset details (Section 12). Writing it settled the registers' last details (11.2), and one exception to the slot's rules, at the end of a read (2.4). The pin count is now 76 for the card and 16 for J2 (Section 4). The Br's holes B51 to B78 are the FPGA's transceiver pins, and stay open. |
| 0.10 | 17 Dec 2026 | **Jeff has a Br Wide besides V4's,** which answers half of decision 1: phase 4's pin test can run on the bench now (3.4, 15.4, Section 16). Whether there's an Hd is still open. The design hasn't changed. |
| 0.11 | 17 Dec 2026 | **Phase 5 started,** as Jeff asked: [VideoCardPCB.md](VideoCardPCB.md) has the parts with their DipTrace sources, every connection, a check for the schematic's netlist, and the layout's rules (13.2, 15). The Br's DipTrace part is now in the repository, made by `gen-card-diptrace.ps1` (13.2). **J2 now has the pinout of V4's logic-analyser headers,** the LOGICA part (Section 4). Section 4 named V4's FPGA header by NextPCB.md's name, U74; on V4's schematic it's U71. So `card_pins.csv` changed in J2's pin numbers only. Its balls are the same, so `card.xdc` and the bitstreams stand, but its SHA-256 no longer matches the one in `bitstream/card_2026-12-17.txt`. The design hasn't changed. |
| 0.12 | 17 Dec 2026 | **Graphics acceleration proposed,** as Jeff asked: [VideoAccel.md](VideoAccel.md) has a blitter, a mouse pointer and a way to sprites. A trial of the first two was simulated and built into the whole card. Its files are kept outside the repository. Linked from the short answers, 8.3, 11.2 and 15. The proposal isn't agreed, so the design and the HDL haven't changed. |
| 0.13 | 18 Dec 2026 | **Graphics acceleration agreed and written** (decision 18): Jeff agreed [VideoAccel.md](VideoAccel.md)'s A1-A6, with the HDL now. Phases 3 and 4 are revision 2, with the blitter and the mouse pointer, new benches and new bitstreams dated 18 Dec 2026. Changed: the short answers, 6.1 (the blitter last), 6.2, 8.3 (the blitter's speed), Section 9 (bit 2), 11 (the new areas, VERSION 2, INT bit 2, 40-5F free), Section 12 (what reset does to them), 14.3 and 14.4 (revision 2's checks and builds), 15 (phases 3, 4 and 11), 15.3 (the key p, the blitter's rounds, a new report picture, the expected figures), 15.4 (logic version 2), the sources. |
| 0.14 | 18 Dec 2026 | **Jeff has an Hd,** which closes decision 1, **and its 3D model is in** ([`Hd (1).step`](Hd%20%281%29.step)), which leaves only TI's three data sheets open in decision 2. From the Hd's model and the Pt's: the Hd is 55 x 45 mm with 1.6 mm of board and 3.9 mm sockets on top, as 3.2 assumed; where its HDMI sockets and the Pt's USB-C stand; the notch, 4 mm deep, over the Pt's LEDs, with the Pt's button half under it (3.1, 3.2). Section 17 adds two bench checks: which socket is port 1, and the button. 3.4, Section 15's phase 5, and Section 16. The design hasn't changed. |
| 0.15 | 18 Dec 2026 | **TI's three data sheets are in,** which closes decision 2, so no question is open. Section 4 has their delays, all inside phase 4's simulation's ranges, and a second run of `tb_slot` with TI's figures: U54-U57 let go within 46.7 ns of AS, against 48.6 (2.4, 14.4). 6.4's margins with TI's figures: 35.6 and 6.2 ns, from 34 and 4. Section 4 now says exactly what the parts take on their outputs, has their bus hold, and finds that the '125 drives nEXP_ACK and nEXP_DATA_EN high against V4's 1K pull-ups to +5 V. TI allows the current, but doesn't give the level, so Section 17 has a check, in place of the delays. 13.1 names the data sheets, and their pinouts and land patterns agree with the netlist and DipTrace's parts. The phase 5 and 7 rows, Section 16 and the sources. The design hasn't changed. |
