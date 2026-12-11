# Roscoe backplane bus: an exploration

**Version 0.15, 6 Dec 2026. This explores an idea.** Five choices are made, all by Jeff on 6 Dec 2026: main memory goes on cards (Section 3.4), there are eight slots, slot 0 included (question 2), the connectors are Amphenol FCI DIN 41612 parts, with type R at slot 0 ([BackplanePinout.md](BackplanePinout.md) 9), the clock oscillator is on the CPU card (Section 7), and cards can do DMA, asking for the bus on their INTB* lines and streaming their transfers (Section 6). Plan A's two 96-pin connectors are the working assumption (Jeff, 6 Dec 2026; Section 5). Everything else is still open. It sketches how Roscoe could become a backplane system, in the style of VME and the RC2014/RCBus. A CPU card would hold the 68030, the 68882 and the FPGA, and memory and I/O would live on cards. It gives options for each design choice, a recommended baseline and pin budgets. [BackplanePinout.md](BackplanePinout.md) maps Plan A's pins, [BackplaneTiming.md](BackplaneTiming.md) models the timing of the memory cards and of DMA, and [CPUCard.md](CPUCard.md) works out the CPU card's FPGA pins.

## 1 The baseline in brief

1. **Mechanics:** a passive backplane with a 96-pin DIN 41612 connector, P1, at every slot.
   * Simple 8- and 16-bit cards are 3U Eurocards that use P1 alone.
   * The CPU card and 32-bit cards are 6U and add a second 96-pin connector, P2.
2. **Memory runs at fixed, programmed timing.** Main memory is on cards, so the fast path mustn't wait for a round trip through the buffers.
   * The CPU card drives the address, byte-lane enables, AS*, RD* and WR*. It ends a memory-window cycle itself after that window's programmed number of wait states.
   * A card that needs longer holds WAIT*: during a DRAM refresh, or on a page miss if it keeps pages open.
   * Cache-line fills can run as bursts (BURST*), with the card stepping the longword address itself. Each beat takes two clocks; SRAM can do one only if its hold is proven.
   * Modelled at 16 MHz with eight slots, SRAM takes 3 clocks and DRAM 5. That's as fast as V4's on-board SRAM, and one clock slower than its DRAM ([BackplaneTiming.md](BackplaneTiming.md)).
   * Two slower styles remain:
     * **ACK* windows,** which the card ends itself, for unknown latency;
     * **I/O windows,** whose strobes the CPU card times, and which WAIT* can stretch.
3. **The port width belongs to the window, not the cycle.** The FPGA holds a window register for each slot (base, size, 8/16/32-bit, timing), and answers the 68030's dynamic bus sizing itself. Cards never see SIZ0/SIZ1 or DSACK.
4. **Selects and interrupts are per slot.** The CPU card sends each slot its own select, SEL*, and takes two interrupt requests from each, INTA* and INTB*. These lines run radially from slot 0 and arrive on each slot's P1, so a 3U card has them too. The FPGA's interrupt controller gives each request a programmable level and vector, so cards need no vector logic and no jumpers. A DMA card's INTB* is its bus request instead (item 8).
5. **Power:** an ATX supply plugs into the backplane, which also carries the power controller (today's U65). Every card slot gets +5 V, +3.3 V, +12 V and -12 V. The CPU card needs only the first two, so slot 0 keeps its 12 V pins as spares.
6. **The clock is radial.** One fanout buffer on the backplane drives the 68030, the FPGA and every slot, each on its own matched trace. All of them stay within ±0.5 ns of each other, so memory cards can count clock edges in step with the CPU card.
7. **Each slot has a status LED.** The FPGA drives a chain of RGB LEDs, one per slot, showing accesses, interrupts and bus errors, so no card needs LED logic ([BackplanePinout.md](BackplanePinout.md) 7).
8. **DMA:** a 6U card can take the bus and move data to and from memory itself (Jeff, 6 Dec 2026). It asks on its INTB* line, and the FPGA grants it the bus with its SEL* and a bussed DGNT*. The CPU card still runs each transfer, and ends it with DTACK* (Section 6). A card can stream its transfers, keeping AS* low from one to the next, and they then match the 68030's own cycles at 16 and 20 MHz ([BackplaneTiming.md](BackplaneTiming.md) 10).

Sections 3 and 5 give the alternatives to each of these.

## 2 What to borrow

**From VME:**
* **The DIN 41612 P1/P2 split.** A 3U card with P1 alone gets a 16-bit data path and a 24-bit address. A 6U card adds P2 for the full 32 bits.
* **An asynchronous handshake** (DTACK*), with a bus-error line.
* **Geographic addressing** (VME64x): each slot's backplane straps a slot number.
* **What not to copy:**
  * the daisy-chained interrupt acknowledge, where every interrupter supplies its own vector;
  * the bus-grant chain that needs jumpers on empty slots.

  Both are flexible, but complex for every card.

**From RCBus** (specification v1.0, 17 Mar 2023):
* **A passive bus** at 5 V levels, with 74HCT/AHCT parts on the cards. It's said to run unterminated with over 15 modules at 8 MHz.
* **Read and write strobes:** RD* and WR*, rather than R/W plus a data strobe.
* **Cycle types decoded on the CPU module** (nMREQ, nIORQ), and an I/O window that peripherals decode with only a few address bits.
* **Other ideas:** WAIT* to stretch a cycle, "profiles" (40- and 80-pin subsets of one bus), slot spacing of 0.6-0.8", USER lines the backplane can wire straight or as a daisy chain, and an extra power connector for hungry modules.

**From Roscoe's own expansion connector** ([TheoryOfOperations.md](TheoryOfOperations.md) 13, [NextPCB.md](NextPCB.md) 8):
* **An acknowledge beats a wait request.** nEXP_DEV_WAIT could never stretch a cycle, because it arrived too late; CS1's nEXP_ACK works.
* **Only the CPU side should steer the data bus.** Cards drove the expansion data buffers' direction (nEXP_DATA_EN), and slow release made them fight the next cycle.
* **Selects should cover only the card's own window.** V3's region selects covered whole 256 MB regions, on-board devices included, so every card had to decode A27-A24 itself.
* **Byte-lane decoding belongs in one place.** 32-bit cards had to work out their byte lanes from SIZ0/SIZ1 and A1/A0.
* **The 68030's lane rules stay:** an 8-bit port on D31-D24, a 16-bit port on D31-D16.

## 3 The key choices

### 3.1 Port width and how a cycle ends

| Option | How it works | For | Against |
|---|---|---|---|
| **A. Width per window; the FPGA ends the cycle (recommended)** | The FPGA keeps each slot window's width (8/16/32) and timing. **Memory windows** end after their programmed wait states, unless the card holds WAIT*. **I/O windows** run timed strobes. **ACK* windows,** for cards with unknown latency, end when the card pulls ACK* low. The FPGA answers the 68030 with the matching DSACK, or with STERM for synchronous and burst cycles. | No round trip in the fast path, which matters now that memory is on cards. Cards stay simple: a WAIT* or an ACK* at most. Any slot can hold any width. The FPGA also makes the byte-lane enables. It extends what V4 does now, per slot instead of per region. | A card can't change width cycle by cycle. A card that needs two widths, such as video memory and its registers, uses two windows. |
| B. Cards drive DSACK0*/DSACK1* | The 68030's own scheme: each card answers with its port size, and the FPGA re-times it. | Purely native; the width can change per cycle. | Every card must know the 68030's sizing and lane rules, and decode SIZ0/SIZ1 and A1/A0. Two lines instead of one. |
| C. Fixed regions by width | As V3: a whole address region is 8-bit, another 16-bit, another 32-bit. | The least logic anywhere. | Rigid: a card's width decides its address. |

A. and B. could live together, with two bus pins for B's DSACK lines. Nothing planned needs B, so the bus no longer reserves them (Jeff, 6 Dec 2026): P1 b27-b28, which held them, are plain spares.

### 3.2 Device selects

| Option | How it works | For | Against |
|---|---|---|---|
| **A. A select per slot from programmable windows (recommended)** | The FPGA compares each address with every slot's window registers and asserts that slot's SEL*. A card decodes only the offset inside its window. | No jumpers and no address comparators. No card can respond to the wrong address. Windows can be moved in software. | One radial line per slot, all leaving slot 0 (Plan A's P2). |
| B. Slot numbers and fixed windows | Each slot straps GA2-GA0 on the backplane. Slot n owns a fixed window, for example 16 MB at 0x3n00_0000, and the card compares a few address bits with GA. Close to NuBus. | No radial lines. Works with a single connector (Plan B). | Window size and place are fixed by the slot. A big memory card needs its own decoding. |
| C. Cycle-type strobes only (RCBus style) | The FPGA asserts IORQ* or MEMRQ* by region, and cards decode the rest, set by jumpers or DIP switches. | Familiar from RC2014. | Jumpers, conflicts, and the V3 problem of decoding whole regions. |
| D. Full decoding on cards (VME style) | Cards compare the whole address with switches or a register. | The most flexible. | Logic and switches on every card. |

Use the geographic pins (GA2-GA0) in A too: they cost three pins and let a card know its slot. And with SEL*, a config strobe CFG* opens each card's small ID area. Boot firmware can then find out what's in each slot and set the windows itself, the way PCI's IDSEL or the Amiga's autoconfig do. Until it has, each slot's I/O window defaults to 16 MB at 0x3n00_0000, so a simple card works with no setup.

### 3.3 Interrupts

| Option | How it works | For | Against |
|---|---|---|---|
| **A. Two lines per slot, radial (recommended)** | Each slot has INTA* and INTB*, open-drain, wired to the FPGA. Each input gets a mask bit, a level (1-7) and a vector in FPGA registers. | Cards just pull a line low: no vector logic, no jumpers. The interrupt identifies the slot, so software goes straight to the right handler. Extends V4's intctrl.v. | 14 inputs to the FPGA for 7 slots, all through slot 0 (Plan A). A card with more sources shares its two lines and has a status register. |
| B. A pool of bussed lines that cards choose (V3/V4 style) | For example four IRQ lines bussed to every slot, each picked on a card by jumper or register. | No radial wiring. Works with one connector. | Jumpers. A shared line doesn't say which slot interrupted, so software polls. |
| C. Cards supply vectors (VME style) | Seven level lines; on acknowledge, an interrupt-acknowledge daisy chain lets the requesting card put its vector on the bus. | Unlimited sources and full flexibility. | Acknowledge logic on every interrupting card, a daisy chain with jumpers on empty slots, and FC2-FC0 on the bus. |

Keep level 7 for a front-panel or debugger NMI on the CPU card.

A DMA card uses its INTB* as its bus request instead, once software sets its slot's DMA bit, and keeps INTA* for its interrupts (Section 6).

### 3.4 Where main memory lives: on cards

**Decided (Jeff, 6 Dec 2026):** main memory goes on cards, for full modularity. That makes memory speed the bus's main job, and shapes three choices:
* **No round trip in the fast path.** Suppose the FPGA waited for a card's ACK* before answering the 68030. Every memory cycle would pay for the trip out through two sets of buffers and back, plus a clock to register ACK*: about 2-3 wait states at 16 MHz. Instead, a memory window ends after a fixed, programmed number of wait states that the FPGA counts itself. The card only has to get its data onto the bus in time, and holds WAIT* when it can't (a DRAM refresh, a page miss).
* **Bursts.** The 68030 fills a cache line 16 bytes at a time when the memory allows bursts.
  * In a burst the FPGA asserts BURST*. The card steps its own copy of A3-A2 in the 68030's wrap-around order, and the bus keeps the first address.
  * The card's own counter saves a trip across the bus: beats stepped by the FPGA could never run at one clock.
  * The card delivers one longword per programmed beat: two clocks, or one for SRAM if its hold is proven.
  * The 68030 sees a synchronous burst, ended with STERM, which the FPGA drives.
* **A radial clock.** Fixed timing and bursts count BCLK edges on both sides of the bus, so each slot gets its own matched clock trace (Section 7).

**Modelled timing,** in clocks ([BackplaneTiming.md](BackplaneTiming.md)). The model assumes eight slots, LVT drivers and worst-case data-sheet figures. It hasn't been measured.

| Access | V4 board today, 16 MHz | Card, 16 MHz | Card, 20 MHz | Card, 25 MHz |
|---|---|---|---|---|
| SRAM read | 3 (0 wait states) | 3 | 3 | 4 |
| SRAM write | 3 | 3 | 3 | 3 |
| SRAM cache-line burst | not used yet | 3-2-2-2 (3-1-1-1 if its hold is proven) | 3-2-2-2 (the same) | 4-2-2-2 |
| DRAM read | 4 (1 wait state) | 5 | 6 | 6 |
| DRAM write | 4 | 4 | 5 | 6 |
| DRAM cache-line burst (EDO) | not used | 5-2-2-2 | 6-2-2-2 | 6-2-2-2 |
| An ACK* window, shortest | - | 4 | 5 | 5 |

* **Refresh stalls.** DRAM adds them, through WAIT*.
* **No 2-clock cycles.** SEL* reaches a card 18-21 ns after R1, which is later than the data for a 2-clock cycle would be due back.
* **Above 16 MHz, only 32-bit windows can take 3 clocks.** The 68030's AS* reaches the FPGA after R1 there, too late for a 3-clock cycle's DSACK. So the FPGA ends a 3-clock window with STERM, which means a 32-bit port. An 8- or 16-bit window takes 4 clocks or more ([BackplaneTiming.md](BackplaneTiming.md) 4).
* **Little gain above 20 MHz.** An SRAM read takes 188, 150 and 160 ns at 16, 20 and 25 MHz, and a DRAM read 313, 300 and 240 ns.

**Booting before memory is set up.** The CPU card starts from its flash with no RAM. It gets RAM only once firmware has read the cards' ID areas and set their windows. Either of these makes that easier:
* **default memory windows** for each slot, like the default I/O windows;
* **a small RAM inside the FPGA** on the CPU card for the stack and vectors. The XC7A35T has 1.8 Mb (225 KB) of block RAM.

## 4 The signal set

The signal set of the baseline. "Radial" means one line per slot, wired to slot 0; the others are bussed.

| Group | Signals | Count | Driven by | Type | Notes |
|---|---|---|---|---|---|
| Data, upper half | D31-D16 | 16 | either | three-state | 8-bit ports use D31-D24, and 16-bit D31-D16 (68030 rules) |
| Data, lower half | D15-D0 | 16 | either | three-state | 32-bit cards only (P2) |
| Address, low | A23-A0 | 24 | CPU card, or a DMA card | three-state | 16 MB per window on a P1-only card |
| Address, high | A31-A24 | 8 | CPU card, or a DMA card | three-state | P2: big memory windows, and DMA cards' addresses |
| Lane enables | BE0*-BE3* | 4 | CPU card, or a DMA card | three-state | BE0* = D31-D24 ... BE3* = D7-D0, made by the FPGA from SIZ, A1-A0 and the window's width. A DMA card drives its own. BE2*/BE3* are on P2. |
| Cycle | AS*, IORQ*, R/W, RD*, WR* | 5 | CPU card; a DMA card drives AS* and R/W | three-state | AS*: a bus cycle is in progress. A streaming DMA card holds it low across its transfers, so targets go by SEL* (Section 6). IORQ*: it's an I/O-window cycle. |
| Response | ACK*, WAIT*, BERR* | 3 | cards | ACK*, WAIT*: three-state. BERR*: open-drain. | WAIT* stretches a memory or I/O cycle, ACK* ends an ACK*-window cycle, BERR* reports an error. Only the selected card drives ACK* and WAIT*, high as well as low, and a weak pull-up holds them high between cycles. |
| Burst | BURST* | 1 | CPU card | three-state | P2. A cache-line burst: the card steps its own A3-A2 each beat (the bus keeps the first address), and keeps its row open. |
| Slot | SEL*, INTA*, INTB* | 3 per slot | SEL*: CPU card; INT: card | radial | A DMA card's INTB* is its bus request (Section 6). |
| Slot identity | GA2-GA0 | 3 | backplane straps | static | |
| Config | CFG* | 1 | CPU card | three-state | With SEL*, reads the card's ID area instead of its windows |
| System | SYSRESET*, BCLK | 2 | power controller and CPU card; the clock from the backplane's buffer | open-drain; clock | BCLK is the CPU clock, radial to each slot from the buffer that also clocks the 68030. Memory cards use it to count wait states and beats, and to time their write strobes. |
| DMA | DGNT*, DTACK*, DBERR* | 3 | CPU card | three-state | P2. DGNT* with a slot's SEL* grants that slot the bus. DTACK* ends a DMA card's transfer, and DBERR* ends it with an error (Section 6). |
| Reserved for later | LOCK*; a radial line per slot (P2 c17) | 1, and 1 per slot | LOCK*: CPU card | | LOCK* is the 68030's RMC*. The radial line is unconnected for now ([BackplanePinout.md](BackplanePinout.md) 4). STERM, CBREQ and CBACK stay on the CPU card: the FPGA makes them from the window's timing. |
| Reserved, undefined | RSVOUT1, RSVIN1-RSVIN4 | 5 | RSVOUT1: CPU card. RSVIN: cards. | not yet defined | P2. Wired to the CPU card's FPGA, but undefined, so cards leave them unconnected. Spare capacity in case the bus needs another core signal (Jeff, 6 Dec 2026; [BackplanePinout.md](BackplanePinout.md) 4). Three more became DMA's lines. |
| Power | +5V, +3.3V, +12V, -12V, GND | | backplane | | Section 8 |

**Left off the bus:**
* **FC2-FC0:** interrupt acknowledge and protection stay inside the CPU card.
* **SIZ0/SIZ1:** replaced by the byte-lane enables.
* **DS*:** replaced by RD* and WR*.
* **HALT* and CIIN*:** each window has a cacheable bit in the FPGA instead.

## 5 Connectors and pin budgets

### 5.1 The plans compared

| | Plan A: P1 + P2 (recommended) | Plan B: one 96-pin P1 only | Plan C: full 32-bit P1 + a small P2 |
|---|---|---|---|
| P1 carries | D31-D16, A23-A0, control, slot lines, power | D31-D0, A23-A0, control, power | D31-D0, A31-A0, control, power |
| Second connector | 96 pins: D15-D0, A31-A24, reserved lines, power. At slot 0 its row b carries the radial fan-out. | none | 48 pins (DIN 41612 half-size, 3 x 16): slot lines, more power, and at slot 0 the fan-out |
| Card sizes | 3U for 8/16-bit cards; 6U for 32-bit cards and the CPU card | all 3U | every card needs about a 130 mm edge (6U or a custom size) |
| Selects, interrupts | per slot, radial (3.2 A, 3.3 A) | slot numbers and fixed windows; bussed IRQ lines (3.2 B, 3.3 B) | per slot, radial |
| Grounds on P1 | 21 for 61 signal pins (1 to 3) | about 9 for 78 (1 to 9, like VME's P1) | about 9 for 80 |
| Room to grow | large: P2's five reserved lines and two spares, P1's two spares, and 16 rear lines per slot | none | some |
| Cost | the cheapest simple cards; P2 only where needed | the cheapest overall | two connectors on every card |

Plan A matches the 68030 itself. Its 8- and 16-bit ports already sit on D31-D16, so a P1 with D31-D16 serves every 8- and 16-bit device, and only 32-bit cards need P2.

The backplane can have P2 footprints at every slot and fit connectors only at slot 0 and the slots meant for 32-bit cards.

### 5.2 Plan A's P1 (every slot)

[BackplanePinout.md](BackplanePinout.md) 3 maps every pin. In brief:
* **Rows:** row a holds D31-D16, BE0*, BE1* and A23-A21, row c A20-A0, and row b the control and slot lines.
* **Power and grounds:** power at both ends of every row, and a ground at every fourth pin, lined up across the rows.
* **The slot lines** sit at the same pins in every slot: SEL* at b19, INTA* at b21, INTB* at b23, BCLK at b6 and GA2-GA0 at b26-b24. BCLK has grounds on all four sides.
* **The count:** 59 signals, 2 spares (b27-b28, connected to nothing), 21 grounds, 6 x +5V, 6 x +3.3V, +12V and -12V. Slot 0 leaves +12V and -12V off, as spares.

### 5.3 Plan A's P2 (slot 0 and 32-bit slots)

[BackplanePinout.md](BackplanePinout.md) 4 maps every pin. In brief:
* **Row a (bussed):** D15-D0, BE2*, BE3* and BURST*, laid out like P1's row a, and two of the reserved lines.
* **Row c (bussed):** A31-A24; DMA's DGNT*, DTACK* and DBERR*; LOCK* (reserved); two spares and a reserved radial line, where Plan A had set aside BR*, BGACK* and a radial BG*; optional I2C (SCL, SDA); +5VSB; the other three reserved lines.
* **The reserved lines:** P2's eight spares became lines wired to the CPU card's FPGA. Three now carry DMA. The other five (RSVOUT1 and RSVIN1-RSVIN4) are still undefined: spare capacity in case the bus needs another core signal (Section 4).
* **Row b at slot 0:** the fan-out, grouped by slot. It carries SEL*, INTA*, INTB* and the reserved radial line for each of slots 1-7 (28 lines), the FPGA's clock (FCLK), and the power controller's PWR_REQ and PWR_RESET*.
* **Row b at slots 1-7:** a ground on every odd pin, and 16 rear lines (RIO1-RIO16) on the even pins, wired to a header behind the slot. This relies on slot 0's type R connectors, which no ordinary card fits.

The fan-out on slot 0's row b sets the limit at 8 slots, slot 0 included, each with SEL*, INTA*, INTB* and a reserved radial line. Jeff has chosen all eight (question 2).

## 6 Cycle rules (a sketch)

**Memory window: fixed timing (the fast path).**
1. **The CPU card starts the cycle.** It drives A31-A0, BE*, R/W and, for a write, the data, with IORQ* high. It then asserts AS*, the slot's SEL*, and RD* or WR*.
2. **The FPGA counts.** It answers the 68030 after the window's programmed wait states: with DSACK for an ordinary cycle, or STERM for a synchronous one. Above 16 MHz a 3-clock window always ends with STERM (3.4).
3. **The card keeps up, or holds WAIT*.** The card must have read data on the bus by the clock that the window's wait states imply.
   * If it can't (a refresh in progress, a page miss), it drives WAIT* low before the FPGA's sampling edge, two clocks before the window would end.
   * Only windows of 4 clocks or more (5 at 20-25 MHz) can be stretched that way.
   * The FPGA then waits a clock at a time until WAIT* goes high.
4. **The end:** as for every cycle, the FPGA negates RD*, WR*, SEL* and AS*, and the card releases the data bus.

**Writes:** a memory card times its own write pulse from BCLK. The pulse runs from the edge where the card registers SEL* to the edge where the 68030 ends the cycle. WR* only marks the cycle as a write: it reaches the slots anywhere in a 31-35 ns spread, more than a write window.

**Burst (a cache-line fill in a burst-capable memory window).**
* **The start:** when the 68030 asks for a burst (CBREQ) and the window allows them, the FPGA asserts BURST* along with the first cycle.
* **Each beat:** the card moves its own A3-A2 to the next longword in the 68030's wrap-around order, every programmed number of clocks, and puts that longword on the bus. A beat takes two clocks, or one for SRAM if its hold is proven. The FPGA counts the same beats.
* **The 68030's side:** it sees a synchronous burst, which the FPGA ends beat by beat with STERM, and CBACK.
* **Stretching:** WAIT* still stretches any beat.

**ACK* window: the card acknowledges.**
1. **The CPU card starts the cycle.** It drives A31-A0, BE*, R/W and, for a write, the data, with IORQ* high. It then asserts AS*, the slot's SEL*, and RD* or WR*.
2. **The card answers.** It asserts ACK* once its read data is on the bus, or once it has taken the write data.
3. **The FPGA ends the cycle.** It registers ACK* on the next BCLK edge, answers the 68030 with the window's DSACK, and negates RD*, WR*, SEL* and AS*.
4. **The card lets go.** When its SEL* rises, it drives ACK* high, then releases it and the data bus.
5. **Nobody answers:** if ACK* never comes, the FPGA's bus timeout ends the cycle with a bus error, as V4 does (240 clocks, 15 us at 16 MHz).

**I/O window: the CPU card times the cycle.**
* The start is the same, but with IORQ* low.
* **The strobe:** the FPGA asserts RD* or WR* after a programmed setup time, holds it for a programmed width, then ends the cycle. ACK* isn't used.
* **Stretching:** a card holds WAIT* low to stretch the strobe. The FPGA samples it from a programmed point, as V4 handles IDE's IORDY.
* **Defaults:** every window starts at slow, safe timings, which boot firmware can tighten card by card. This is today's device sequencer in busctrl.v, made programmable per window.

**Config cycle:** CFG* low with one slot's SEL* reads that card's ID area. It's an 8-bit, slow I/O cycle. The area could hold the card's type and revision, and the windows it wants: size, width and timing class.

**Data-bus ownership** (the V3 lesson):
* **The CPU card** enables its backplane data buffers only during its own bus cycles, with the direction from R/W. It turns them off as AS* rises, as V4's FPGA already does for U_DATA.
* **A card** drives D only while its SEL* and RD* are both low. It stops within about 16 ns of either rising (its CPLD, then its transceiver's disable time), which the next cycle allows ([BackplaneTiming.md](BackplaneTiming.md) 7).
* **A DMA card** drives D only for its own write transfers. It stops at the edge where it takes a write's DTACK*, unless another write follows at once (below).

**DMA: a card takes the bus** (Jeff, 6 Dec 2026). A 6U card can move data to and from memory itself. The FPGA arbitrates, and still runs every cycle. [CPUCard.md](CPUCard.md) 2.7 has the CPU card's side.
1. **Asking.** The card pulls its INTB* low and holds it there.
   * INTB* is a bus request only in slots whose DMA bit software has set, after reading the card's ID area. After a reset, every INTB* is an interrupt.
   * A DMA card keeps INTA* for its interrupts.
2. **The 68030 lets go.** Between cycles, the FPGA picks one asking slot, taking them in turn.
   * It asserts the 68030's BGACK*, then waits until the 68030's AS* is high on two consecutive rising clock edges. That's the 68030's single-wire arbitration (MC68030UM 7.7.4).
   * It then turns the CPU card's address and control buffers around, so that they listen to the bus.
3. **The grant.** The FPGA asserts DGNT* and the slot's SEL* together, for two clocks.
   * The card samples both low on a BCLK rising edge, and drives the bus from the next one.
   * DGNT* is never low during a cycle, so a target can't take its SEL* for a grant. A DMA card ignores its SEL* as a select while DGNT* is low.
4. **Each transfer.** The card drives A31-A0, BE0*-BE3* and R/W, then AS* a clock later, and for a write the data. The CPU card still runs the cycle:
   * The FPGA takes AS* into a single flop, and starts the transfer at the edge where that flop first shows AS* low. The card's lines reach the FPGA 5-37 ns after its clock edge, so that edge isn't fixed, and AS*'s clock of delay makes sure the address is there first.
   * The FPGA decodes the card's address as it would the 68030's. It drives the target's SEL* and RD* or WR*, and times the cycle by the window's rules: wait states and WAIT*, ACK*, or I/O strobes.
   * It ends the transfer with DTACK*, which works like the 68030's STERM. The FPGA asserts it for one clock, timed so that read data is valid at the edge where the card samples it. The card samples DTACK* low on a BCLK rising edge, and takes read data on that same edge. The FPGA negates SEL*, RD* and WR* there.
   * **Streaming** (Jeff, 6 Dec 2026). On that edge, a card with its next transfer ready keeps AS* low, and drives that transfer's address, BE0*-BE3* and R/W. The FPGA starts it a clock later, or two at 25 MHz. That saves a clock per transfer, so streamed transfers match the 68030's own cycles at 16 and 20 MHz.
   * **Otherwise the card negates AS* on that edge,** as it must after its last transfer and after DBERR*. Its next transfer is then a plain one, which starts as its first did: the address, then AS* a clock later.
   * **The FPGA's rule covers both.** After a transfer ends, it ignores AS* for a clock, or two at 25 MHz, then starts the next transfer at the first edge at which the start flop shows AS* low. A streamed transfer's AS* doesn't change, so only a run's first transfer meets the start flop's race.
   * **Write data** goes out with its address or a clock after it. When a read has just ended, it waits a clock after DTACK*, for the target's drivers to turn off.
   * DBERR* instead of DTACK* ends the transfer with an error. The FPGA answers it for any address but a 32-bit slot window (the CPU card's registers and flash, 8- and 16-bit windows, empty space), for a target's BERR*, and at its bus timeout.
   * Transfers are longword-aligned: A1-A0 low, with BE0*-BE3* marking the bytes.
   * A target sees an ordinary cycle, framed by its SEL* and RD* or WR*, and needs nothing new. It mustn't rely on AS*, which stays low through a stream. Between streamed transfers its SEL* is high at one BCLK edge or more, as between the 68030's own back-to-back cycles.
5. **Giving the bus back.** After its last transfer, the card turns its drivers off, and then releases INTB*.
   * The FPGA turns its buffers back and releases BGACK*, and the 68030 carries on.
   * The 68030 then keeps the bus for a programmed number of clocks before the next grant.
   * A card waits at least two clocks before asking again.

**DMA rules:**
* **DMA cards are 6U.** DGNT*, DTACK*, DBERR*, A31-A24, D15-D0, BE2* and BE3* are all on P2.
* **Each turn has limits.** While a card holds the bus, the 68030 can't fetch from memory or take an interrupt.
  * So a card gives the bus back after at most 64 transfers (to be settled), and mustn't sit idle for more than 16 clocks: from the grant to its first transfer, or between transfers.
  * The FPGA counts both. A card past either limit gets DBERR*, and that transfer isn't started.
* **DBERR* ends the turn.** The card must turn its drivers off within two clocks and release INTB*.
  * The FPGA takes the bus back then either way. It clears the slot's DMA bit and interrupts the CPU.
  * A card that kept driving would fight the CPU card's buffers, so a DMA card must get this right.
* **No writes to locks.** Single-wire arbitration takes the bus even in the middle of a TAS, CAS or CAS2, whose read and write are meant to be indivisible. The 68030's manual leaves it to the other master not to change the memory such a sequence uses (page 7-102).
  * So a DMA card must never write a location that software uses as a lock.
  * The 68030's BR*/BG* handshake would wait these sequences out, but needs at least one more FPGA pin than the CPU card has.
* **Caches.** The 68030 doesn't watch other masters' writes.
  * After DMA into memory, software clears the data cache (CACR's CD bit, and CI too for code) before reading what was written. Or it keeps DMA buffers in pages the MMU marks cache-inhibited.
  * DMA reads need nothing: the data cache writes through, so memory is always current.
* **Single transfers only** in the first version: BURST* stays high. Streaming isn't a burst: each transfer is a single cycle with its own address, so a stream can move between windows and cards.
* **Timing** ([BackplaneTiming.md](BackplaneTiming.md) 10):
  * A streamed transfer matches the 68030's own cycle at 16 and 20 MHz. At 25 MHz, streamed SRAM writes and DRAM reads take a clock more. A plain transfer takes a clock more than a streamed one.
  * At 16 MHz, streamed SRAM transfers take 3 clocks, DRAM reads 4 and DRAM writes 4 (plain: 4, 5 and 5).
  * Each turn costs 15 clocks besides its transfers: the first address goes out 8 clocks after INTB* falls, and the 68030 is back 7 clocks after the last transfer.
  * A turn of 64 streamed SRAM transfers moves 19.7 MB/s at 16 MHz, and keeps the 68030 off its bus for 13 us (plain: 15.1 MB/s, 17 us).

## 7 Electrical

* **Levels:** 5 V TTL (VIH 2.0 V, VIL 0.8 V). Receivers can be any TTL-level part: 5 V AHCT, HCT or ABT, or 3.3 V parts with 5 V-tolerant inputs.
* **Drivers:** the CPU card, memory cards and DMA cards drive the bussed lines with LVT- or ABT-class parts, which guarantee −32/+64 mA.
  * LVC is 9 ns slower per crossing at eight slots.
  * AHCT can't be bounded from its data sheet.
  * Either is fine on an I/O card whose windows are timed to suit it.
* **Loading:** one load per line per card, with the buffers right at the connector. A DRAM card's address muxes can be that load.
* **Series resistors:** only on the radial lines (SEL*, BCLK, INTx*), which are point to point. On a bussed line, a driver in mid-bus sees about 11 ohm, the two halves of the loaded line. A 22-33 ohm resistor would cut its first step to well under half the swing.
* **Termination:** the bussed lines are terminated at both ends of the backplane, with RC or Thevenin terminations as VME uses. An IBIS simulation of the layout sets the values.
* **Open-drain lines** (BERR*, SYSRESET*, INTx*): 1K pull-ups on the backplane.
  * ACK* and WAIT* are no longer open-drain: a 1K pull-up would take 59 ns to release them at eight slots.
  * Instead the selected card drives them both ways, and a weak pull-up holds them high between cycles.
* **BCLK:** radial, from one 1:10 fanout buffer with no PLL (TI CDCLVC1110, 50 ps output skew).
  * **Its outputs:** the 68030 and the FPGA at slot 0 (P1 b6 and P2 b30), and one matched-length trace to each other slot, each with its own series resistor.
  * **Grounding:** each slot's BCLK pin, P1 b6, has grounds on all four sides (b5, b7, a6 and c6).
  * **On a card:** BCLK goes straight to the CPLD's global clock pin. A card's own clock buffer would add its delay to the skew.
  * **The budget:** ±0.5 ns at every slot against the 68030. ±1 ns still holds every 25 MHz result, and 16-20 MHz tolerate ±2.5 ns ([BackplaneTiming.md](BackplaneTiming.md) 9).
  * **The oscillator** is on the CPU card (Jeff, 6 Dec 2026), in a socket, so a speed change is a part swap. It reaches the buffer's input through slot 0's P1 b23 ([CPUCard.md](CPUCard.md) 5). At the top of the 68030's grade its duty cycle must be tighter than 45-55 %.
* **The backplane:** at least four layers, with whole ground and power planes. Eight slots at 0.8" (20.32 mm) pitch make it about 165 mm long. RCBus runs unterminated at 8 MHz; at 16-25 MHz, with memory on the bus, simulate the terminations before layout.

## 8 Power

* **The backplane holds the power entry:**
  * the ATX connector;
  * the power controller (today's U65 ATtiny), with the power button, its front-panel header and the LEDs. It talks to the CPU card over PWR_REQ and PWR_RESET*, on slot 0's P2 row b (b29 and b32).
    * It pulls SYSRESET* through a Schottky diode, as V4's D15 does, so PWR_RESET* carries only its own resets ([BackplanePinout.md](BackplanePinout.md) 4).
    * **The reset button and its header are on the CPU card** (Jeff, 6 Dec 2026; [CPUCard.md](CPUCard.md) 6), so the controller's reset-button input is left unused.
* **The rails at every slot:** +5V and +3.3V on six pins each on P1, and +12V and -12V on one each. P2 adds more +5V and +3.3V, and one +5VSB for any card that ever needs standby power.
  * **Slot 0 has no ±12V.** The CPU card uses only +5V and +3.3V (Jeff, 6 Dec 2026), so the backplane leaves slot 0's P1 b3 and b30 off the 12 V rails, as spares. Only the CPU card fits slot 0, so no other card can miss them.
* **Current:** the chosen contacts are rated 1.5 A each at 20 °C ([BackplanePinout.md](BackplanePinout.md) 9). Planning on 1 A each in a warm box, P1's six +5V pins give a 3U card about 6 A, and a 6U card's ten about 10 A, with the same on +3.3V. A card needing more adds its own power connector, as RCBus suggests.
* **The eFuse experiment** ([PowerSupply.md](PowerSupply.md)) would sit naturally on the backplane's power input and protect every card at once.

## 9 Today's Roscoe as cards

| Card | Size | Connectors | Windows | Notes |
|---|---|---|---|---|
| CPU / system controller, slot 0 | 6U | P1 + P2 | its own: registers, boot flash | 68030; 68882 with its '138 select; the Au FPGA (decode, slot windows, bus timeout, interrupt controller, bursts, config cycles, DMA arbitration); boot flash; clock; reset (IOCTRL's reset part) and the reset button. No main memory (3.4), but perhaps a small boot RAM in the FPGA's block RAM. [CPUCard.md](CPUCard.md) maps its FPGA pins: all 111 used. |
| Serial, RTC and front panel | 3U | P1 | 8-bit I/O | Two UARTs, the DS12887 (its multiplexed bus made from timed strobes on the card, or a small CPLD), and the LED and 7-segment latches |
| IDE | 3U | P1 | 16-bit I/O, WAIT* from IORDY | Two ports, with V4's byte order. INTA* and INTB* carry the two INTRQ lines. |
| SRAM, main memory | 6U (32-bit) | P1 + P2 | memory, fixed timing, bursts | Fast asynchronous SRAM, such as the riser's R1RP0416D-12: 3 clocks, bursts 3-2-2-2. Its CPLD decodes CE and OE from SEL*, times WE from BCLK and counts the burst. |
| DRAM, main memory | 6U | P1 + P2 | memory, fixed timing with WAIT*, bursts | Its own controller (dramctrl.v ported to a CPLD or small FPGA), counting BCLK. EDO SIMMs, with the address muxes fed straight from the bus and LVT drivers for CAS and the column LSBs, one per SIMM pair. A closed page: 5 clocks at 16 MHz, bursts 5-2-2-2. It refreshes on its own, holds WAIT* during a refresh, and keeps the row open through a burst. |
| VGA | 6U, or 3U at 16 bits | P1 (+ P2) | memory (frame buffer) and I/O (registers) | INTA* for vertical blank |

**What changes in the FPGA, starting from V4's HDL:**
* **busctrl.v:**
  * Its fixed regions become slot window registers.
  * DSACK follows each window's width.
  * The device sequencer becomes the programmable I/O-window timing.
* **intctrl.v** takes 14 slot inputs and its own timers, each with a programmable level and vector.
* **New:** config cycles, the default windows, the slot LEDs' driver, and burst sequencing for each burst-capable window: BURST*, STERM and CBACK (V4's SRAM burst plan, made general). The cards step the beat address themselves.
* **New for DMA:** the arbiter, with a DMA bit for each slot and the limits on each turn; BGACK* and BUS_DIR; and DTACK* and DBERR* in the cycle logic (Section 6).
* **Moves off the CPU card:** dramctrl.v, to the DRAM card.

## 10 Questions to settle next

1. **Bursts in the first version?** They need the FPGA's burst sequencing and burst-aware memory cards. In exchange, a DRAM line fill takes 11 clocks instead of 20 at 16 MHz, and an SRAM one 9 instead of 12 (3.4).
2. **How many slots?** Decided: eight, slot 0 included (Jeff, 6 Dec 2026). That's as many as Plan A's fan-out allows.
3. **Mechanics:** standard 3U/6U Eurocards in a subrack, or a custom card size? This also decides where the slot LEDs go, and whether cards put their connectors on their front panels or on the rear headers. A 6U card's two connectors can take 180 N to push in, so 6U cards will want injector handles ([BackplanePinout.md](BackplanePinout.md) 9).
4. **Bus masters:** decided: cards can do DMA (Jeff, 6 Dec 2026). Each slot's INTB* doubles as its request, the FPGA grants with the slot's SEL* and DGNT*, and cards can stream their transfers (Section 6). Still open:
   * how long a card may keep the bus, and how long the 68030 gets between turns. 64 transfers keep the 68030 off its bus for 13-17 us at 16 MHz;
   * DMA to 8- and 16-bit windows;
   * whether DMA that can write locks is worth a pin for the 68030's BR*/BG*.
5. **Configuration:** CFG* ID areas and automatic setup, or windows set by hand?
6. **Clock:** stay at 16 MHz, or plan for 20-25 MHz?
   * With eight slots, memory latency improves little above 20 MHz (3.4).
   * Above 16 MHz the CPU card needs the FPGA's MMCM. At 25 MHz the FPGA's clock must also be matched to the CPU's.
   * Above 16 MHz only 32-bit windows can take 3 clocks, ended with STERM (3.4).
   * 33 MHz wasn't modelled.
7. **The RTC and IDE:** timed by the CPU card's strobes, or by a small sequencer on each card?
8. **The DRAM card:** 72-pin SIMMs as today, or SDRAM with a small FPGA as its controller?
   * EDO SIMMs with a -10 CPLD make 5-2-2-2 at 16 MHz.
   * The CPLD's clocked steps set the pace, so a faster sequencer would gain about a clock.
9. **Boot RAM:** default memory windows for each slot, or a small RAM inside the CPU card's FPGA (3.4)?
10. **A timing model:** done in [BackplaneTiming.md](BackplaneTiming.md), which covers DMA since its 0.3. Before any layout, two things are still needed:
    * an IBIS simulation of the backplane's lines and terminations;
    * a measurement of the 1-clock burst hold, if 1-clock SRAM beats are wanted.

## Sources

* [BackplaneTiming.md](BackplaneTiming.md): the timing model, with its own sources for the parts and the clock buffer.
* [BackplanePinout.md](BackplanePinout.md): the pin map of P1 and P2.
* RCBus specification v1.0, 17 Mar 2023 (`rcbus-specification-v1.0-2023-03-17.pdf`). Its sections 3, 7, 8 and appendix E were used: the bus, the pin assignments, the signals and the Motorola mapping.
* VME (ANSI/VITA 1) and VME64x (ANSI/VITA 1.1), for the P1/P2 split, DTACK* and geographic addressing. These are from general knowledge; check details against the standards before copying any of them.
* Roscoe:
  * [TheoryOfOperations.md](TheoryOfOperations.md) 13: the V2/V3 expansion connector and its problems;
  * [NextPCB.md](NextPCB.md) 8: V4's slot;
  * [`fpga/hdl/busctrl.v`](../fpga/hdl/busctrl.v) and [`fpga/hdl/intctrl.v`](../fpga/hdl/intctrl.v): today's decode, acknowledge, timeout and interrupt controller;
  * [V3ToV4.md](V3ToV4.md): the current memory map and vectors.

## History

| Version | Date | Change |
|---|---|---|
| 0.1 | 6 Dec 2026 | First exploration: options, the baseline, pin budgets and a strawman P1. |
| 0.2 | 6 Dec 2026 | **Main memory goes on cards (Jeff).** Memory windows now run at fixed, programmed timing, with WAIT* for refresh and page misses. Cache-line bursts are added (BURST* on P2, the FPGA stepping A3-A2). BCLK becomes radial from a clock buffer on the backplane. The CPU card keeps no main memory, but may have a small boot RAM in the FPGA. New estimates in 3.4; new open questions on bursts, the DRAM card, boot RAM and a timing model. |
| 0.3 | 6 Dec 2026 | **The timing model** ([BackplaneTiming.md](BackplaneTiming.md)) replaces 3.4's estimates: SRAM 3 clocks, DRAM 5 at 16 MHz. Cards now step the burst address themselves, and memory cards time their write pulses from BCLK. The selected card drives ACK* and WAIT* both ways. Bussed lines get LVT/ABT drivers and end terminations, with series resistors only on radial lines. One clock buffer feeds the 68030, the FPGA and every slot, with a ±0.5 ns skew budget. Questions 1, 6, 8 and 10 updated. |
| 0.4 | 6 Dec 2026 | **Plan A is the working assumption (Jeff).** The pinout moves to [BackplanePinout.md](BackplanePinout.md), which maps P2 pin by pin for the first time. P1 keeps its rows, but BCLK moves to b6, with grounds on all four sides, and R/W, AS*, IORQ*, WR* and WAIT* move so that each strobe has a ground beside it. 5.2 and 5.3 now summarize the map, and Sections 1, 7 and 8 name the new pins. |
| 0.5 | 6 Dec 2026 | **Slot LEDs and rear lines** ([BackplanePinout.md](BackplanePinout.md) 0.2). Each slot gets an RGB status LED, driven by the FPGA through one chained line (new item 7 in Section 1). P2 row b at slots 1-7 now carries a ground on every odd pin and 16 rear lines on the even pins, which relies on type R connectors keying slot 0. Sections 5.1, 5.3 and 9 and question 3 updated. |
| 0.6 | 6 Dec 2026 | **Connectors chosen (Jeff):** Amphenol FCI 8609 DIN 41612 parts, with type R at slot 0 ([BackplanePinout.md](BackplanePinout.md) 0.3, Section 9). Section 8 now uses their rating, 1.5 A per contact at 20 °C, and question 3 notes a 6U card's insertion force. |
| 0.7 | 6 Dec 2026 | **Eight slots, 0-7 (Jeff)**, which settles question 2. Slot 0's plug drawing is now in [BackplanePinout.md](BackplanePinout.md) 0.4. |
| 0.8 | 6 Dec 2026 | **The oscillator moves to the CPU card (Jeff).** It feeds the backplane's clock buffer through slot 0's P1 b23 (Section 7; [BackplanePinout.md](BackplanePinout.md) 0.5). The new [CPUCard.md](CPUCard.md) maps the CPU card's FPGA pins, and Section 9 links it. |
| 0.9 | 6 Dec 2026 | **Eight reserved lines (Jeff):** P2's spares become RSVOUT1-RSVOUT4 and RSVIN1-RSVIN4, wired to the CPU card's FPGA but undefined ([BackplanePinout.md](BackplanePinout.md) 0.6, [CPUCard.md](CPUCard.md) 0.2). They're added to Section 4, 5.1 and 5.3. |
| 0.10 | 6 Dec 2026 | **The reset button and its header go on the CPU card (Jeff);** the power button stays on the backplane with the power controller ([CPUCard.md](CPUCard.md) 0.4). Section 8 also gives the controller a diode onto SYSRESET*, as V4's D15, and Section 9 counts 109 of 111 FPGA pins. |
| 0.11 | 6 Dec 2026 | **DMA (Jeff: a request per slot, on INTB*),** which settles question 4. A DMA card asks on its INTB*, and the FPGA grants it the bus with the slot's SEL* and a new bussed DGNT*, after taking the 68030 off its bus with BGACK* alone. The CPU card still runs each transfer, and ends it with DTACK* or DBERR*. Section 6 sketches the protocol and its rules: 6U cards only, limits on each turn, no writes to locks, and clearing the data cache after DMA writes. DGNT*, DTACK* and DBERR* take three of the reserved lines, so five remain; the pins Plan A set aside for BR*, BGACK* and BG* become two spares and a reserved radial line ([BackplanePinout.md](BackplanePinout.md) 0.8). The CPU card's FPGA now uses all 111 pins ([CPUCard.md](CPUCard.md) 0.5). Also: the CPU card needs no ±12V, so slot 0's 12 V pins become spares (Sections 1 and 8). |
| 0.12 | 6 Dec 2026 | **RSVOUT4 becomes RSVOUT1 (Jeff),** the only reserved output left after DMA (Section 4; [BackplanePinout.md](BackplanePinout.md) 0.9). Its pin, P2 c27, doesn't change. |
| 0.13 | 6 Dec 2026 | **P1 b27-b28 become plain spares (Jeff).** They were reserved for 3.1's option B, cards driving their own DSACK0*/DSACK1*, which no planned card needs ([BackplanePinout.md](BackplanePinout.md) 0.10). 3.1, 5.1 and 5.2 updated. |
| 0.14 | 6 Dec 2026 | **DMA's timing is modelled** ([BackplaneTiming.md](BackplaneTiming.md) 0.3, Section 10). A DMA card sends AS* a clock after its address, and the FPGA starts each transfer from a single flop on AS*. Streaming, where the card keeps AS* low and saves a clock per transfer, is proposed (Section 6 step 4, question 4). Section 6's timing bullet now has the figures, and item 8 in Section 1 a summary. **A correction from the model:** above 16 MHz the 68030's AS* reaches the FPGA after R1. So SEL* reaches a card 18-21 ns after R1 (not 13-21), a 3-clock window ends with STERM and must be 32-bit, and the 25 MHz SRAM read takes 4 clocks with four slots too (3.4, Section 6, question 6). WR*'s spread is 31-35 ns. |
| 0.15 | 6 Dec 2026 | **Streaming is part of the DMA protocol (Jeff).** On the edge where it takes DTACK*, a card with its next transfer ready keeps AS* low and drives the next address. Otherwise it negates AS*, as it must after its last transfer and after DBERR*. The FPGA's rule covers both (Section 6 step 4). Targets go by SEL*, never AS* (Section 4's table, Section 6), and streaming isn't a burst, so a stream can cross windows. Section 1 item 8, the DMA timing bullets and question 4 updated ([BackplaneTiming.md](BackplaneTiming.md) 0.4). |
