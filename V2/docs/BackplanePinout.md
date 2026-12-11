# Roscoe backplane: Plan A pinout

**Version 0.10, 6 Dec 2026. Part of the backplane exploration ([Backplane.md](Backplane.md)).** This maps every pin of Plan A's two 96-pin DIN 41612 connectors:
* **P1,** which every card has;
* **P2,** which the CPU card and 32-bit cards add.

It starts from Backplane.md 0.3's strawman P1, moves a few lines beside grounds, and maps P2 pin by pin. It also places the slot LEDs and the rear headers, and Section 9 lists the connectors Jeff chose. Nothing has been laid out or simulated.

## 1 What each slot gets

| Line | Pin | Driven by | Use |
|---|---|---|---|
| SEL* | P1 b19 | the CPU card's FPGA | an access to one of the card's windows |
| INTA* | P1 b21 | the card, open-drain | an interrupt with its own level and vector in the FPGA |
| INTB* | P1 b23 | the card, open-drain | a second interrupt, handled the same way; or, on a DMA card, its bus request ([Backplane.md](Backplane.md) 6) |
| BCLK | P1 b6 | the backplane's clock buffer | the card's clock, on its own matched trace |
| GA2-GA0 | P1 b26, b25, b24 | straps on the backplane | the slot number, 1-7 |
| RSVR | P2 c17 | nothing yet | a reserved radial line (Section 4) |
| RIO1-RIO16 | P2 b2, b4 … b32 | the card | rear lines to a header behind the slot (Section 6) |
| Slot LED | none | the CPU card's FPGA | an RGB LED showing the slot's accesses, interrupts and bus errors (Section 7) |

* **The first five are on P1,** at the same pins in every slot, so a 3U card with P1 alone has them too.
* **The rear lines are on P2,** so only 6U cards have them. A 3U card keeps its connectors on its front panel.
* **The slot LED needs nothing from the card,** so every card has one.

**The FPGA's ends of these lines** leave the CPU card on slot 0's P2 row b:
* SEL*, INTA* and INTB* for the seven card slots: 21 lines;
* the FPGA's own clock;
* the power controller's two lines.

Slot 0's row b also carries the seven RSVR lines, which the CPU card leaves unconnected. The backplane routes each line to its slot (Section 5).

## 2 How the pins are placed

* **Slot 0 is keyed** by type R DIN 41612 connectors (Jeff's parts, Section 9).
  * Type R is the reversed form of type C: the plug, with its pins, goes on the backplane, and the socket on the card ([DIN 41612](https://en.wikipedia.org/wiki/DIN_41612)). So no ordinary card fits slot 0, and the CPU card fits no other slot.
  * That's what lets slots 1-7 put grounds and rear lines on P2 row b, and slot 0 reuse the pins it doesn't need.
  * Type R keeps type C's row order and pin numbering, so this map holds for both. FCI's drawings confirm it on the card side: the CPU card's type R socket has the same footprint as the other cards' type C plug.
* **Grounds:** rows a and c of both connectors have a ground at every fourth pin (6, 10, 14, 18, 22, 26 and 30), and the grounds line up across the rows. Every signal has a ground or supply pin within two places in its own row. Row b of P1 has seven grounds as well.
* **P2 row b at slots 1-7 has a ground on every odd pin.** Between their own grounds, rows a and c have their signals at odd, even, odd pins. So these grounds sit directly beside two-thirds of P2's signals, and diagonally beside the rest. That helps most on the memory cards, which are 6U and switch all 32 data lines at once.
* **Power** sits at both ends of each row: +5V at pins 1 and 32, +3.3V at pins 2 and 31. +12V and -12V are in P1 row b, except at slot 0 (Section 3), and +5VSB is in P2 row c.
* **Clocks and strobes sit beside grounds.**
  * BCLK has grounds on all four sides, because crosstalk that moves its edge comes straight out of the ±0.5 ns skew budget.
  * AS*, RD*, WR*, ACK*, WAIT* and SEL* each have a ground beside them in row b.
  * The middle places between row b's grounds hold slow or static lines: BERR*, SYSRESET* and CFG*.
* **The two connectors match.** Row a holds data and row c address, on both:
  * P1 a3-a23 carry D16-D31, and P2 a3-a23 carry D0-D15;
  * each half's byte enables sit at a24-a25;
  * P1 row c starts at A0, and P2 row c at A24.

  A 32-bit card's two halves can be laid out alike.

## 3 P1, every slot

| Pin | Row a | Row b | Row c |
|---|---|---|---|
| 1 | +5V | +5V | +5V |
| 2 | +3.3V | +3.3V | +3.3V |
| 3 | D16 | +12V (spare at slot 0) | A0 |
| 4 | D17 | R/W | A1 |
| 5 | D18 | GND | A2 |
| 6 | GND | BCLK (radial) | GND |
| 7 | D19 | GND | A3 |
| 8 | D20 | AS* | A4 |
| 9 | D21 | IORQ* | A5 |
| 10 | GND | GND | GND |
| 11 | D22 | RD* | A6 |
| 12 | D23 | BERR* | A7 |
| 13 | D24 | WR* | A8 |
| 14 | GND | GND | GND |
| 15 | D25 | ACK* | A9 |
| 16 | D26 | SYSRESET* | A10 |
| 17 | D27 | WAIT* | A11 |
| 18 | GND | GND | GND |
| 19 | D28 | SEL* (radial; LED_DATA at slot 0) | A12 |
| 20 | D29 | CFG* | A13 |
| 21 | D30 | INTA* (radial; spare at slot 0) | A14 |
| 22 | GND | GND | GND |
| 23 | D31 | INTB* (radial; OSC at slot 0) | A15 |
| 24 | BE0* | GA0 | A16 |
| 25 | BE1* | GA1 | A17 |
| 26 | GND | GA2 | GND |
| 27 | A21 | spare | A18 |
| 28 | A22 | spare | A19 |
| 29 | A23 | GND | A20 |
| 30 | GND | -12V (spare at slot 0) | GND |
| 31 | +3.3V | +3.3V | +3.3V |
| 32 | +5V | +5V | +5V |

The count: 59 signals, 2 spares, 21 grounds, 6 × +5V, 6 × +3.3V, +12V and -12V.

**The spares, b27 and b28,** are bussed traces, connected to nothing on the CPU card (Jeff, 6 Dec 2026). Until v0.10 they were reserved for DSACK0* and DSACK1*, for cards that answer with their own port size (Backplane.md 3.1, option B), but no planned card needs that. They're P1's only uncommitted pins at every slot, so they're the only room for a new signal that 3U cards can see, and the only candidates if P1 needs more grounds (Section 10).

**Changes from Backplane.md 0.3's strawman.** Rows a and c are unchanged.
* BCLK moves from b5 to b6. That puts grounds at b5, b7, a6 and c6 around it; before, it had D18 and A2 beside it.
* R/W moves to b4, AS* to b8 and IORQ* to b9.
* WR* and BERR* swap, putting WR* at b13, beside a ground. WR* can clock an I/O chip, so a glitch on it could write.
* WAIT* and SYSRESET* swap, putting WAIT* at b17, beside a ground. A glitch high on a held WAIT* could end a stretched cycle early.

**At slot 0** (the CPU card):
* b6 carries the 68030's clock, from the same buffer as every slot's.
* The CPU card has no select or interrupt lines of its own on the bus, so b19, b21 and b23 are free there. b19 carries LED_DATA, the FPGA's line to the slot LEDs (Section 7). b23 carries OSC, from the CPU card's oscillator to the clock buffer's input (Section 5). b21 is spare.
* **b3 and b30 are spare too.** The CPU card uses only +5V and +3.3V (Jeff, 6 Dec 2026), so the backplane leaves them off the 12 V rails at slot 0. Only the CPU card fits slot 0, so no card can miss them.
* GA2-GA0 read 000.

## 4 P2, the CPU card and 32-bit cards

A 3U card uses P1 alone; a 6U card adds P2. Rows a and c are bussed to every slot, slot 0 included. The one exception is c17, RSVR, which is radial. Row b is different at slot 0 and at the other slots.

| Pin | Row a | Row b, slots 1-7 | Row b, slot 0 | Row c |
|---|---|---|---|---|
| 1 | +5V | GND | INTA1* | +5V |
| 2 | +3.3V | RIO1 | SEL1* | +3.3V |
| 3 | D0 | GND | INTB1* | A24 |
| 4 | D1 | RIO2 | RSVR1 | A25 |
| 5 | D2 | GND | INTA2* | A26 |
| 6 | GND | RIO3 | SEL2* | GND |
| 7 | D3 | GND | INTB2* | A27 |
| 8 | D4 | RIO4 | RSVR2 | A28 |
| 9 | D5 | GND | INTA3* | A29 |
| 10 | GND | RIO5 | SEL3* | GND |
| 11 | D6 | GND | INTB3* | A30 |
| 12 | D7 | RIO6 | RSVR3 | A31 |
| 13 | D8 | GND | INTA4* | LOCK* (reserved) |
| 14 | GND | RIO7 | SEL4* | GND |
| 15 | D9 | GND | INTB4* | spare |
| 16 | D10 | RIO8 | RSVR4 | spare |
| 17 | D11 | GND | INTA5* | RSVR (radial, reserved; spare at slot 0) |
| 18 | GND | RIO9 | SEL5* | GND |
| 19 | D12 | GND | INTB5* | SCL (optional) |
| 20 | D13 | RIO10 | RSVR5 | SDA (optional) |
| 21 | D14 | GND | INTA6* | DGNT* |
| 22 | GND | RIO11 | SEL6* | GND |
| 23 | D15 | GND | INTB6* | DTACK* |
| 24 | BE2* | RIO12 | RSVR6 | RSVIN1 (reserved) |
| 25 | BE3* | GND | INTA7* | DBERR* |
| 26 | GND | RIO13 | SEL7* | GND |
| 27 | BURST* | GND | INTB7* | RSVOUT1 (reserved) |
| 28 | RSVIN3 (reserved) | RIO14 | RSVR7 | RSVIN2 (reserved) |
| 29 | RSVIN4 (reserved) | GND | PWR_REQ | +5VSB |
| 30 | GND | RIO15 | FCLK | GND |
| 31 | +3.3V | GND | GND | +3.3V |
| 32 | +5V | RIO16 | PWR_RESET* | +5V |

The count:
* **Rows a and c:** 33 signals, DMA's three among them; 5 reserved lines and the reserved radial line, RSVR (below); 2 spares; 14 grounds; 4 × +5V, 4 × +3.3V and +5VSB.
* **Row b at slots 1-7:** 16 grounds and 16 rear lines.
* **Row b at slot 0:** 31 lines and a ground. The CPU card connects 24 of the lines; the seven RSVR lines end there.

**DMA's lines and the reserved lines** are P2's eight former spares (Jeff, 6 Dec 2026), bussed to every slot and wired to the CPU card's FPGA. Only 6U cards see them.
* **DGNT*, DTACK* and DBERR*** (c21, c23, c25) carry DMA, driven by the CPU card ([Backplane.md](Backplane.md) 6). They took the places of three reserved lines. Each has a ground beside it in row c and, at slots 1-7, in row b, which DTACK*, a strobe, needs.
* **Five are still undefined,** and cards leave them unconnected. They're spare capacity, in case the bus needs another core signal.
  * RSVOUT1 (c27) is driven by the CPU card, and has grounds beside it too. It was RSVOUT4 until v0.9.
  * RSVIN1-RSVIN4 (c24, c28, a28, a29) are read by the CPU card.

[CPUCard.md](CPUCard.md) 2.4 and 2.7 have the CPU card's end.

**The pins DMA no longer needs.** Plan A set aside c15, c16 and c17 for BR*, BGACK* and a radial BG*. DMA now asks on INTB* and is granted over SEL* ([Backplane.md](Backplane.md) 6), so:
* **c15 and c16 are spare:** bussed traces, wired to nothing on the CPU card, whose FPGA has no pins left. They're the first pins to become grounds, if the simulation wants more (Section 10).
* **c17 stays a radial line, RSVR,** from slot 0's P2 row b to each slot. It's reserved for a later CPU card with pins to spare: as a dedicated DMA request, for example, it would give DMA cards their INTB* back. For now the CPU card leaves slot 0's ends (RSVR1-RSVR7) unconnected, and cards leave c17 unconnected.

**The rear lines** go only to the header behind their own slot (Section 6).
* RIO3, RIO5 … RIO15 sit where rows a and c have grounds, so they have grounds on all four sides. They're the place for analog video, or anything else sensitive.
* RIO1 and RIO16 have power beside them in rows a and c.
* RIO2, RIO4 … RIO14 sit beside bus lines and suit digital I/O.

**Slot 0's row b is grouped by slot.** Slot n's four lines sit together at b(4n−3) to b(4n): INTAn*, SELn*, INTBn*, RSVRn.
* Each SEL* lands where rows a and c have grounds. SEL1*, at b2, has +3.3V there instead.
* The lines on either side of each SEL* are interrupt lines, which rarely switch. As a DMA request, INTB* switches only once per turn on the bus.

**FCLK (b30)** is the FPGA's clock: a second output of the backplane's clock buffer, matched to the others. It has grounds at a30, c30 and b31. PWR_REQ, which rarely changes, is beside it at b29.

**The power controller's lines** link the CPU card to the power controller on the backplane:
* **PWR_REQ** is V4's PWR_REQGR line. The CPU card drives it to ask for power-off, and the controller pulses it to interrupt the CPU ([V3ToV4.md](V3ToV4.md)).
* **PWR_RESET*** is the controller's reset output (V4's PWR_RESETOUT), into the CPU card's reset logic. That logic holds SYSRESET* low at every slot until the FPGA is configured, as IOCTRL does on V4.
  * **The controller also pulls SYSRESET* itself,** through a Schottky diode with its anode on SYSRESET* and its cathode on PWR_RESET*, as V4's D15 (a BAT54) does.
  * So PWR_RESET* shows only the controller's own resets, never the RESET instruction's or the CPU card's. That's how the CPU card tells them apart ([CPUCard.md](CPUCard.md) 6).
  * **Give PWR_RESET* a 10K pull-up to +5VSB** beside the controller. The ATtiny releases the line to its own weak pull-up ([main.c](../firmware/PowerControlModule/main.c), RESET_SET), and V4 adds none, but here the line crosses to slot 0.

## 5 The backplane's radial wiring

Each radial line runs point to point between slot 0's P2 row b and one slot. The table gives the pin on slot 0's P2. The other end is the same pin at every slot: SEL* at P1 b19, INTA* at P1 b21, INTB* at P1 b23 and RSVR at P2 c17.

| Slot | SEL* | INTA* | INTB* | RSVR | GA2-GA0 |
|---|---|---|---|---|---|
| 1 | b2 | b1 | b3 | b4 | 001 |
| 2 | b6 | b5 | b7 | b8 | 010 |
| 3 | b10 | b9 | b11 | b12 | 011 |
| 4 | b14 | b13 | b15 | b16 | 100 |
| 5 | b18 | b17 | b19 | b20 | 101 |
| 6 | b22 | b21 | b23 | b24 | 110 |
| 7 | b26 | b25 | b27 | b28 | 111 |

* **GA straps:** a 0 bit is tied to ground and a 1 bit left open, for the card to pull up. Slot 0 reads 000.
* **Clocks:** the buffer (CDCLVC1110) drives nine matched traces. They go to P1 b6 at every slot, slot 0 included, and to P2 b30 (FCLK) at slot 0. Its tenth output is spare.
  * Its input is OSC, from the CPU card's oscillator on slot 0's P1 b23 ([CPUCard.md](CPUCard.md) 5).
  * Put the buffer near slot 0, so that trace is short.
* **The power controller** connects to slot 0's P2 b29 and b32. It also pulls SYSRESET* (P1 b16), which reaches every slot, through its diode (Section 4).

## 6 The rear headers

Behind each of slots 1-7, the backplane has room for a 34-pin (2 × 17) box header. A ribbon cable takes it to the case's rear panel, or to a small rear board. Fit only the ones a card uses.

| Header pin | Carries |
|---|---|
| 1-32 | that slot's P2 b1-b32, pin for pin: a ground on each odd pin, RIO1-RIO16 on the even pins |
| 33 | +5V |
| 34 | +3.3V |

* **On the ribbon,** every rear line has a ground on each side.
* **The card decides what its lines carry:** a VGA card's video, serial ports, Ethernet, the card's own JTAG for reprogramming it in place, or debug probes.
* **Two cards can be linked** by a ribbon between their headers, if they agree on what each line does.
* **+5V and +3.3V** come from the backplane's planes, not through the card. They're for a rear board's own parts, or a USB port's power.

## 7 The slot LEDs

Every slot gets an RGB LED, driven by the CPU card's FPGA. The cards do nothing, so 3U cards get one too.
* **The parts:** eight addressable RGB LEDs (WS2812B or SK6812 type) in a chain, one for each slot, slot 0 included.
* **The line:** LED_DATA leaves the CPU card on slot 0's P1 b19.
  * These LEDs run from +5V and want a 5 V-level data input, so a 74AHCT1G125 on the backplane buffers the line.
  * A pull-down holds the line low while the FPGA is unconfigured, so the chain stays dark.
* **What they show** is up to the FPGA and software. For example:
  * green for an access to the slot, stretched so that even one shows;
  * amber while INTA* or INTB* is asserted;
  * red after a bus timeout on the slot;
  * blue while the slot's card holds the bus for DMA;
  * any colour a card's driver sets, to show its own state.

  Slot 0's LED can show the CPU card's own state.
* **Where they go:** beside each slot on the backplane if it's in view, as in an open frame; or on a front-panel strip if the cards sit in a closed cage. The chain can run to either, so this can wait for the mechanics (Backplane.md question 3).
* **In the FPGA:** a small new block, with a stretcher and a colour register for each slot, and the chain's serial driver.

## 8 What the backplane puts on each line

| Kind | Lines | On the backplane |
|---|---|---|
| Bussed, three-state | D31-D0, A31-A0, BE0*-BE3*, AS*, IORQ*, R/W, RD*, WR*, ACK*, WAIT*, CFG*, BURST*; DGNT*, DTACK*, DBERR*; LOCK* (reserved) | terminated at both ends ([Backplane.md](Backplane.md) 7) |
| Bussed, open-drain | BERR*, SYSRESET* | a 1K pull-up |
| Radial | SEL*, out from slot 0; INTA* and INTB*, in to slot 0; RSVR (reserved) | point to point. INTA* and INTB* get 1K pull-ups. RSVR is unconnected at both ends for now. |
| Clocks | BCLK, FCLK; OSC, the buffer's input | one buffer output each, matched in length. OSC comes in on slot 0's P1 b23. |
| Straps | GA2-GA0 | ground or open, by slot |
| Rear lines | RIO1-RIO16, at slots 1-7 | to that slot's rear header only |
| LED line | LED_DATA, slot 0's P1 b19 | a pull-down, then a 74AHCT1G125 into the LED chain |
| Optional | SCL, SDA (I2C) | pull-ups, if fitted |
| Reserved | P2's RSVOUT1 and RSVIN1-RSVIN4 (a28-a29, c24 and c27-c28) | bussed traces, so terminations can be added later |
| Spare | P1 b27 and b28; P2 c15 and c16 | bussed traces, connected to nothing |
| Slot 0's spares | slot 0's P1 b3, b21 and b30, and its P2 c17 | not connected. b3 and b30 stay off the 12 V rails at slot 0. |

## 9 The connectors

Jeff's parts are all from Amphenol FCI's 8609 series. Their drawings are in [`datasheets`](../datasheets).

| Where | Part | Drawing | Kind | DIN class |
|---|---|---|---|---|
| Slots 1-7, on the backplane | 86093968124H55V1LF | C-8609-2028 ([Slot_TypeC.pdf](../datasheets/Slot_TypeC.pdf)) | type C socket, straight | 2 |
| Every other card | 86093967113H55ELF | C-8609-2001 ([Card_TypeC.pdf](../datasheets/Card_TypeC.pdf)) | type C plug, right-angle | 2 |
| Slot 0, on the backplane | 86093967814H55 | C-8609-2004 ([Slot_TypeR.pdf](../datasheets/Slot_TypeR.pdf)) | type R plug, straight | 2 |
| The CPU card | 86093968813H45V1LF | C-8609-2029 ([Card_TypeR.pdf](../datasheets/Card_TypeR.pdf)) | type R socket, right-angle | 3 |

Each slot and each 6U card takes two of its part, for P1 and P2. A 3U card takes one.

**Reading the part numbers.** FCI's code is 8609, then:
* 3 and 96: rows a, b and c fitted, 96 contacts;
* 7 for a plug or 8 for a socket, then 1 for type C or 8 for type R;
* the tails: 13 right-angle, 14 straight and long, 24 straight and short;
* H: harpoons, which hold the part in its holes while it's soldered;
* the class: 4 is DIN class 3, 5 is class 2 and 6 is class 1;
* 5: the 2.54 mm pitch;
* a lead-free suffix (V1LF, ELF).

So all four have all 96 contacts, solder tails rather than press-fit, and harpoons.

**Ratings,** from C-8609-2028 and C-8609-2029:
* **Current:** 1.5 A per contact at 20 °C, and 2 A at most. The derating with temperature should be in FCI's general drawing, C-8609-0000A, which isn't in the folder. Until then, plan on about 1 A per contact in a warm box.
* **Contact resistance:** 20 mΩ at most. Test voltage 1000 V rms; −55 to +125 °C.
* **Insertion force:** up to 0.94 N per contact. That's up to 90 N for one connector, and 180 N for a 6U card's two, so 6U cards will want injector handles (Backplane.md question 3).
* **Mating cycles:** DIN classes 1, 2 and 3 are rated for 500, 400 and 50 ([DIN 41612](https://en.wikipedia.org/wiki/DIN_41612)). The CPU card's socket is class 3, so slot 0's pair is good for about 50 insertions. The same socket in class 2 would be 86093968813H55V1LF.

**Footprints and orientation:**
* **The two card parts share one footprint.** Row a is nearest the card's edge, 5.3 mm in, with rows b and c behind it. The harpoon holes are 88.9 mm apart, between row a and the edge, 2.54 mm from row a. So the CPU card's connectors are laid out like every other card's.
* **The two backplane parts share one footprint too.** Slot 0's type R plug has the same rows, the same pin order and the same harpoon holes as the slot 1-7 sockets: 90 mm apart, in line with row b. So slot 0 is laid out like the other slots, and the CPU card faces the same way as the other cards.
* **Holes:** Ø1.0 ±0.1 mm for the contacts and Ø2.8 +0.1/−0 for the harpoons.
* **Pin 1:** seen from a card's component side, with its connector edge toward you, pin 1 is on the right. Row a sits nearest the board.
  * So if the cards stand with their component sides to the right, seen from the front, pin 1 is at the top of each connector, and row a is on the left.
* **Tails:** the slot 1-7 sockets have the short straight tails, 2.5 to 3.2 mm long, which suit a 1.6 mm backplane. On a 2.4 mm board they'd barely show through, and the long tails (code 14, 4.0 mm) would be needed. Slot 0's plug has 4.65 mm tails.
* **The card's depth:** measured off the drawings, a type R pair holds the CPU card's edge about 12.4-12.5 mm from the backplane, and a type C pair holds the other cards' about 12.6-12.7 mm. That's within about 0.3 mm, so the front panels should line up. FCI's 3D models would settle it.

**Slot 0's plug number has no lead-free suffix.** C-8609-2004 gives ELF as the lead-free suffix, so 86093967814H55 is presumably tin-lead, and 86093967814H55ELF is the lead-free one. Either works.

## 10 Open points

* **The connectors** (Section 9):
  * the derating with temperature, from C-8609-0000A;
  * class 2 for the CPU card's socket, if the CPU card will come out often.
* **More grounds, if the simulation wants them:**
  * On P1, the spares b27 and b28 are the only candidates (Section 3).
  * On P2, the spares c15 and c16 come first (Section 4).
  * After them, the reserved lines, as long as nothing uses them. The CPU card would then leave those pins unconnected.
* **I2C:** worth two pins, or drop it? It would suit temperature sensors or card EEPROMs. The CPU card's FPGA has no pin left for it.
* **RSVR, the reserved radial line** (Section 4): keep it for a later CPU card, or drop it and ground slot 0's b4, b8 … b28, which would put a ground between each slot's group there.
* **The LEDs' place** waits on the mechanics (Section 7).

## History

| Version | Date | Change |
|---|---|---|
| 0.1 | 6 Dec 2026 | First pinout. P1 starts from Backplane.md 0.3's strawman, with BCLK (now b6), R/W, AS*, IORQ*, WR* and WAIT* moved beside grounds. P2 is mapped pin by pin, with slot 0's fan-out grouped by slot and the FPGA's clock at b30. Adds the radial wiring and what the backplane puts on each line. |
| 0.2 | 6 Dec 2026 | Slot 0 is keyed with type R connectors (Jeff may fit them). P2 row b at slots 1-7 gets a ground on every odd pin and 16 rear lines (RIO1-RIO16) on the even pins, with a 34-pin header behind each slot (new Section 6). Slot LEDs: an addressable RGB chain that the FPGA drives through slot 0's unused P1 b19 (new Section 7). Slot 0's P1 b21 and b23 and P2 c17 become spares. Old Sections 6 and 7 become 8 and 9. |
| 0.3 | 6 Dec 2026 | **Jeff's connectors** (new Section 9): Amphenol FCI 8609 parts, type C at slots 1-7 and on the cards, type R at slot 0 and on the CPU card. From FCI's drawings: 1.5 A per contact at 20 °C, solder tails and harpoons, the card footprint shared by both card parts, and pin 1's end. Slot 0's plug drawing is still missing (`Slot_TypeR.pdf` duplicates the card plug's), and the CPU card's socket is class 3. Open points become Section 10. |
| 0.4 | 6 Dec 2026 | **Slot 0's plug drawing** (C-8609-2004, from Jeff): the same footprint as the slot 1-7 sockets, 4.65 mm tails, and ELF as the lead-free suffix. Measured off the drawings, the type R pair puts the CPU card's edge within about 0.3 mm of where a type C pair puts the others'. |
| 0.5 | 6 Dec 2026 | **The oscillator is on the CPU card (Jeff).** Slot 0's P1 b23 carries it, as OSC, to the clock buffer's input ([CPUCard.md](CPUCard.md) 5), so slot 0's spares are now P1 b21 and P2 c17. |
| 0.6 | 6 Dec 2026 | **Eight reserved lines (Jeff):** P2's spares in rows a and c become RSVOUT1-RSVOUT4 (c21, c23, c25, c27; driven by the CPU card) and RSVIN1-RSVIN4 (c24, c28, a28, a29; read by it). They're bussed and wired to the CPU card's FPGA, but undefined, so cards leave them unconnected ([CPUCard.md](CPUCard.md) 2.4). P2 has no spares left. |
| 0.7 | 6 Dec 2026 | **The power controller's diode:** it pulls SYSRESET* through a Schottky diode onto PWR_RESET*, as V4's D15 does, so PWR_RESET* carries only its own resets. PWR_RESET* also gets a 10K pull-up to +5VSB (Sections 4 and 5). No pins change. |
| 0.8 | 6 Dec 2026 | **DMA (Jeff: a request per slot, on INTB*;** [Backplane.md](Backplane.md) 0.11). DGNT*, DTACK* and DBERR* replace RSVOUT1-RSVOUT3 at P2 c21, c23 and c25, leaving five reserved lines. A DMA card's INTB* is its bus request. The pins Plan A set aside for DMA change: c15 and c16 (BR*, BGACK*) become spares, and c17 (BG*) becomes RSVR, a reserved radial line, with slot 0's ends RSVR1-RSVR7 unconnected on the CPU card. The slot LEDs can show DMA. **Slot 0 has no ±12V (Jeff):** its P1 b3 and b30 become spares, off the 12 V rails. |
| 0.9 | 6 Dec 2026 | **RSVOUT4 becomes RSVOUT1 (Jeff),** the only reserved output left after DMA. It stays at P2 c27. |
| 0.10 | 6 Dec 2026 | **P1 b27 and b28 become plain spares (Jeff).** They were reserved for DSACK0* and DSACK1*, for Backplane.md 3.1's option B, which no planned card needs, and nothing on the CPU card could read them. They're now bussed traces connected to nothing (Sections 3 and 8), and P1's only candidates for more grounds (Section 10). |
