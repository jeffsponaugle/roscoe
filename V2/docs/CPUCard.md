# Roscoe CPU card

**Version 0.14, 7 Dec 2026. Part of the backplane exploration ([Backplane.md](Backplane.md)).** The CPU card is the 6U card in slot 0. It carries:
* the 68030;
* the 68882, selected by V4's '138;
* the FPGA, an Alchitry Au V2 on the same Br Wide footprint as V4, which also arbitrates DMA;
* the boot flash and the clock oscillator;
* the reset logic, with a reset button and a header for the case's reset switch;
* a status LED.

This doc lists everything the FPGA connects to, maps every one of its pins, and counts them. Section 8 lists the parts to order. Nothing has been drawn or laid out. The backplane's pins are in [BackplanePinout.md](BackplanePinout.md), and its timing is in [BackplaneTiming.md](BackplaneTiming.md).

**The FPGA has just enough pins. It needs all 111 that the Br gives it.**

| Group | Pins | Section |
|---|---|---|
| The 68030, the boot flash and the FPGA's clock | 57 | 2.1 |
| The 68882's SENSE pin | 1 | 2.2 |
| Reset and power, with the reset button | 7 | 2.3 |
| The backplane's defined lines | 35 | 2.4 |
| The backplane's five reserved lines | 5 | 2.4 |
| The status LED | 1 | 2.6 |
| DMA: three bus lines, the 68030's BGACK* and BUS_DIR | 5 | 2.7 |
| **Total** | **111** | 3 |

* **The 68030's pins don't move.** Every pin V4 gives the 68030 keeps its Br pin, its ball and its translator channel, so V4's I/O timing constraints carry over.
* **The new signals take the pins V4 spends on the DRAM, the SRAM, IOCTRL and the spare-pin header.** The Au's LED pins still carry interrupts, and its RESET pin, unused on V4, reads the reset button.
* **DMA** lets a card take the bus and move data itself (Jeff, 6 Dec 2026; 2.7). It uses three of the eight reserved bus lines and the last two spare pins. Each slot's INTB* doubles as its request, so the requests cost no pins.
* **Five reserved bus lines** are still wired to the FPGA but undefined (2.4). They're spare capacity, in case the bus needs another core signal; cards must not use them yet.
* **No pins are spare** (Section 3).

## 1 What's on the card

Section 8 gives each part's number, count and package.

| Part | Type | Job |
|---|---|---|
| CPU | 68030 | Clocked by BCLK from the backplane's clock buffer (Section 5) |
| FPU | 68882 | Selected by U_FPUCS. Its own clock from Y1 (Section 5). One FPGA pin: its SENSE pin, which says it's fitted (2.2). |
| U_FPUCS | 74AHCT138, +5V | The 68882's select, as V4 ([NextPCB.md](NextPCB.md) 4.5) |
| FPGA | Alchitry Au V2 on the Br Wide | Decode, slot windows, bus timeout, interrupts, bursts, config cycles, the slot LEDs, DMA arbitration ([Backplane.md](Backplane.md) 9) |
| Boot flash | SST39SF040, 512 KB, on D31-D24 | As V4, with its /OE from U_RD (2.1) |
| Y1 | 3.3 V oscillator, socketed | The system clock, sent to the backplane's clock buffer (Section 5) |
| U_OSC | 74LVC1G34, +3.3V | Y1 to slot 0's P1 b23 |
| U_FPUCLK | 74AHCT1G126, +5V, OE tied high | Y1 to the 68882 |
| U_CLK | 74LVC1G34, 3V3_FPGA | FCLK into the FPGA, as V4 |
| U_IN1-U_IN6 | 74LVC541A, 3V3_FPGA | Into the FPGA, as V4. U_IN5 ch4 and ch7 now read ACK* and WAIT*, and U_IN6 reads slot interrupts. |
| U_IN7 | 74LVC541A, 3V3_FPGA | New: six slot interrupts, the bus's BERR* and PWR_RESET* |
| U_CPU, U_DATA | 74LVC244A, 74LVC245A, 3V3_FPGA | As V4 |
| U_MEM2 | 74AHCT541, +5V | As V4, with FLASH_CE*, IPL0*-IPL2* and now the 68030's BGACK* (ch1, ch2 and ch5-ch7) |
| U_BSTB | 74LVTH16244, 3V3_FPGA | New: the FPGA's 16 bus strobes and selects. Its BE0*-BE3* outputs switch off during DMA (2.7). |
| U_BCTL | 74LVTH245, 3V3_FPGA | New: the 68030's AS*, R/W and RMC* (as LOCK*) to the bus, turned around during DMA (2.7) |
| U_LED | 74LVC1G34, 3V3_FPGA | New: the FPGA's LED_DATA to the slot LEDs (2.4) |
| U_BRSV | 74LVTH244, 3V3_FPGA | New, by P2. Half 1 drives DMA's DGNT*, DTACK* and DBERR* (2.7) and the reserved RSVOUT1; half 2 reads RSVIN1-RSVIN4. |
| U_BADR1, U_BADR2 | 74LVTH16245, +3.3V | New: A31-A0 to the bus, or from it during DMA (2.7) |
| U_BDAT1, U_BDAT2 | 74LVTH16245, +3.3V | New: D31-D0 to and from the bus |
| U_RST | SN74LVC2G07, +3.3V | New: holds SYSRESET* low, with both open-drain outputs on it (Section 6) |
| U_KICK, U_PWR | 74AHCT1G126, +5V | New: SYSRESET*'s release kick, and the power-off request (Section 6) |
| U_RD | 74AHCT1G00, +5V | New: the flash's /OE (2.1) |
| SW1, J_RST | Push button; 2-pin header | New: the reset button, and a header for the case's reset switch, wired in parallel as V4's U66 and J17 are (Section 6) |
| D1 | LED, with 330 ohm | New: the status LED, driven by the FPGA (2.6) |
| P1, P2 | FCI 86093968813H45V1LF | Type R sockets ([BackplanePinout.md](BackplanePinout.md) 9) |

**The supplies:**
* **3V3_FPGA,** the Au's own 3.3 V regulator (Br pin 113), powers the parts between the FPGA and the rest of the card, as on V4. They're off whenever the FPGA is, so they can't back-drive it. U_BSTB, U_BCTL, U_BRSV and U_LED join them, since LVT and LVC parts three-state their outputs while their supply is low (Section 7 has the catch).
* **+3.3V,** from the backplane, powers:
  * the address and data buffers, which switch 64 lines and would load the Au's regulator;
  * U_OSC and U_RST, which must work before the Au is up.
* **+5V** powers the parts that drive 5 V inputs: U_FPUCS, U_MEM2, U_FPUCLK, U_KICK, U_PWR and U_RD.
* **No ±12V.** The card uses only +5V and +3.3V (Jeff, 6 Dec 2026), so slot 0's P1 b3 and b30, which carry +12V and -12V at the other slots, are spares there ([BackplanePinout.md](BackplanePinout.md) 3).

## 2 What the FPGA connects to

### 2.1 The 68030 and the boot flash: 57 pins, as V4

| Lines | In | Out | Both ways | Through |
|---|---|---|---|---|
| A0-A3, A8-A31 | 28 | | | U_IN1-U_IN5 |
| SIZ0-SIZ1, FC0-FC2, R/W, AS*, CBREQ* | 8 | | | U_IN4, U_IN5 |
| FCLK, the FPGA's clock | 1 | | | U_CLK (Section 5) |
| DSACK0*, DSACK1*, DSACK_OE*, STERM*, CBACK*, CIIN*, BERR* | | 7 | | U_CPU |
| IPL0*-IPL2* | | 3 | | U_MEM2 |
| D24-D31, and DATA_OE* | | 1 | 8 | U_DATA |
| FLASH_CE* | | 1 | | U_MEM2 |
| **Total: 57** | 37 | 12 | 8 | |

* **Same pins, same balls.** Each of these keeps V4's Br pin, ball and translator channel. Only FCLK has a new source (Section 5).
* **The HDL behind them changes** (Backplane.md 9): slot windows instead of fixed regions, and DSACK from each window's width.
  * **AS* above 16 MHz.** The 68030's AS* reaches the FPGA in time for R1 only at 16 MHz. Above that it misses R1 by 9-13 ns, so the FPGA registers it at F1 and ends every 3-clock window with STERM from an F1 flop. Only 32-bit windows can be that short. SEL*'s gate on the AS* pin then sets SEL*'s timing ([BackplaneTiming.md](BackplaneTiming.md) 4).
* **D24-D31** carry the FPGA's registers and interrupt vectors, as on V4. The other 24 data lines never reach the FPGA.
* **The flash** is V4's: an SST39SF040 on D31-D24 at 0x0000_0000, with /CE from FLASH_CE* and /WE from R/W.
  * Its /OE was nCPU_RD, from IOCTRL, which the CPU card doesn't have.
  * U_RD, a 74AHCT1G00, makes it from R/W and the FPGA's DONE pin. It's low only for a read, and only once the FPGA has loaded, as nCPU_RD is.
* **The 68030's other control inputs** (HALT*, AVEC*, BR*, CDIS*, MMUDIS*) don't touch the FPGA. Tie them off as V4 does. BGACK* is the exception: DMA drives it (2.7).

### 2.2 The 68882: 1 pin

* **Its select** is U_FPUCS, the 74AHCT138 V4 uses ([NextPCB.md](NextPCB.md) 4.5).
  * It decodes the 68030's own FC0-FC2, A16, A17 and A19: Y7 is low for FC = 7, A17 = 1 and A19 = A16 = 0.
  * So a coprocessor cycle never waits on the FPGA.
* **Its bus** is the 68030's: D31-D0, A4-A0, R/W, AS*, DS*, DSACK0* and DSACK1*, as on V4. None of it reaches the backplane.
* **In its cycles the FPGA keeps DSACK_OE* high,** leaving DSACK0* and DSACK1* to the 68882, as V4's HDL does.
* **FPU_SENSE* tells the FPGA whether a 68882 is fitted** (Jeff, 6 Dec 2026).
  * **The pin:** the 68882's SENSE pin (pin 4 of the PLCC) is tied to the die's ground inside the chip, so it reads low with a 68882 in the socket. V4 leaves it unconnected ([TheoryOfOperations.md](TheoryOfOperations.md) 11).
  * **The wiring:** it goes straight to Br pin 16, with a 47K pull-up, so an empty socket reads high. The data sheet asks for a pull-up larger than 10K, and allows at most 500 µA into the pin ([68882-NXP.pdf](../datasheets/68882-NXP.pdf): "Sense Device", and the DC table).
  * **No translator:** the pin only ever sinks current. The pull-up goes to 3V3_FPGA, not +3.3V, so nothing can feed the FPGA while the Au is off.
  * **What it buys:** with no 68882 fitted, the FPGA can end a coprocessor cycle with BERR* at once, rather than after the bus timeout (240 clocks on V4, 15 µs at 16 MHz). The 68030 takes the F-line exception either way, so an FPU emulator just runs faster. Software can also read it, from a status bit the HDL will define.
* **Its clock** comes from Y1 through U_FPUCLK (Section 5), and **its reset** from SYSRESET*.

### 2.3 Reset and power: 7 pins

| Signal | Dir | Through | Job |
|---|---|---|---|
| SYSRESET* | in | U_IN5 ch3, as V4 | The bus's reset, read back |
| PWR_RESET* | in | U_IN7 ch8 | The power controller's reset (V4's PWR_RESETOUT). It tells a power-on reset from the 68030's RESET instruction. |
| RESET_OUT* | out | U_RST | Holds SYSRESET* low |
| RESET_KICK | out | U_KICK | Drives SYSRESET* high for two clocks as it's released |
| RESET_BTN* | in | Direct, on Br pin 116, the Au's RESET pin | The reset button and the case's reset switch |
| PWR_REQ | in | U_IN5 ch8, 1K, as V4 | The power controller's request to the CPU |
| PWR_OFF | out | U_PWR | The CPU's request for power-off, on the same line |

Section 6 shows how they work together.

### 2.4 The backplane: 40 pins

DMA's three bus lines are in 2.7.

**Out: 18.**

| Lines | Pins | Slot 0's pins | Notes |
|---|---|---|---|
| SEL1*-SEL7* | 7 | P2 b2, b6 … b26 | Radial, with 22-33 ohm at U_BSTB's outputs ([Backplane.md](Backplane.md) 7) |
| BE0*-BE3* | 4 | P1 a24-a25, P2 a24-a25 | V4's nBE0-nBE3, on the same Br pins |
| RD*, WR*, IORQ*, CFG* | 4 | P1 b11, b13, b9, b20 | |
| BURST* | 1 | P2 a27 | |
| LED_DATA | 1 | P1 b19 | Through U_LED, a 74LVC1G34. It can't share U_BCTL, which turns around for DMA (2.7). Its FPGA-side net has a pull-down, so the slot LEDs stay dark while the FPGA loads. |
| BDATA_OE* | 1 | none: it's U_BDAT1/U_BDAT2's /OE | On only for the CPU card's own bus cycles, off as AS* rises (Backplane.md 6), and off throughout DMA |

**In: 17.** All of them come through 74LVC541As, whose inputs take 5 V.

| Lines | Pins | Slot 0's pins | Through |
|---|---|---|---|
| INTA1*-INTA7*, INTB1* | 8 | P2 b1, b5 … b25, and b3 | U_IN6, on the Au's LED pins as V4's interrupts are, with V4's 100 ohm |
| INTB2*-INTB7* | 6 | P2 b7, b11 … b27 | U_IN7 |
| ACK*, WAIT* | 2 | P1 b15, b17 | U_IN5 ch4 and ch7, which read nEXP_ACK and IORDY on V4 |
| BERR* | 1 | P1 b12 | U_IN7 (BERR_IN* in the pin map) |

* **The 14 interrupt lines** each get their own level and vector in the FPGA (Backplane.md 9).
* **A slot's INTB* can be its DMA request instead,** once software sets the slot's DMA bit (2.7). After a reset every INTB* is an interrupt.
* **The bus's BERR* reaches the 68030 through the FPGA.** U_CPU drives the 68030's BERR* push-pull, so the bus's open-drain line can't join it directly.

**Reserved: 5.** P2's eight spare pins became bussed lines wired to the FPGA, but undefined (Jeff, 6 Dec 2026), so that the FPGA could supply another core signal without a new CPU card. Three of them now carry DMA: DGNT*, DTACK* and DBERR* (2.7). Five are still undefined. The one output left was RSVOUT4, and is now RSVOUT1 (Jeff, 6 Dec 2026).

| Lines | Pins | Slot 0's pins | Through |
|---|---|---|---|
| RSVOUT1, driven by the CPU card | 1 | P2 c27 | U_BRSV ch4 (half 1) |
| RSVIN1-RSVIN4, read by the CPU card | 4 | P2 c24, c28, a28, a29 | U_BRSV ch5-ch8 (half 2) |

* **Do not use them yet.** Cards leave them unconnected. Until a line is defined, the FPGA drives RSVOUT1 high and ignores RSVIN1-RSVIN4.
* **U_BRSV** is a 74LVTH244 by P2, on 3V3_FPGA.
  * One half drives the bus: DGNT*, DTACK*, DBERR* and RSVOUT1.
  * The other half reads it: its 5 V-tolerant inputs do the translating, with 33 ohm into the FPGA, as on the other inputs.
* **U_BRSV's four outputs sit beside grounds,** which DTACK*, a strobe, needs: c22 or c26 in row c, and b21, b23, b25 or b27 at slots 1-7.
* **Only 6U cards see them,** since 3U cards have no P2. Jeff chose to keep all eight on P2 (6 Dec 2026), rather than move two to P1 b27-b28, which were then reserved for DSACK and are now P1's two spares.
* **U_BRSV's drivers are always on,** and no pin is left to switch them. So RSVOUT1, when it's defined, must be a line the CPU card always drives.

### 2.5 What reaches the backplane without the FPGA

* **A31-A0** go out through U_BADR1 and U_BADR2, except while a DMA card holds the bus. Then BUS_DIR turns them around, and the card's address comes in (2.7).
* **D31-D0** go both ways through U_BDAT1 and U_BDAT2, with DIR from the 68030's R/W and /OE from BDATA_OE*.
* **AS*, R/W and LOCK*** are the 68030's AS*, R/W and RMC*, through U_BCTL, which BUS_DIR turns around with the address.
* **SYSRESET*** is wired straight to the RESET pins of the 68030 and the 68882, so the RESET instruction resets the cards too.
* **BCLK and FCLK** come in from the backplane's clock buffer (Section 5).
* **FC0-FC2, SIZ0-SIZ1, DS*, HALT* and CIIN*** stay on the card (Backplane.md 4).

### 2.6 The status LED: 1 pin

* **STATUS_LED** (Br pin 30) lights D1 through 330 ohm to ground, when high, as the Au's own LEDs are wired (Jeff, 6 Dec 2026).
* **No translator:** the LED and its resistor are on the FPGA's side of the card, and draw nothing while the Au is off.
* **The HDL decides what it shows:** for example a heartbeat once the FPGA has loaded, or lit while the 68030 is out of reset. Give it SLEW SLOW in the XDC.
* **Put D1 on the card's front edge,** beside the reset button (Section 7).

### 2.7 DMA: 5 pins

A card in any of slots 1-7 can take the bus and move data to and from memory itself (Jeff, 6 Dec 2026). [Backplane.md](Backplane.md) 6 has the protocol; this is the CPU card's side. The FPGA is the arbiter: it takes the 68030 off its bus, hands the backplane to the card, and still runs every cycle the card makes.

| Signal | Dir | Through | Slot 0's pin | Job |
|---|---|---|---|---|
| DGNT* | out | U_BRSV ch1 | P2 c21 | With a slot's SEL*, grants that slot the bus |
| DTACK* | out | U_BRSV ch2 | P2 c23 | Ends each of the card's transfers |
| DBERR* | out | U_BRSV ch3 | P2 c25 | Ends a transfer with an error, and ends the card's turn |
| BGACK* | out | U_MEM2 ch2 | none | Takes the 68030 off its bus |
| BUS_DIR | out | Direct, with a 10K pull-down | none | Turns U_BADR1, U_BADR2 and U_BCTL around, and switches off U_BSTB's BE0*-BE3* |

* **The requests cost no pins.** Each slot's INTB* (2.4) doubles as its request, once software has set the slot's DMA bit.
* **The three bus lines** took the places of three of the eight reserved lines (2.4): P2 c21, c23 and c25, on U_BRSV's always-on half, by P2.
* **BGACK* and BUS_DIR** take Br pins 103 and 104, the last two spares (Section 3).

**Taking the 68030 off its bus.** The 68030 lets go of its bus when BGACK* alone is asserted, which its manual calls single-wire arbitration ([MC68030UM.pdf](../datasheets/MC68030UM.pdf) 7.7.4 and Figure 7-62). So its BR* stays tied high, as on V4, and its BG* goes nowhere.
* The FPGA asserts BGACK*, then waits until it sees the 68030's AS* high on two consecutive rising clock edges, as the manual requires. The 68030 has then finished its cycle, or not begun one, and floated its bus.
* V4 ties BGACK* high. Here U_MEM2's free ch2 drives it, at 5 V like the IPL* lines.
* **The catch:** BGACK* takes the bus even in the middle of a TAS, CAS or CAS2, whose read and write are meant to be indivisible. The manual leaves it to the other master not to change the memory such a sequence uses (page 7-102), so DMA must never write a lock (Backplane.md 6). The 68030's BR*/BG* handshake would wait these sequences out, but it needs at least one more FPGA pin.

**While a card holds the bus:**
1. **BUS_DIR goes high,** once the 68030 has let go.
   * U_BADR1 and U_BADR2 are 74LVTH16245s, with the bus on their A sides and all four DIR pins on BUS_DIR. While BUS_DIR is low they drive A31-A0 out, as before. While it's high they put the card's address on the 68030's idle local bus.
   * U_BCTL is a 74LVTH245 with its DIR on BUS_DIR, so AS*, R/W and LOCK* turn around in the same way. LED_DATA, which always goes out, has its own buffer, U_LED.
   * U_BSTB's /4OE is BUS_DIR, so BE0*-BE3* switch off, and the card drives its own.
2. **The FPGA sees the card's cycles on its usual inputs.** U_IN1-U_IN5 read the address (A0-A3 and A8-A31), AS* and R/W from the local bus, just as they read the 68030's. So decoding a DMA transfer needs no new pins.
3. **The data doesn't touch the CPU card.** BDATA_OE* stays high, so U_BDAT1 and U_BDAT2 stay off, and the card and its target exchange data across the backplane. That's why the FPGA answers DBERR* to a DMA transfer aimed at its own registers or the boot flash.
4. **Nothing on the local bus may answer.** FLASH_CE*, DATA_OE* and DSACK_OE* stay high. The 68882's select needs FC = 7, and FC0-FC2 float while the 68030 is off its bus, so they get 10K pull-downs: U_FPUCS's Y7 then can't go low.
5. **Pull-ups hold the 68030's other floating outputs inactive:** 10K on AS*, DS*, R/W, RMC*, CBREQ*, SIZ0 and SIZ1. U_BCTL drives AS*, R/W and RMC* once BUS_DIR is high, but they float in the clocks between BGACK* and BUS_DIR. The address and data lines need none, since the LVTH parts' bus-hold keeps them.
6. **At the end,** once the card has released its INTB*, the FPGA lowers BUS_DIR and then releases BGACK*. The 68030 carries on where it stopped.

* **BUS_DIR's pull-down** keeps the CPU card driving the bus while the FPGA is off or loading (Section 6).
* **In the HDL:** an arbiter, a DMA bit for each slot, the limits on each card's turn (Backplane.md 6), a start flop on AS* with a hold-off after each transfer, and DTACK* and DBERR* in busctrl's cycle logic.

**Timing** ([BackplaneTiming.md](BackplaneTiming.md) 10):
* **A card's lines arrive late and loose.** Its address, R/W and AS* reach the FPGA's pins 5.1-36.5 ns after its BCLK edge: its CPLD, the bus, U_BADR1/U_BADR2 or U_BCTL into the local bus, then U_IN1-U_IN5.
* **The start flop.** So the FPGA takes AS* into one flop, and starts a transfer at the edge where that flop first shows it low. There it registers the decode, and drives the target's SEL* from it as from R1 in a 68030 cycle. The card sends AS* a clock after the address, so the address is there first.
* **DTACK*** comes from an I/O-block flop a clock before the edge where the card samples it. The FPGA negates SEL*, RD* and WR* on that edge.
* **Streaming** (Jeff, 6 Dec 2026; Backplane.md 6). On that edge, a card with its next transfer ready keeps AS* low and drives the next address. The FPGA needs nothing more. It ignores the start flop for a clock after that edge, or two at 25 MHz, and a streaming card's AS* is already low, so the next transfer starts as the hold-off ends. Streamed transfers match the 68030's own cycles at 16 and 20 MHz, and don't meet the start flop's race.
* **The turn:** BGACK* is registered 3 clocks after INTB* falls, and the grant comes at 6 on an idle bus. The 68030 is back 7 clocks after the last transfer.

## 3 The count

| | In | Out | Both ways | Pins |
|---|---|---|---|---|
| The 68030, the flash and the clock (2.1) | 37 | 12 | 8 | 57 |
| The 68882's SENSE pin (2.2) | 1 | | | 1 |
| Reset and power (2.3) | 4 | 3 | | 7 |
| The backplane's defined lines (2.4) | 17 | 18 | | 35 |
| The reserved lines (2.4) | 4 | 1 | | 5 |
| The status LED (2.6) | | 1 | | 1 |
| DMA (2.7) | | 5 | | 5 |
| **Needed** | 63 | 40 | 8 | **111** |
| **On the Br** | | | | **111** |
| **Spare** | | | | **0** |

**Where the 111 come from:** the Br's 104 FPGA pins, less the two at 1.35 V (Br pins 93 and 107), plus the Au's eight LED pins and its RESET pin.
* **The LED pins work only as inputs:** each has 330 ohm and an LED to ground on the Au. V4 uses them for interrupts, and so does this card.
* **The RESET pin** (Br pin 116, ball P6, bank 14) works only as an input too: the Au has its own button and a 10K pull-up on it. It reads the card's reset button (Section 6).

**No pins are spare.** DMA took the last two, Br pins 103 and 104 (2.7). So none of these fit any more without giving something up:
* **a small debug header,** like V4's U74;
* **P1's two spares,** b27-b28, if a signal is ever defined there ([BackplanePinout.md](BackplanePinout.md) 3);
* **I2C** (P2 c19-c20), if it's fitted.

The places to look are the five reserved lines (2.4), and STATUS_LED's and FPU_SENSE*'s pins.

## 4 The pin map

**How the pins are placed:**
* **V4's CPU-side pins stay** (2.1). So do BE0*-BE3*: V4's nBE0-nBE3 become the bus's byte enables.
* **The new signals take V4's DRAM, SRAM, IOCTRL and debug pins:**
  * SEL1*-SEL7*: J7-10 to J7-13 (V4's DEV_CODE0-3) and J8-10 to J8-12 (nDEV_EN, SRAM_BA3, nEXP_VMEM_CS);
  * RD*: J8-14 (nEXP_VIO_CS); WR*: J10-14 (SRAM_BA2);
  * J11 (V4's RAS and CAS lines, and DBG_D3): INTB2*-INTB7*, BERR_IN*, PWR_RESET* and BURST*, with RSVIN1-RSVIN4 on its last four pins;
  * J12-2 to J12-6 (V4's DRAM controls, DBG_D2 and IORDY): IORQ*, CFG*, LED_DATA, BDATA_OE* and WAIT*;
  * J13-2 to J13-5 (V4's SRAM selects): DGNT*, DTACK*, DBERR* and RSVOUT1;
  * J8-2 and J9-2 (V4's DBG_D0 and DBG_D1): FPU_SENSE* and STATUS_LED;
  * J14-5 and J14-6 (V4's DBG_CLK1 and DBG_CLK2): BGACK* and BUS_DIR.
* **RESET_BTN*** is on J17-4, the control header's RS hole, which V4 leaves unconnected.
* **J7-7 to J7-9 sit beside the clock.** On V4 they're debug lines marked "slow or static only".
  * They hold the three outputs that change least: RESET_OUT*, PWR_OFF and RESET_KICK.
  * J7-8, the clock's pair partner, takes PWR_OFF, which changes once, at power-off.
  * Give all three SLEW SLOW and the lowest drive in the XDC. The FPGA changes them a few ns after a clock edge, so their edges miss FCLK's.
* **PWR_REQ** stays on J8-9, beside the clock, with V4's 1K to slow its edges.
* **BURST*** is on ball K5, which the Au also brings to its Qwiic connector, as SDA. V4's A15 is on the SCL ball in the same way. Leave the Qwiic connector empty.

The headers, by hole. J7-J10 are on one edge of the Br, and J11-J14 on the other; the control headers (J17-J20), with the LED pins and J17-4's RESET_BTN*, are beside J7-J10.

| Hole | J7 | J8 | J9 | J10 | J11 | J12 | J13 | J14 |
|---|---|---|---|---|---|---|---|---|
| 2 | A0 | FPU_SENSE\* | STATUS_LED | A24 | INTB2\* | IORQ\* | DGNT\* | IPL0\* |
| 3 | A1 | FC2 | DSACK1\* | CBACK\* | INTB3\* | CFG\* | DTACK\* | FLASH_CE\* |
| 4 | SIZ0 | R/W | DSACK_OE\* | DSACK0\* | INTB4\* | LED_DATA | DBERR\* | BERR\* |
| 5 | SIZ1 | AS\* | STERM\* | CIIN\* | INTB5\* | BDATA_OE\* | RSVOUT1 | BGACK\* |
| 6 | FC0 | CBREQ\* | A16 | A25 | INTB6\* | WAIT\* | BE0\* | BUS_DIR |
| 7 | RESET_OUT\* | SYSRESET\* | A17 | A26 | BURST\* | A15 | BE1\* | IPL1\* |
| 8 | PWR_OFF | FCLK | A18 | A27 | INTB7\* | A8 | BE2\* | IPL2\* |
| 9 | RESET_KICK | PWR_REQ | A19 | A28 | BERR_IN\* | A9 | NC (1.35 V) | NC (1.35 V) |
| 10 | SEL1\* | SEL5\* | A20 | A29 | PWR_RESET\* | A10 | BE3\* | DATA_OE\* |
| 11 | SEL2\* | SEL6\* | A21 | A30 | RSVIN1 | A11 | D24 | D28 |
| 12 | SEL3\* | SEL7\* | A22 | A31 | RSVIN2 | A12 | D25 | D29 |
| 13 | SEL4\* | FC1 | A23 | A3 | RSVIN3 | A13 | D26 | D30 |
| 14 | ACK\* | RD\* | A2 | WR\* | RSVIN4 | A14 | D27 | D31 |

**Every pin.** "Through" names the translator. Inputs have 33 ohm at the translator's output, as on V4, except where the table gives another value. "V4 had" is the net on that pin in [`fpga/BrWide_pinlist.csv`](../fpga/BrWide_pinlist.csv).

| Br pin | Hole | Ball | Bank | Signal | Dir | Through | Slot 0 pin | V4 had |
|---|---|---|---|---|---|---|---|---|
| 2 | J7-2 | N6 | 14 | A0 | in | U_IN4 ch1 |  | same |
| 3 | J7-3 | J1 | 35 | A1 | in | U_IN4 ch2 |  | same |
| 4 | J7-4 | H1 | 35 | SIZ0 | in | U_IN4 ch3 |  | same |
| 5 | J7-5 | E1 | 35 | SIZ1 | in | U_IN4 ch4 |  | same |
| 6 | J7-6 | G4 | 35 | FC0 | in | U_IN4 ch5 |  | same |
| 7 | J7-7 | G1 | 35 | RESET_OUT\* | out | U_RST 2A (SN74LVC2G07, open-drain, wired-AND with DONE) -> SYSRESET\*; beside the clock | P1 b16 (SYSRESET\*) | DBG_D4 |
| 8 | J7-8 | C4 | 35 | PWR_OFF | out | U_PWR (74AHCT1G126 OE, A = +5V) -> PWR_REQ; beside the clock | P2 b29 (PWR_REQ) | DBG_D6 |
| 9 | J7-9 | E5 | 35 | RESET_KICK | out | U_KICK (74AHCT1G126 OE, A = +5V) -> SYSRESET\*; beside the clock | P1 b16 (SYSRESET\*) | DBG_D5 |
| 10 | J7-10 | A3 | 35 | SEL1\* | out | U_BSTB ch1 | P2 b2 | DEV_CODE0 |
| 11 | J7-11 | A4 | 35 | SEL2\* | out | U_BSTB ch2 | P2 b6 | DEV_CODE1 |
| 12 | J7-12 | D1 | 35 | SEL3\* | out | U_BSTB ch3 | P2 b10 | DEV_CODE2 |
| 13 | J7-13 | C2 | 35 | SEL4\* | out | U_BSTB ch4 | P2 b14 | DEV_CODE3 |
| 14 | J7-14 | B5 | 35 | ACK\* | in | U_IN5 ch4 | P1 b15 | nEXP_ACK |
| 16 | J8-2 | M6 | 14 | FPU_SENSE\* | in | direct from the 68882's SENSE (pin 4), 47K pull-up to 3V3_FPGA |  | DBG_D0 |
| 17 | J8-3 | K1 | 35 | FC2 | in | U_IN4 ch7 |  | same |
| 18 | J8-4 | H2 | 35 | R/W | in | U_IN4 ch8 |  | same |
| 19 | J8-5 | F2 | 35 | AS\* | in | U_IN5 ch1 |  | same |
| 20 | J8-6 | G5 | 35 | CBREQ\* | in | U_IN5 ch2 |  | same |
| 21 | J8-7 | G2 | 35 | SYSRESET\* | in | U_IN5 ch3 | P1 b16 | nSYS_RESET |
| 22 | J8-8 | D4 | 35 | FCLK | in | U_CLK (74LVC1G34, 33 ohm), as V4 | P2 b30 | CPU_CLK |
| 23 | J8-9 | F5 | 35 | PWR_REQ | in | U_IN5 ch8 (1K, as V4) | P2 b29 | PWR_REQ |
| 24 | J8-10 | B4 | 35 | SEL5\* | out | U_BSTB ch5 | P2 b18 | nDEV_EN |
| 25 | J8-11 | A5 | 35 | SEL6\* | out | U_BSTB ch6 | P2 b22 | SRAM_BA3 |
| 26 | J8-12 | E2 | 35 | SEL7\* | out | U_BSTB ch7 | P2 b26 | nEXP_VMEM_CS |
| 27 | J8-13 | C3 | 35 | FC1 | in | U_IN4 ch6 |  | same |
| 28 | J8-14 | B6 | 35 | RD\* | out | U_BSTB ch8 | P1 b11 | nEXP_VIO_CS |
| 30 | J9-2 | P9 | 14 | STATUS_LED | out | direct: 330 ohm and an LED to ground |  | DBG_D1 |
| 31 | J9-3 | L2 | 35 | DSACK1\* | out | U_CPU ch2 |  | same |
| 32 | J9-4 | K2 | 35 | DSACK_OE\* | out | U_CPU /1OE |  | same |
| 33 | J9-5 | H3 | 35 | STERM\* | out | U_CPU ch5 |  | same |
| 34 | J9-6 | H4 | 35 | A16 | in | U_IN2 ch1 |  | same |
| 35 | J9-7 | J4 | 35 | A17 | in | U_IN2 ch2 |  | same |
| 36 | J9-8 | D3 | 35 | A18 | in | U_IN2 ch3 |  | same |
| 37 | J9-9 | F3 | 35 | A19 | in | U_IN2 ch4 |  | same |
| 38 | J9-10 | D5 | 35 | A20 | in | U_IN2 ch5 |  | same |
| 39 | J9-11 | B1 | 35 | A21 | in | U_IN2 ch6 |  | same |
| 40 | J9-12 | A2 | 35 | A22 | in | U_IN2 ch7 |  | same |
| 41 | J9-13 | C6 | 35 | A23 | in | U_IN2 ch8 |  | same |
| 42 | J9-14 | A7 | 35 | A2 | in | U_IN5 ch5 |  | same |
| 44 | J10-2 | N9 | 14 | A24 | in | U_IN3 ch1 |  | same |
| 45 | J10-3 | L3 | 35 | CBACK\* | out | U_CPU ch7 |  | same |
| 46 | J10-4 | K3 | 35 | DSACK0\* | out | U_CPU ch1 |  | same |
| 47 | J10-5 | J3 | 35 | CIIN\* | out | U_CPU ch6 |  | same |
| 48 | J10-6 | H5 | 35 | A25 | in | U_IN3 ch2 |  | same |
| 49 | J10-7 | J5 | 35 | A26 | in | U_IN3 ch3 |  | same |
| 50 | J10-8 | E3 | 35 | A27 | in | U_IN3 ch4 |  | same |
| 51 | J10-9 | F4 | 35 | A28 | in | U_IN3 ch5 |  | same |
| 52 | J10-10 | D6 | 35 | A29 | in | U_IN3 ch6 |  | same |
| 53 | J10-11 | C1 | 35 | A30 | in | U_IN3 ch7 |  | same |
| 54 | J10-12 | B2 | 35 | A31 | in | U_IN3 ch8 |  | same |
| 55 | J10-13 | C7 | 35 | A3 | in | U_IN5 ch6 |  | same |
| 56 | J10-14 | B7 | 35 | WR\* | out | U_BSTB ch9 | P1 b13 | SRAM_BA2 |
| 58 | J11-2 | T8 | 14 | INTB2\* | in | U_IN7 ch1 | P2 b7 | nRAS0 |
| 59 | J11-3 | T5 | 14 | INTB3\* | in | U_IN7 ch2 | P2 b11 | nRAS1 |
| 60 | J11-4 | R7 | 14 | INTB4\* | in | U_IN7 ch3 | P2 b15 | nRAS2 |
| 61 | J11-5 | R8 | 14 | INTB5\* | in | U_IN7 ch4 | P2 b19 | nRAS3 |
| 62 | J11-6 | R11 | 14 | INTB6\* | in | U_IN7 ch5 | P2 b23 | nRAS4 |
| 63 | J11-7 | K5 | 35 | BURST\* | out | U_BSTB ch10 (Qwiic SDA: leave the Au Qwiic unplugged) | P2 a27 | DBG_D3 |
| 64 | J11-8 | P11 | 14 | INTB7\* | in | U_IN7 ch6 | P2 b27 | nRAS5 |
| 65 | J11-9 | N12 | 14 | BERR_IN\* | in | U_IN7 ch7 | P1 b12 | nRAS6 |
| 66 | J11-10 | M1 | 34 | PWR_RESET\* | in | U_IN7 ch8 | P2 b32 | nRAS7 |
| 67 | J11-11 | N2 | 34 | RSVIN1 | in | U_BRSV ch5 | P2 c24 | nCAS0 |
| 68 | J11-12 | P3 | 34 | RSVIN2 | in | U_BRSV ch6 | P2 c28 | nCAS1 |
| 69 | J11-13 | M4 | 34 | RSVIN3 | in | U_BRSV ch7 | P2 a28 | nCAS2 |
| 70 | J11-14 | L5 | 34 | RSVIN4 | in | U_BRSV ch8 | P2 a29 | nCAS3 |
| 72 | J12-2 | T7 | 14 | IORQ\* | out | U_BSTB ch11 | P1 b9 | nDRAM_WE |
| 73 | J12-3 | R5 | 14 | CFG\* | out | U_BSTB ch12 | P1 b20 | DRAM_MUX |
| 74 | J12-4 | R6 | 14 | LED_DATA | out | U_LED (74LVC1G34) | P1 b19 | DBG_D2 |
| 75 | J12-5 | P8 | 14 | BDATA_OE\* | out | U_BDAT1/2 /OE | D31-D0 (P1, P2 row a) | nDRAM_BUF_OE |
| 76 | J12-6 | R10 | 14 | WAIT\* | in | U_IN5 ch7 | P1 b17 | IORDY |
| 77 | J12-7 | E6 | 35 | A15 | in | U_IN1 ch8 |  | same |
| 78 | J12-8 | P10 | 14 | A8 | in | U_IN1 ch1 |  | same |
| 79 | J12-9 | N11 | 14 | A9 | in | U_IN1 ch2 |  | same |
| 80 | J12-10 | M2 | 34 | A10 | in | U_IN1 ch3 |  | same |
| 81 | J12-11 | N3 | 34 | A11 | in | U_IN1 ch4 |  | same |
| 82 | J12-12 | P4 | 34 | A12 | in | U_IN1 ch5 |  | same |
| 83 | J12-13 | L4 | 34 | A13 | in | U_IN1 ch6 |  | same |
| 84 | J12-14 | P5 | 34 | A14 | in | U_IN1 ch7 |  | same |
| 86 | J13-2 | T10 | 14 | DGNT\* | out | U_BRSV ch1 | P2 c21 | nSRAM_CE0 |
| 87 | J13-3 | T12 | 14 | DTACK\* | out | U_BRSV ch2 | P2 c23 | nSRAM_CE1 |
| 88 | J13-4 | T13 | 14 | DBERR\* | out | U_BRSV ch3 | P2 c25 | nSRAM_CE2 |
| 89 | J13-5 | T15 | 14 | RSVOUT1 | out | U_BRSV ch4 | P2 c27 | nSRAM_CE3 |
| 90 | J13-6 | R16 | 14 | BE0\* | out | U_BSTB ch13 | P1 a24 | same |
| 91 | J13-7 | N16 | 14 | BE1\* | out | U_BSTB ch14 | P1 a25 | same |
| 92 | J13-8 | P13 | 14 | BE2\* | out | U_BSTB ch15 | P2 a24 | same |
| 94 | J13-10 | P1 | 34 | BE3\* | out | U_BSTB ch16 | P2 a25 | same |
| 95 | J13-11 | R1 | 34 | D24 | io | U_DATA ch1 |  | same |
| 96 | J13-12 | T2 | 34 | D25 | io | U_DATA ch2 |  | same |
| 97 | J13-13 | T3 | 34 | D26 | io | U_DATA ch3 |  | same |
| 98 | J13-14 | N4 | 34 | D27 | io | U_DATA ch4 |  | same |
| 100 | J14-2 | T9 | 14 | IPL0\* | out | U_MEM2 ch5 |  | same |
| 101 | J14-3 | R12 | 14 | FLASH_CE\* | out | U_MEM2 ch1 |  | same |
| 102 | J14-4 | R13 | 14 | BERR\* | out | U_CPU ch8 |  | same |
| 103 | J14-5 | T14 | 14 | BGACK\* | out | U_MEM2 ch2 -> the 68030's BGACK\* |  | DBG_CLK1 |
| 104 | J14-6 | R15 | 14 | BUS_DIR | out | direct: DIR of U_BADR1, U_BADR2 and U_BCTL, /4OE of U_BSTB; 10K pull-down |  | DBG_CLK2 |
| 105 | J14-7 | M16 | 14 | IPL1\* | out | U_MEM2 ch6 |  | same |
| 106 | J14-8 | N13 | 14 | IPL2\* | out | U_MEM2 ch7 |  | same |
| 108 | J14-10 | N1 | 34 | DATA_OE\* | out | U_DATA /OE |  | same |
| 109 | J14-11 | R2 | 34 | D28 | io | U_DATA ch5 |  | same |
| 110 | J14-12 | R3 | 34 | D29 | io | U_DATA ch6 |  | same |
| 111 | J14-13 | T4 | 34 | D30 | io | U_DATA ch7 |  | same |
| 112 | J14-14 | M5 | 34 | D31 | io | U_DATA ch8 |  | same |
| 114 | J17-2 | K13 | 14 | INTA1\* | in | U_IN6 ch1 (100 ohm) | P2 b1 | IRQ_IDE1 |
| 115 | J17-3 | L14 | 14 | INTA3\* | in | U_IN6 ch3 (100 ohm) | P2 b9 | IRQ_UARTA |
| 116 | J17-4 | P6 | 14 | RESET_BTN\* | in | direct: the Au's RESET net (its 10K pull-up and S1); SW1 and J_RST through 1K |  | NC (the Au's RESET button and 10K pull-up) |
| 120 | J18-2 | K12 | 14 | INTA2\* | in | U_IN6 ch2 (100 ohm) | P2 b5 | IRQ_IDE2 |
| 121 | J18-3 | L13 | 14 | INTA4\* | in | U_IN6 ch4 (100 ohm) | P2 b13 | IRQ_UARTB |
| 126 | J19-2 | M15 | 14 | INTA5\* | in | U_IN6 ch5 (100 ohm) | P2 b17 | nIRQ_RTC |
| 127 | J19-3 | M12 | 14 | INTA7\* | in | U_IN6 ch7 (100 ohm) | P2 b25 | nIRQ_EXP2 |
| 132 | J20-2 | M14 | 14 | INTA6\* | in | U_IN6 ch6 (100 ohm) | P2 b21 | nIRQ_EXP1 |
| 133 | J20-3 | P14 | 14 | INTB1\* | in | U_IN6 ch8 (100 ohm) | P2 b3 | nIRQ_EXP3 |

**The DipTrace part** is V4's, with this card's pin names:
* [`fpga/CPUCard_pinlist.csv`](../fpga/CPUCard_pinlist.csv) is the table above in V4's pin-list format. The 25 pins the FPGA doesn't use keep V4's nets. The nets use V4's spelling: an active-low X\* is nX (SEL1\* is nSEL1), and R/W stays R/W.
* [`fpga/CPUCard_BrWide.libxml`](../fpga/CPUCard_BrWide.libxml) is the pattern, CPUCard_BrWide_V2. It is V4's footprint, unchanged: the Br upside-down with the Au on top, so the hole pattern is mirrored, and V4's 3D model at V4's height (Section 7).
* [`fpga/CPUCard_BrWide.elixml`](../fpga/CPUCard_BrWide.elixml) is the component, CPUCard_BrWide_V2 (RefDes J), with the pattern attached. As on V4 it has three parts: Bank A (pins 1-56), Bank B (57-112) and Control (113-136). Each pin's type comes from the Dir column, and FCLK carries the clock mark.
* **Loading them:** in DipTrace's Pattern Editor and Component Editor, Library > Import > DipXML.
* **Checked against this table and V4's part:** every FPGA pin's name and type match the table, and the pads, outline, holes and 3D model match V4's Roscoe_BrWide part. 50 pins have new names (and their pads new notes) and 22 new types. Apart from the part's and library's names, nothing else differs.
* **After a change to this table,** change the CSV's row to match, then run these from `V2`:
  ```
  powershell -NoProfile -ExecutionPolicy Bypass -File fpga\gen-diptrace.ps1 -PinList fpga\CPUCard_pinlist.csv -Out fpga\CPUCard_BrWide.libxml -PartName CPUCard_BrWide_V2 -LibName "Roscoe CPU Card Br Wide" -Board "the Roscoe CPU card"
  powershell -NoProfile -ExecutionPolicy Bypass -File fpga\gen-diptrace-symbol.ps1 -PinList fpga\CPUCard_pinlist.csv -Pattern fpga\CPUCard_BrWide.libxml -Out fpga\CPUCard_BrWide.elixml -PartName CPUCard_BrWide_V2 -LibName "Roscoe CPU Card Br Wide" -Board "the Roscoe CPU card" -ClockNet FCLK
  ```

## 5 Clocks

* **Y1, the oscillator, is on the CPU card** (Jeff, 6 Dec 2026), in a socket. So the CPU's speed grade and its clock are on the same card.
* **Its output goes to the backplane.** U_OSC, a 74LVC1G34 on +3.3V, sends it through 33 ohm to slot 0's P1 b23. The backplane takes it to its clock buffer's input.
  * **Every clock in the system still comes from that one buffer** (the CDCLVC1110), so the skew budget is unchanged ([BackplaneTiming.md](BackplaneTiming.md) 9). Put the buffer near slot 0, so the trace from b23 is short.
  * **b23 was one of slot 0's spares.** It has a ground on each side in row b: b22, and b24 (GA0, grounded at slot 0).
  * **U_OSC is a 3.3 V part** because the buffer runs at 3.3 V, and its input mustn't go above its supply.
  * **The oscillator moves.** Backplane.md 7 put it beside the buffer. Backplane.md 0.8 and BackplanePinout.md 0.5 move it here.
* **The 68030** takes BCLK at P1 b6. Its CLK input takes TTL levels, so the buffer's 3.3 V swing is enough (BackplaneTiming.md 3).
* **The FPGA** takes FCLK at P2 b30, a second buffer output, matched to the rest.
  * U_CLK, a 74LVC1G34 on 3V3_FPGA, passes it through 33 ohm to ball D4 (Br pin 22), a clock-capable pin, just as V4 passes CPU_CLK.
  * U_CLK keeps the backplane's clock out of the FPGA while the Au is off.
  * Its 1-4 ns delay is what BackplaneTiming.md assumes at 16-20 MHz.
  * **25 MHz needs a faster path.** Above 16 MHz the FPGA also needs its MMCM, and at 25 MHz its clock must be within ±0.5 ns of the 68030's (BackplaneTiming.md 1.2, item 9). That needs a faster part in U_CLK's place: for example a single FET bus switch on 3V3_FPGA, which isolates the same way. Check that one fits U_CLK's footprint.
* **The 68882** takes Y1 through U_FPUCLK, a 74AHCT1G126 on +5V with 22-33 ohm (Jeff, 6 Dec 2026).
  * Its OE (pin 1) is tied to +5V, so it's a plain buffer: A pin 2, Y pin 4 (TI's data sheet, SCLS380L).
  * Its inputs take TTL levels, so Y1's 3.3 V drives it.
  * It's the same part as U_KICK and U_PWR.
  * The 68882's bus interface is asynchronous, so its clock needn't line up with the 68030's.
  * The 5 V part gives the 68882 the full swing that V4's 74AC04 does.

## 6 Reset and power

**Three things pull SYSRESET* low.** It's on P1 b16, bussed, with the backplane's 1K pull-up.
* **The power controller** on the backplane pulls it around power-up and power-down, and if the supply fails.
  * It pulls it through a Schottky diode, as V4's D15 does (anode on SYSRESET*), and tells the FPGA on its own line, PWR_RESET*.
  * The diode keeps the other two resets off PWR_RESET*, so the FPGA can tell them apart ([BackplanePinout.md](BackplanePinout.md) 4).
* **The 68030's RESET instruction** pulls it for 512 clocks, which resets every card (2.5).
* **U_RST** pulls it while the FPGA loads, and whenever the FPGA asks: after the power controller's reset, and for the reset button. That's IOCTRL's job on V4.
  * U_RST is an SN74LVC2G07 on +3.3V (Jeff, 6 Dec 2026): two open-drain buffers with both outputs on SYSRESET*.
    * DONE drives 1A and RESET_OUT* drives 2A, so either one low holds the line. That's the AND of the two.
    * TI's product page gives what the line needs. Its open-drain outputs take up to 5.5 V, so the 1K pull-up to +5V is safe, and it sinks 24 mA at 3.3 V against that pull-up's 5 mA. Ioff keeps it safe while +3.3V is off.
    * Pins, from Nexperia's 74LVC2G07GV (SOT457) in DipTrace's library: 1A 1, GND 2, 2A 3, 2Y 4, VCC 5, 1Y 6. Check a TI DBV part against its data sheet.
  * **RESET_OUT* has a 1K pull-down.** The FPGA raises DONE one startup clock before it releases its pins (Xilinx's default order), so for a moment RESET_OUT* floats. The pull-down makes a floating pin mean reset, against the FPGA's weak pull-ups too, if they're on during configuration.

**The release kick.**
* **Why:** the 68030's RESET input must change within 1.5 clocks (#32, [Roscoe_FPGA_Redesign.md](../fpga/Roscoe_FPGA_Redesign.md)). A 1K pull-up into eight slots' load can't do that.
* **How:** U_KICK drives the line high for two clocks as the FPGA releases it, as IOCTRL does on V4.
  * U_KICK is a 74AHCT1G126 on +5V, with its input tied high and its enable from RESET_KICK.
  * The backplane's pull-up should go to +5V, as V4's R47 does, and U_KICK drives to the same level.
* **The order:** the FPGA releases RESET_OUT*, kicks for two clocks, then leaves the line to the pull-up.
  * It kicks only while PWR_RESET* is high, so U_KICK never fights the power controller.
  * It never kicks after the 68030's RESET instruction, which releases the line itself.

**At power-up:**
1. The power controller holds SYSRESET* as the supplies come up, and U_RST holds it while DONE is low.
2. The FPGA loads, with its RESET_OUT* register starting low.
3. Once PWR_RESET* is high, the FPGA waits out its stretch (IOCTRL's is 1024 clocks), releases RESET_OUT*, and kicks.

A reload over JTAG drops DONE, so it resets the machine cleanly, as on V4.

**The reset button** is on the CPU card (Jeff, 6 Dec 2026), as it's on V4's main board.
* **SW1,** a push button on the card's front edge, and **J_RST,** a 2-pin header for the case's reset switch, are wired in parallel, as V4's U66 and J17 are.
* **They pull RESET_BTN* low through 1K.** RESET_BTN* is Br pin 116, the Au's own RESET net (ball P6). The Au already has a 10K pull-up and its own button, S1, on it, so S1 works as a second reset button.
  * Add 100 nF from pin 116 to ground, against noise on the cable.
  * With SW1 or the case's switch held, the line sits at 0.3 V (the 1K against the 10K).
* **What a press does:** the FPGA debounces it (V4's controller wants 150 ms steady), then does what V4's power controller and IOCTRL do between them ([main.c](../firmware/PowerControlModule/main.c) lines 364-394):
  1. it pulls RESET_OUT* low as soon as the press is seen, and holds it while the button is down;
  2. once the button is let go, it waits out the stretch, releases RESET_OUT* and kicks, as at power-up.
* **The power controller isn't involved.** PWR_RESET* stays high and the power stays on. The controller's own reset-button input is left unused (Backplane.md 8).
* **The button works only once the FPGA has loaded.** That's enough, since U_RST holds the machine in reset until then.
* **A reload header stays optional, as on V4:** 2 pins from PROGRAM_B (Br pin 122) to ground. A reload drops DONE, so it resets the machine too.

**Power.** PWR_REQ (slot 0's P2 b29) is V4's PWR_REQGR line. The power controller pulses it high to interrupt the CPU, and the CPU card drives it high to ask for power-off ([BackplanePinout.md](BackplanePinout.md) 4).
* **Reading it:** the FPGA reads it through U_IN5 ch8, with V4's 1K.
* **Driving it:** the FPGA drives it through U_PWR, a 74AHCT1G126 on +5V with its input tied high and its enable from PWR_OFF.
  * On V4 this is POWER_CONTROL_OUT. IOCTRL drives it high while the power-off bit (0x3000_0202 bit 0) is set, and otherwise leaves it Hi-Z.
  * On the CPU card, the bit moves into the FPGA.
* **Why a 5 V driver:** the controller's ATtiny reads at CMOS levels, 3.0 V at 5 V, which is too close to a 3.3 V output.

**Pull-ups and pull-downs.**
* **Four outputs rest low.** RESET_KICK, PWR_OFF and BUS_DIR are active high, with 10K pull-downs, and RESET_OUT* has its 1K pull-down.
  * While the Au is off or loading, all four sit low: reset held, no kick, no power-off, and the CPU card driving the bus.
  * Active-low enables wouldn't work for U_KICK and U_PWR. V4-style pull-ups on 3V3_FPGA sit at 0 V while the Au is off, which would turn both drivers on.
  * BUS_DIR drives parts on +3.3V as well as 3V3_FPGA, so it too needs a pull-down that holds while the Au is off.
* **The other FPGA outputs keep V4's pull-ups** on their FPGA-side nets, except LED_DATA, which gets a pull-down. So BGACK*, DGNT*, DTACK* and DBERR* rest inactive while the FPGA loads.
* **The 68030's own outputs** get pull-ups, and FC0-FC2 pull-downs, for the time it's off its bus (2.7).
* **The direct pins:** FPU_SENSE* has its 47K pull-up to 3V3_FPGA (2.2), and RESET_BTN* has the Au's 10K. STATUS_LED needs neither.
* **DONE keeps V4's 100K pull-down** (R143). With no Au fitted, DONE would float; the pull-down makes U_RST hold reset.

## 7 Open points

* **The oscillator's route** through slot 0's P1 b23 (Section 5) is new. Check it in the backplane's layout and simulation.
* **3V3_FPGA's load.** U_BSTB, U_BCTL and U_BRSV drive bus lines, which V4's translators don't. Either:
  * check that the Au's regulator has the current to spare;
  * or move them to +3.3V. Their outputs are then undefined for the few ms before the Au is up, while the power controller holds reset.
* **Lines left undriven while the Au is off.** U_BSTB's, U_BCTL's and U_BRSV's outputs are off then, and the power controller holds reset. Still:
  * VME-style Thevenin terminations would hold the bussed lines high, but RC terminations wouldn't;
  * the radial SEL* lines have no termination at all.

  A 10K pull-up on each SEL* at the backplane would settle those.
* **25 MHz** needs a faster part in U_CLK's place (Section 5).
* **DMA** (2.7; Backplane.md 6):
  * how long a card may keep the bus, and the 68030's turn between cards;
  * whether DMA that can write locks is worth a pin for the BR*/BG* handshake;
  * the start flop's metastability: a card's AS* can reach it inside an edge's setup and hold window, which the timing model doesn't cover. Only a run's first transfer meets it, since a streaming card's AS* doesn't change;
  * DMA to 8- and 16-bit windows, which the first version refuses.
* **No spare pins** (Section 3). A new need takes a reserved line's pin, or STATUS_LED's or FPU_SENSE*'s.
* **The front edge.** SW1, J_RST and D1 belong there, on the front panel if there is one. Where that is waits on the mechanics (Backplane.md question 3).
* **The FPGA's height.** The DipTrace part's 3D model puts the Br at V4's height, its lower face 11 mm up (8.5 mm sockets and 2.5 mm spacers). The Au plugs in 4 mm above the Br, so its top is about 18 mm above the card. At 0.8" pitch the next card's back is 18.7 mm away (20.32 mm less a 1.6 mm board), before its leads. So either:
  * the backplane leaves a double pitch after slot 0;
  * or the Br sits lower: without the sockets it is 8.5 mm lower, with less room under it. `gen-diptrace.ps1 -Stack` moves the model.

  Settle it with the mechanics (Backplane.md question 3).
* **Boot code:** the flash stays, as on V4, so the 68030 can rewrite it. Boot code in the FPGA's block RAM would drop the flash and FLASH_CE*.
* **The HDL:** the top level's ports change.
  * The DRAM, SRAM and IOCTRL ports go.
  * The bus, reset and power ports arrive, with FPU_SENSE*, RESET_BTN* and STATUS_LED, and DMA's BGACK*, BUS_DIR, DGNT*, DTACK* and DBERR*.
  * Backplane.md 9 lists the logic.

## 8 Parts list

This is what the card needs: the number to order, how many, and the package (Jeff, 6 Dec 2026). Nothing is drawn yet, so the resistor and capacitor counts come from the text above and will change with the schematic.
* **Where the numbers come from.** A part that's on V4 keeps V4's number, from its netlist ([`schematic/RoscoeMainboardV4Final.net`](../schematic/RoscoeMainboardV4Final.net)). Every new number was checked to exist, in DipTrace's vendor libraries, on the maker's page or in distributors' listings. The Notes say which.
* **Totals:**
  * 29 chips, the oscillator and the two Alchitry boards;
  * 105 resistors and 5 resistor arrays;
  * 65 capacitors;
  * 2 bus connectors, 4 chip sockets and 6 sockets for the Br.

### 8.1 Chips and modules

| Ref | Part number | Qty | Package | Notes |
|---|---|---|---|---|
| CPU | MC68030RC16 | 1 | 128-pin PGA, socketed | RC is the PGA ([MC68030 data sheet](../datasheets/MC68030_Data_Sheet_1991.pdf), "Pin assignments"), and 16 the 16 MHz grade. Many carry a letter after it, such as MC68030RC16C. A faster clock needs a faster grade. Out of production, so surplus, as V4's. |
| FPU | MC68882FN16 | 1 | 68-pin PLCC, socketed | FN is the PLCC ([findchips](https://www.findchips.com/detail/mc68882fn16/NXP-Semiconductors)). At 16 MHz the 20 and 25 MHz grades work too. The 33 MHz grade doesn't: its clock must be at least 16.7 MHz ([68882-NXP.pdf](../datasheets/68882-NXP.pdf), clock input table). Out of production. Optional: FPU_SENSE\* sees an empty socket (2.2). |
| FPGA | Alchitry Au V2 (XC7A35T) | 1 | Module | As V4 |
| FPGA | Alchitry Br Wide V2 | 1 | Module, upside-down on the card (Section 4) | As V4 |
| Boot flash | SST39SF040-70-4C-PHE | 1 | 32-pin PDIP, 600 mil, socketed | Microchip, 70 ns. V4's HDL reads it with 1 wait state, enough for 70 ns ([Roscoe_FPGA_Redesign.md](../fpga/Roscoe_FPGA_Redesign.md), "Boot-flash reads"). Distributors list the 55 ns grade only in PLCC and TSOP. [DigiKey](https://www.digikey.com/en/products/detail/microchip-technology/SST39SF040-70-4C-PHE/2297835) lists it as active, but [Mouser](https://www.mouser.co.uk/ProductDetail/804-39SF0407CPHE) as due for obsolescence, so keep a spare. |
| U_FPUCS | 74AHCT138D,118 | 1 | SOIC-16 | As V4's U68 |
| U_IN1-U_IN7 | 74LVC541AD,118 | 7 | SOIC-20, 7.5 mm wide, as are all the SOIC-20s here | As V4 |
| U_CPU | 74LVC244AD,118 | 1 | SOIC-20 | As V4's U58 |
| U_DATA | 74LVC245AD,118 | 1 | SOIC-20 | As V4's U45 |
| U_MEM2 | 74AHCT541D,118 | 1 | SOIC-20 | As V4 |
| U_BSTB | SN74LVTH16244ADLR | 1 | SSOP-48 (TI's DL), 7.5 mm wide, 0.635 mm pitch | TI, [active](https://www.ti.com/product/SN74LVTH16244A); [DigiKey](https://www.digikey.ca/en/products/detail/texas-instruments/SN74LVTH16244ADLR/276904) lists it as active. SSOP-48 rather than TSSOP-48 (DGG), as it's easier to solder by hand (Jeff, 7 Dec 2026). |
| U_BADR1, U_BADR2, U_BDAT1, U_BDAT2 | SN74LVTH16245ADLR | 4 | SSOP-48 (DL) | TI, [active](https://www.ti.com/product/SN74LVTH16245A); [DigiKey](https://www.digikey.ca/en/products/detail/texas-instruments/SN74LVTH16245ADLR/374418) lists it as active. |
| U_BCTL | SN74LVTH245ADW | 1 | SOIC-20 | TI, [active](https://www.ti.com/product/SN74LVTH245A) |
| U_BRSV | SN74LVTH244ADW | 1 | SOIC-20 | TI, [active](https://www.ti.com/product/SN74LVTH244A) |
| U_OSC, U_CLK, U_LED | 74LVC1G34GV,125 | 3 | SOT753 (SOT-23-5) | As V4's U44 |
| U_FPUCLK, U_KICK, U_PWR | 74AHCT1G126GV,125 | 3 | SOT753 | Nexperia. Its pins match TI's SN74AHCT1G126 in DBV: OE 1, A 2, GND 3, Y 4, VCC 5. |
| U_RD | 74AHCT1G00GV,125 | 1 | SOT753 | Nexperia: B 1, A 2, GND 3, Y 4, VCC 5 |
| U_RST | 74LVC2G07GV,125 | 1 | SOT457 (SOT-23-6) | Nexperia. Section 6 gives its pins. |
| Y1 | ACHL-16.000MHZ-EK | 1 | Half-size DIP, 4 pins, socketed | Abracon: 3.3 V HCMOS, 16 MHz, [in production](https://octopart.com/part/abracon/ACHL-16.000MHZ-EK). Its frequency is the system clock's. |

The DipTrace vendor libraries hold all the Nexperia parts, SN74LVTH245ADW and SN74LVTH244ADW. They hold the two 16-bit LVTH parts in SSOP-48 as SN74LVTH16244ADL and SN74LVTH16245ADL, the tube versions of the numbers above; the R marks a reel.

### 8.2 Connectors, sockets and hardware

| Ref | Part number | Qty | Package | Notes |
|---|---|---|---|---|
| P1, P2 | 86093968813H45V1LF | 2 | DIN 41612 type R socket, 96 pins, right-angle, through-hole | Amphenol FCI ([BackplanePinout.md](BackplanePinout.md) 9) |
| CPU socket | As V4's | 1 | 128-pin PGA, 13 x 13 | V4's pattern PGA1313 |
| FPU socket | As V4's | 1 | 68-pin PLCC, through-hole | V4's pattern 68PLCC_Socket |
| Flash socket | As V4's | 1 | 32-pin DIP, 600 mil | V4's pattern DIP-32/600mil-FLSH |
| Y1's socket | 110-43-308-41-001000 | 1 | 8-pin DIP, 300 mil | Mill-Max ([DigiKey](https://www.digikey.ca/en/products/detail/mill-max-manufacturing-corp/110-43-308-41-001000/947040)). The oscillator's 4 pins fit its corners. |
| The Br's sockets | PPPC142LFBN-RC | 4 | 2 x 14 female, 0.1", 8.5 mm tall | Sullins, gold ([DigiKey](https://www.digikey.ca/en/products/detail/sullins-connector-solutions/PPPC142LFBN-RC/810253)). For the Br's J7-J14, as V4 ([NextPCB.md](NextPCB.md) 3). |
| | PPPC062LFBN-RC | 2 | 2 x 6 female, 0.1" | Sullins, the same series ([DigiKey](https://www.digikey.ca/en/products/detail/sullins-connector-solutions/PPPC062LFBN-RC/810246)). For J17-J20. |
| The Br's pins | Alchitry's header kit for the Br | 1 | Four 2 x 14 and two 2 x 6 pin headers | As V4 (Jeff, 22 Nov 2026) |
| Standoffs | M2 standoffs and screws | 4 | For the Ø2.2 mm holes through the Au and Br | As V4. Their length depends on the stack (Section 7). |
| SW1 | As V4's U66 | 1 | 6 mm tactile switch, through-hole | V4's pattern "1825910 Series Switch". To reach it through a front panel, use a right-angle switch (Section 7). |
| J_RST | 1 x 2 pin header, 0.1" | 1 | Through-hole | As V4's J17 |
| Reload header | 1 x 2 pin header, 0.1" | 1 | Through-hole | Optional: PROGRAM_B, as V4's J8 (Section 6) |
| D1 | LED | 1 | 0805 | As V4's LEDs |

V4's netlist doesn't give the part numbers of its CPU, FPU and flash sockets, so this list doesn't either.

### 8.3 Resistors and capacitors

| Value | Qty | Package | Where |
|---|---|---|---|
| 33 ohm | 61 | 0805 | 60 between the translators and the FPGA's inputs: V4's 48 (A0-A3, A8-A31, SIZ0, SIZ1, FC0-FC2, R/W, AS\*, CBREQ\*, SYSRESET\*, ACK\*, WAIT\*, FCLK and D24-D31), plus INTB2\*-INTB7\*, BERR_IN\*, PWR_RESET\* and RSVIN1-RSVIN4. And 1 at U_OSC's output (Section 5). |
| 22-33 ohm | 8 | 0805 | SEL1\*-SEL7\* at U_BSTB's outputs (2.4), and U_FPUCLK's output (Section 5) |
| 100 ohm | 8 | 0805 | INTA1\*-INTA7\* and INTB1\* into the Au's LED pins, as V4's R107-R114 |
| 330 ohm | 1 | 0805 | D1 (2.6) |
| 1K | 5 | 0805 | Two series resistors: PWR_REQ's (as V4's R106) and RESET_BTN\*'s. RESET_OUT\*'s pull-down (Section 6). DSACK0\*'s and DSACK1\*'s pull-ups to +5V (V4's R51 and R52). |
| 10K | 20 | 0805 | **7 pull-downs:** RESET_KICK, PWR_OFF, BUS_DIR and LED_DATA (Section 6), and FC0-FC2 (2.7). **13 pull-ups to +5V** on the 68030's pins: AS\*, DS\*, R/W, RMC\*, CBREQ\*, SIZ0 and SIZ1 (2.7; AS\* and R/W are V4's R145 and R144), and V4's on HALT\*, AVEC\*, BR\*, CDIS\*, MMUDIS\* and CBACK\* (R8, R49, R50, R63, R62 and R70). |
| 47K | 1 | 0805 | FPU_SENSE\*'s pull-up (2.2) |
| 100K | 1 | 0805 | DONE's pull-down, as V4's R143 (Section 6) |
| 10K x 8, bussed | 5 | YC358TJK-0710KL: a 10-pad array, 6.4 x 3.2 mm | Pull-ups to 3V3_FPGA on the other 34 FPGA outputs (Section 6), as V4's R137-R141, with 6 places spare. Yageo ([DigiKey](https://www.digikey.co.uk/en/products/detail/yageo/YC358TJK-0710KL/1005338)). |
| 100 nF, X7R | 60 | 0805 | **Decoupling**, one at each supply pin or group of adjacent ones (59): 10 at the 68030, 6 at the 68882 (pins 10, 16-18, 26-27, 43, 52-53 and 61), 4 at each 16-bit LVTH part, and 1 at each of the other 22 chips and Y1. **And RESET_BTN\*'s** (Section 6). |
| 10 µF | 3 | 1206 | Bulk: on 3V3_FPGA by the translators (as V4's C82), on +3.3V by U_BADR1-U_BDAT2, and on +5V by the 68030 |
| 100 µF | 2 | 1206 | Bulk on +5V and +3.3V, where they come in from the backplane |

* **Decoupling and bulk** aren't set anywhere above, so their rows are a starting point.
* **V4's R1, R11 and R47 don't carry over.** U_RD drives the flash's /OE, U_MEM2 drives BGACK\*, and the backplane pulls SYSRESET\* up.

## History

| Version | Date | Change |
|---|---|---|
| 0.1 | 6 Dec 2026 | First version: the parts, everything the FPGA connects to, and a pin map built from V4's (`fpga/BrWide_pinlist.csv`). 98 signals on 110 pins, 12 spare. The oscillator is on the card and feeds the backplane's clock buffer through slot 0's P1 b23. |
| 0.2 | 6 Dec 2026 | **Eight reserved bus lines (Jeff):** P2's eight spares become RSVOUT1-RSVOUT4 and RSVIN1-RSVIN4, bussed and wired to the FPGA through a new U_BRSV, but undefined (2.4). The FPGA now uses 106 of 110 pins, leaving 4 spare, so DMA would have to take the reserved lines' pins. |
| 0.3 | 6 Dec 2026 | **All eight reserved lines stay on P2 (Jeff),** rather than two moving to P1 b27-b28. That's noted in 2.4, and the open point is gone from Section 7. |
| 0.4 | 6 Dec 2026 | **The 68882's SENSE pin, a status LED and a reset button (Jeff).** FPU_SENSE* (Br pin 16) says whether a 68882 is fitted (2.2). STATUS_LED (Br pin 30) drives D1 (2.6). SW1 and J_RST, a header for the case's reset switch, reach the FPGA on the Au's own RESET pin, Br pin 116 (Section 6). The FPGA now uses 109 of 111 pins, leaving Br pins 103 and 104. Section 6 also names the power controller's diode onto SYSRESET*, as V4's D15, and the RESET instruction as a third source. |
| 0.5 | 6 Dec 2026 | **DMA (Jeff: a request per slot, on INTB*).** New 2.7: each slot's INTB* doubles as its DMA request, and the FPGA grants the bus with the slot's SEL* and a bussed DGNT*. The 68030 lets go when BGACK* alone is asserted (single-wire arbitration). DGNT*, DTACK* and DBERR* take RSVOUT1-RSVOUT3's channels and pins, leaving five reserved lines, and BGACK* (U_MEM2 ch2) and BUS_DIR take Br pins 103 and 104. The FPGA now uses all 111 pins. U_BADR1 and U_BADR2 become 74LVTH16245s and U_BCTL a 74LVTH245, all turned around by BUS_DIR; LED_DATA moves to a new U_LED; U_BSTB's BE0*-BE3* switch off during DMA. The 68030's floating outputs get pull-ups, and FC0-FC2 pull-downs. Also: the card needs no ±12V, so slot 0's 12 V pins are spares. |
| 0.6 | 6 Dec 2026 | **RSVOUT4 becomes RSVOUT1 (Jeff),** now that it's the only reserved output left. Same pin (Br 89), channel (U_BRSV ch4) and bus pin (P2 c27). |
| 0.7 | 6 Dec 2026 | **P1 b27-b28 are now plain spares (Jeff),** no longer reserved for DSACK ([BackplanePinout.md](BackplanePinout.md) 0.10). 2.4 and Section 3 updated; no FPGA pins change. |
| 0.8 | 6 Dec 2026 | **DMA's timing** ([BackplaneTiming.md](BackplaneTiming.md) 0.3): 2.7 adds the start flop on a card's AS*, DTACK*'s flop and the turn's clocks. **AS* above 16 MHz** (2.1): it misses R1, so 3-clock windows end with STERM from an F1 flop, and only 32-bit windows can be that short. Section 7 swaps the DMA-timing point for streaming and the start flop's metastability. No pins change. |
| 0.9 | 6 Dec 2026 | **Streaming is part of the DMA protocol (Jeff;** [Backplane.md](Backplane.md) 0.15**).** 2.7 says how the start flop's hold-off covers it, and Section 7 drops it as an open point. The start flop's metastability now concerns only a run's first transfer. No pins change. |
| 0.10 | 6 Dec 2026 | **The DipTrace part** (Section 4): `fpga/CPUCard_pinlist.csv`, `fpga/CPUCard_BrWide.libxml` and `fpga/CPUCard_BrWide.elixml`, V4's part with this card's pin names. V4's two scripts build it; they gain -PartName, -LibName, -Board and -ClockNet, and their default output is still V4's, byte for byte. Section 7 adds the FPGA's height against the slot pitch. No pins change. |
| 0.11 | 6 Dec 2026 | **U_FPUCLK is a 74AHCT1G126 with its OE tied high (Jeff).** Versions 0.1-0.10 named a 74AHCT1G34, which no one makes; Jeff caught it. The 1G126 is already on the card as U_KICK and U_PWR, and its inputs take TTL levels (Sections 1 and 5). No pins change. |
| 0.12 | 6 Dec 2026 | **U_RST is an SN74LVC2G07 (Jeff),** two open-drain buffers with both outputs on SYSRESET\*: DONE on 1A, RESET_OUT\* on 2A, the same AND as before (Section 6). Versions 0.1-0.11 named a 74LVC1G09, which no one makes (TI's only version is the new SN74LVC1G09B); Jeff caught it. `fpga/CPUCard_pinlist.csv`'s notes for pins 7 and 125 follow, and the DipTrace part is unchanged. Every other logic part on the card is now checked against DipTrace's vendor libraries. No pins change. |
| 0.13 | 6 Dec 2026 | **A parts list (Jeff):** new Section 8 gives each part's number, count and package. 8.1 covers chips and modules; 8.2 connectors, sockets and hardware; 8.3 resistors and capacitors. V4's parts keep V4's numbers. The new ones were checked in DipTrace's vendor libraries, on TI's product pages and in distributors' listings. The counts follow the text, and decoupling and bulk get a starting rule. Section 6 adds V4's 100K pull-down on DONE, which the text had left out. No pins change. |
| 0.14 | 7 Dec 2026 | **The 16-bit LVTH parts go to SSOP-48 (Jeff),** which is easier to solder by hand than TSSOP-48: U_BSTB is an SN74LVTH16244ADLR, and U_BADR1-U_BDAT2 are SN74LVTH16245ADLRs (8.1). DigiKey lists both as active, and DipTrace's vendor libraries hold both. No pins change. |
