# Roscoe backplane: memory-card and DMA timing

**Version 0.4, 6 Dec 2026. Part of the backplane exploration ([Backplane.md](Backplane.md)).** This is a worst-case timing model of the memory-card cycles and of DMA transfers at 16, 20 and 25 MHz. It answers Backplane.md's question 10:
* it replaces Section 3.4's rough estimates;
* it sets the clock-skew budget for Section 7;
* it times Section 6's DMA transfers.

It's built the way V4's [`roscoe_timing.xdc`](../fpga/roscoe_timing.xdc) is: data-sheet maxima, with every buffer's delay taken at its real load. Nothing here has been measured.

## 1 Results

### 1.1 Clocks per cycle

Eight slots, LVT-class drivers on the bus, and the cards as Sections 5 and 6 describe them. The margin in brackets is the tightest check, in ns. A 3-clock cycle is zero wait states.

| Cycle | V4 board today, 16 MHz | Card, 16 MHz | Card, 20 MHz | Card, 25 MHz |
|---|---|---|---|---|
| SRAM read | 3 | 3 (+20.3) | 3 (+5.2) | 4 (+30.2; 3 misses by 9.8) |
| SRAM write | 3 | 3 (+4.8) | 3 (+4.8) | 3 (+1.8) |
| SRAM cache-line burst | not used yet | 3-2-2-2 | 3-2-2-2 | 4-2-2-2 |
| ... with 1-clock beats | | 3-1-1-1, only if a measurement proves the hold (5.3) | 3-1-1-1, with a 33 MHz-grade 68030 or a measurement | no (setup −5.4) |
| DRAM read | 4 | 5 (+31.9) | 6 (+13.8) | 6 (+1.3) |
| DRAM write | 4 | 4 | 5 | 6 |
| DRAM cache-line burst (EDO) | not used | 5-2-2-2 | 6-2-2-2 | 6-2-2-2 (beat hold +2.0, on assumed minimums) |
| ACK* window, shortest | - | 4 | 5 | 5 |

Above 16 MHz a 3-clock window ends with STERM, so only a 32-bit window can be that short (Section 4).

**With four slots** the bus is shorter, but no count changes. The 25 MHz SRAM read still misses 3 clocks, by 4.8 ns.

**In nanoseconds:**

| | 16 MHz | 20 MHz | 25 MHz |
|---|---|---|---|
| SRAM read | 188 | 150 | 160 |
| DRAM read | 313 | 300 | 240 |
| SRAM line fill (16 bytes), 2-clock beats | 563 | 450 | 400 |
| DRAM line fill, EDO burst | 688 | 600 | 480 |
| DRAM line fill as four single reads | 1250 | 1200 | 960 |

At eight slots the bus gains little above 20 MHz: the backplane's fixed delays take a bigger share of each clock.

**DMA transfers** (Section 10): the clocks from one of a DMA card's addresses to its next, back to back. A card streams when its next transfer is ready, keeping AS* low; otherwise the transfer is plain (Backplane.md 6). Eight slots:

| Plain / streaming / the 68030's own cycle | 16 MHz | 20 MHz | 25 MHz |
|---|---|---|---|
| SRAM read | 4 / 3 / 3 | 4 / 3 / 3 | 5 / 4 / 4 |
| SRAM write | 4 / 3 / 3 | 4 / 3 / 3 | 5 / 4 / 3 |
| DRAM read | 5 / 4 / 5 | 7 / 6 / 6 | 8 / 7 / 6 |
| DRAM write | 5 / 4 / 4 | 6 / 5 / 5 | 7 / 6 / 6 |
| A turn of 64 SRAM transfers, MB/s: plain / streaming | 15.1 / 19.7 | 18.9 / 24.6 | 19.1 / 23.5 |

With four slots, 25 MHz takes 20 MHz's counts. 16 and 20 MHz don't change.

### 1.2 What the design needs

1. **Three clocks is the floor.** The FPGA registers a slot's SEL* at R1, as V4 registers its selects, because the address reaches it only around F0. It also gates SEL* with AS* (item 11). SEL* then reaches a card 18-21 ns after R1. For a 2-clock cycle, the data would be due back at slot 0 before SEL* even reached the card, by 6.7-14.3 ns (Section 4).
2. **LVT- or ABT-class drivers on every bussed line,** guaranteeing −32/+64 mA.
   * One crossing of eight slots takes 13.5 ns with LVT and 22.1 ns with LVC.
   * With LVC, the SRAM read takes 4 clocks at 20 MHz, and 1-clock beats fail there.
   * AHCT can't be bounded from its data sheet (Section 8).
3. **No series resistors on bussed lines.** Terminate their ends instead. Series resistors stay on the radial lines (Section 8).
4. **Cards time their own write strobes from BCLK.** WR* reaches the cards over a 31-35 ns spread, wider than a write window.
   * The SRAM card's WE falls at the edge where it registers SEL*, and rises at the edge where the 68030 ends the cycle.
   * Its data hold, +1.8 ns at 25 MHz, is the tightest margin that clock skew eats.
5. **The card runs the burst.** BURST* tells it to step its own copy of A3-A2 in the 68030's wrap-around order; the bus keeps the first address.
   * FPGA-stepped 1-clock beats fail at every speed (−12.8, −20.8 and −25.3 ns), because they add a trip out across the bus.
   * A DRAM card must count anyway: its column LSBs leave through its own drivers.
6. **1-clock beats can't be proven on paper.** The next longword's earliest effect at the 68030 comes 7.0 ns after the latching edge. #30 asks the data to hold for 12 ns (20 MHz grade), 8 ns (25 MHz) or 6 ns (33 MHz).
   * Plan on 2-clock beats.
   * 1-clock beats need a measurement, or a 33 MHz-grade 68030 (+1.0 ns, on assumed minimum delays). That grade can't run below 20 MHz.
   * V4's on-board SRAM burst was left in the same place ([SRAMBurstProposal.md](SRAMBurstProposal.md)).
7. **WAIT* and ACK* are driven high and low by the selected card,** with only a weak pull-up for idle.
   * A 1K pull-up would take 59 ns to release them at eight slots.
   * WAIT* arrives in time for windows of 4 clocks at 16 MHz and 5 at 20-25 MHz (4 with STERM). That covers DRAM; SRAM doesn't need it (Section 7).
8. **The DRAM card** (Section 6):
   * EDO SIMMs;
   * address muxes fed straight from the backplane;
   * CAS and the column LSBs driven by LVT buffers, one per SIMM pair;
   * RAS started straight from SEL* at 16 MHz, and from a registered SEL* above that;
   * RAS raised as soon as tRAS and tRSH allow;
   * a closed page.
9. **The CPU card above 16 MHz needs the FPGA's MMCM.** V4's own figures fail by 3-6 ns at 20 MHz without it. At 25 MHz the FPGA's clock must also be matched to the CPU's within ±0.5 ns, not 1-4 ns behind it as V4's U_CLK leaves it. The MMCM figures are estimates.
10. **One clock buffer for everything.** A 1:10 fanout buffer without a PLL (TI CDCLVC1110, 50 ps output skew) drives the 68030, the FPGA and every card slot over matched traces.
    * The budget is ±0.5 ns at each slot against the 68030.
    * ±1 ns still keeps every 25 MHz result; 16 and 20 MHz tolerate ±2.5 ns (Section 9).
    * A card takes BCLK straight to its CPLD's global clock pin, never through a buffer of its own.
    * At a 68030 grade's top speed the duty cycle must be tighter than 45-55 %: 46-54 % for a 20 MHz part at 20 MHz.
11. **Above 16 MHz, AS* sets SEL*'s timing, and a 3-clock window ends with STERM** (Section 4).
    * The 68030 can drive an address and then drop the cycle without asserting AS*: on a cache hit, an ATC miss or an MMU fault (MC68030UM 7.1.1). So the FPGA mustn't select a card, or end a cycle, on the address alone.
    * AS* reaches the FPGA in time for R1 at 16 MHz (+1.3 ns, as in V4), but not at 20 or 25 MHz (−8.8 and −12.8 ns).
    * So SEL* is the decode registered at R1, gated by the AS* pin. Above 16 MHz that gate is the later path: SEL* comes 1.5 ns (20 MHz) and 7.5 ns (25 MHz) later than the registered decode alone.
    * A 3-clock window's DSACK would come from an R1 flop, before AS* is known. Above 16 MHz the FPGA registers AS* at F1 instead, and ends a 3-clock window with STERM from an F1 flop.
    * STERM means a 32-bit port. So above 16 MHz an 8- or 16-bit window takes 4 clocks or more, ended with DSACK from an R2 flop.
12. **DMA** (Section 10):
    * The FPGA takes a DMA card's AS* into one flop, and starts the transfer at the edge where that flop first shows AS* low. The card sends AS* a clock after the address, at every speed.
    * DTACK* goes low a clock before the edge where the card samples it, and any read data.
    * **Streaming is part of the protocol** (Jeff, 6 Dec 2026). A card with its next transfer ready keeps AS* low, and drives the next address on the edge where it takes DTACK*. The FPGA starts that transfer a clock later, or two at 25 MHz, once the address has surely reached its decode (+25.3, +8.3 and +36.8 ns).
    * Streamed transfers match the 68030's own cycles at 16 and 20 MHz. At 25 MHz, streamed SRAM writes and DRAM reads take a clock more. Plain transfers take a clock more than streamed ones.
    * A streamed transfer's AS* doesn't change, so the start flop has no race to resolve. Targets go by SEL*, never AS*, which stays low through a stream.
    * A card's write data waits a clock after a read, for the target's drivers to turn off.
    * Each turn costs 15 clocks besides its transfers: the card's first address goes out 8 clocks after INTB* falls, and the 68030 is back 7 clocks after the last transfer.

## 2 How the model works

The model is a Python script, [`backplane/bp_timing.py`](backplane/bp_timing.py). Section 11 says how to run it.

**Time.**
* t = 0 is the rising CLK edge that starts S0, at the 68030's CLK pin.
* The edges are R(k) = kT and F(k) = kT + T/2 + d.
* An N-clock cycle runs from R0 to R(N), and the 68030 latches its read data at F(N−1).

**Duty cycle.** The clock's duty cycle is 45-55 %, so |d| ≤ 0.05T. Every check runs at d = −0.05T and at d = +0.05T.
* A card's schedule is fixed. Each edge a card uses is therefore the first that works at both corners.
* Likewise, a window's length N is the first that works at both.

**Delays.**
* Maxima come from the data sheets.
* A buffer's delay at its real load is its 50 pF maximum, plus the time its guaranteed output current takes to swing the whole load through the threshold (C·ΔV/I):
  * rising edges to 2.0 V, or to 2.4 V at a 5 V DRAM's inputs;
  * falling edges from 3.6 V to 0.8 V.

  That's V4's method.
* Minimum delays: 1 ns for every buffer (the 74LVT245's data-sheet minimum), 2 ns for the CPLD (assumed: its data sheet gives none), and 0.2-0.3 ns for wires.

**The CPU card** starts each cycle as V4 does:
* its FPGA decodes the 68030's address directly, registers the slot's SEL* at R1, and gates it combinationally with the AS* pin. Above 16 MHz AS* arrives after R1, so the gate sets SEL*'s timing (Section 4);
* 16 MHz uses V4's FPGA figures without the MMCM, and 20 and 25 MHz assume the MMCM (Section 3);
* 16 and 20 MHz use the 68030's 20 MHz-grade figures, and 25 MHz the 25 MHz grade's.

**The cards' clock.** Each slot's BCLK is within ±0.5 ns of the 68030's CLK, and every path a card clocks takes the worse side.

**The backplane line:**
* the trace is 50 ohm, at 7.0 ps/mm unloaded;
* each slot adds 12 pF: connector, stub and one buffer input;
* the pitch is 0.8" (20.32 mm).

| | Length | Loaded impedance | Delay | Flight, end to end | Load |
|---|---|---|---|---|---|
| 8 slots | 142 mm | 21.9 ohm | 16.0 ps/mm | 2.27 ns | 116 pF |
| 8 slots, 15 pF per slot | 142 mm | 20.0 ohm | 17.5 ps/mm | 2.49 ns | 140 pF |
| 4 slots | 61 mm | 21.9 ohm | 16.0 ps/mm | 0.97 ns | 57 pF |

The flight (2.3 ns) is short against the edges (about 7 ns), so the line is treated as a lumped load plus its flight time.

**Not modelled:**
* ringing, reflections, crosstalk and ground bounce. They need an IBIS simulation of the real layout; LVT IBIS models exist;
* the CPLD's minimum delays and LVT's enable and disable times, which are assumed. Only the 25 MHz DRAM burst depends on the CPLD's assumed 2 ns: at 1 ns its beat hold falls from +2.0 to +1.0 ns, and at 0 ns its beats take 3 clocks;
* the MMCM figures, which are estimates: V4 runs without the MMCM;
* DRAM refresh, which the card does itself and covers with WAIT*;
* FPM bursts, and the parts of DMA that 10.7 lists;
* which 68030 grade Roscoe actually has.

## 3 The figures used

**68030** ([data sheet, 1991](../datasheets/MC68030_Data_Sheet_1991.pdf), pp. 37-40), ns:

| # | | 20 MHz grade | 25 MHz grade | 33 MHz grade |
|---|---|---|---|---|
| 6 | CLK high to address valid | 25 | 20 | 14 |
| 9 | CLK low to AS* asserted | 20 | 18 | 10 |
| 12 | CLK low to AS* negated (min 0) | 20 | 18 | |
| 23 | CLK high to data out valid | 25 | 20 | |
| 25 | AS* negated to data out invalid, min | 10 | 7 | |
| 27 | data in valid to CLK low (setup) | 4 | 2 | 1 |
| 30 | CLK low to data in invalid (hold) | 12 | 8 | 6 |
| 47A | asynchronous input setup (DSACK, BGACK*) | 4 | 2 | |
| 58 | BGACK* negated to the bus driven, min | 1 clock | 1 clock | |
| 60 | synchronous input setup (STERM) | 4 | 2 | 2 |
| | clock frequency, MHz | 12.5-20 | 12.5-25 | 20-33.33 |
| | clock high or low time, min | 23 | 19 | 14 |

The CLK input takes TTL levels (VIH 2.0 V, VIL 0.8 V), so a 3.3 V clock buffer can drive it.

#29, the data hold after AS* negates, is 0 ns, and Note 12 lets a design meet either #29 or #30.
* A single cycle meets #29: the card holds its data until SEL* goes.
* A burst's middle beats have only #30.

**The CPU card**, from V4 ([Roscoe_FPGA_Redesign.md](../fpga/Roscoe_FPGA_Redesign.md) 16):

| | No MMCM (16 MHz) | MMCM (20, 25 MHz; estimates) |
|---|---|---|
| FPGA clock to a registered select at its pin | 12.0 | 7.5 |
| FPGA clock to an IOB output (DSACK, STERM, DTACK*) | 10.5 | 6.0 |
| Shortest clock to output | 4.0 | 1.0 |
| An input must be at its pin by | the FPGA's edge + 1.0 | the edge − 3.5 |
| ... an input to the decode registered at R1 (the address, AS*) | the edge − 1.7 | the edge − 6.2 |
| An input must stay at its pin until (an estimate) | the edge + 3.0 | the edge + 0 |
| The FPGA's clock, after the 68030's | 1-4 (U_CLK) | 1-4 at 20 MHz; ±0.5 at 25 MHz (matched) |

* **The decode's figure** comes from V4, whose AS*-to-R1 path met R1 with +1.34 ns at 16 MHz. That leaves 1.7 ns before the FPGA's edge, net of the clock's 4.5 ns insertion delay, which the MMCM takes away.
* **The hold figure** is the insertion delay less about 1.5 ns of minimum input path, or about 0 with the MMCM. Only DMA's start depends on it (10.2).

Also:
* AS* to the selects, pin to pin: 9.4 ns (3.0 minimum, assumed);
* 74LVC541A 5.1 ns, 74LVC244A 5.9 ns, and 74AHCT541 9.5 ns (U_MEM2, which drives BGACK*);
* the CPU card's local data bus: 70 pF. Its address bus is taken as the same.

**Bus drivers:**

| Family | Guaranteed drive | Delay, 50 pF max | Enable / disable | Source |
|---|---|---|---|---|
| LVT (74LVT245/244) | −32 / +64 mA | 4.0 (min 1.0) | 5.5 (assumed) | drive: TI SN74LVT245B; delay: NXP 74LVT245 |
| ABT (74ABT245) | −32 / +64 mA | not checked | | TI SN74ABT245B |
| LVC (74LVC245A, '541A) | ±24 mA | 6.3 ('245), 5.1 ('541) | 8.5 / 7.5 | V4's figures |
| AHCT | 8 mA near the rails | can't be bounded at 116 pF | | V4's estimate |

**The cards:**

| Part | Figures (ns) |
|---|---|
| CPLD: ATF1504AS/1508AS -10 | tPD 10, tCO 7, tSU 7; minimums assumed 2 |
| SRAM: Renesas R1RP0416D-12 | tAA 12, tACE 12, tOE 6, tOH 3, tWP 8, tDW 6, tDH 0 |
| EDO DRAM: Samsung KM44C16104B-6 | tRAC 60, tCAC 15, tAA 30, tCPA 35, tRAH 10, tRAS 60, tRP 40, tRSH 15, tCAS 10, tCP 10, tDOH 5, tDH 10, tWCH 10 |
| FPM DRAM: TI TMS417400A-70 | tRAC 70, tCAC 18, tAA 35, tCPA 40, tRAH 10, tRAS 70, tRP 50, tRSH 18, tCAS 18, tCP 10, tDH 15, tWCH 15 |
| The DRAM card's drive to four SIMMs | V4's real-load figures: RAS 14.2, CAS 21.7, an address through a mux to the SIMM pins 29.2, a mux's select to the column at the pins 31.0, WE 35.7. With LVT buffers: CAS 14.7 (142 pF), the column LSBs 18.9 (198 pF). Split per SIMM pair: CAS 9.3, LSBs 11.4. |
| A DMA card | built like the SRAM card: the -10 CPLD, LVT drivers and transceivers, and 30 pF behind its transceivers |

Both DRAMs keep their output on while CAS is low, whatever RAS does. FPM's tOFF is measured from CAS. The KM44C16104B's data sheet says: "If RAS goes high before CAS high going, the open circuit condition of the output is achieved by CAS high going."

## 4 The CPU card's side

At eight slots with LVT:

| | 16 MHz | 20 MHz | 25 MHz |
|---|---|---|---|
| AS* into a register at R1 / at F1 | +1.3 / +35.7 | −8.8 / +18.7 | −12.8 / +9.2 |
| SEL* at the far card, latest (earliest) | R1 + 21.4 (+6.3) | R1 + 18.4 (+3.3) | R1 + 20.9 (+1.8) |
| ... from the registered decode alone | R1 + 21.4 | R1 + 16.9 | R1 + 13.4 |
| The address at the far card, latest | 38.5 | 38.5 | 33.5 |
| The card registers SEL* at | R2 | R2 | R2 |
| **A card's budget:** SEL* in, data settled at slot 0, 3-clock cycle | 55.8 | 40.7 | 25.7 |
| The same, 2-clock cycle | −6.7 | −9.3 | −14.3 |
| Each wait state adds | 62.5 | 50 | 40 |
| A 3-clock window ends with | DSACK, from an R1 flop: +2.7 at the 68030 | STERM, from an F1 flop: +1.6 | STERM, from an F1 flop: +2.6 |

**SEL* waits for AS*.** The 68030 can drive an address and then drop the cycle without asserting AS*: on a cache hit, an ATC miss or an MMU fault (MC68030UM 7.1.1). So the FPGA gates SEL* with AS*, as V4 does its selects.
* AS* reaches the FPGA's pin at F0 + #9, plus U_IN and the wire: 2.0 ns before R1 at 16 MHz, and 3.6 and 6.1 ns after it at 20 and 25 MHz.
* At 16 MHz that's in time for the decode's registers at R1, by 1.3 ns, as in V4. The registered select then sets SEL*'s timing.
* At 20 and 25 MHz AS* misses R1. SEL* is then the decode registered at R1, cut combinationally by the AS* pin (9.4 ns, pin to pin), and that gate is the later path.

**The cycle's end needs AS* too.** A DSACK window's answer comes from a flop two clocks before its end, which for a 3-clock window is R1.
* Above 16 MHz that flop can't know whether AS* came. So the FPGA registers AS* at F1, and ends a 3-clock window with STERM from an F1 flop.
* STERM means a 32-bit port. So above 16 MHz an 8- or 16-bit window takes 4 clocks or more, ended with DSACK from an R2 flop. Memory cards are 32-bit, so their windows don't change.

Read data at slot 0's connector reaches the 68030's pins 9.4 ns later: an LVT transceiver into the 70 pF local bus, plus the wire. With LVC parts this is 15.5 ns, and a card's 3-clock budget shrinks to 48.7, 33.5 and 18.5 ns.

## 5 The SRAM card

### 5.1 Reads

CE and OE come from SEL* through the card's CPLD. The card's data transceivers are enabled by SEL* and RD*. The chain at 16 MHz, eight slots:

| Step | ns after R0 |
|---|---|
| SEL* at the card | 83.9 |
| CE out of the CPLD | 93.9 |
| SRAM data out (tACE) | 105.9 |
| through the card's LVT transceiver | 109.9 |
| settled at slot 0 | 119.4 |
| at the 68030, plus its setup | 132.8 |
| F2, the latching edge, at its earliest | 153.1: **+20.3** |

The address isn't critical: it reaches the SRAMs through a buffer by 58.9 ns.

### 5.2 Writes

* **The strobe.** The card times WE from BCLK. WE falls at R2, where it registers SEL*, and rises at F(N−1), where the 68030 ends the cycle.
* **Why not WR*.** WR* reaches the card anywhere in a 31.2 / 31.2 / 35.2 ns spread (16 / 20 / 25 MHz), which is more than a write window.
* **The margins** at 16 / 20 / 25 MHz:
  * data hold after WE rises: +4.8 / +4.8 / +1.8;
  * data setup to WE rising (tDW): +41.7 / +23.6 / +14.1;
  * write pulse width (tWP): +14.1 / +8.5 / +4.0.

### 5.3 Bursts

* **The card's counter.** The card's CPLD steps the burst address bits itself, with one pin per bank (two SRAMs each), so the extra load costs about 1 ns.
* **1-clock beats** step the address at F(k), the edge where the 68030 latches the previous beat. **2-clock beats** step it at R(k+1).

| | 16 MHz | 20 MHz | 25 MHz |
|---|---|---|---|
| 1-clock beats, setup | +15.1 | +2.6 | −5.4 |
| 2-clock beats, setup | +43.2 | +25.1 | +12.6 |
| FPGA steps A3-A2 instead: 1-clock / 2-clock | −12.8 / +49.7 | −20.8 / +29.2 | −25.3 / +14.7 |
| 1-clock beats, hold: 7.0 ns against #30 | −5.0 | −5.0 | −1.0 |

The 7.0 ns hold path is:
* −0.5 ns of clock skew;
* the CPLD's 2 ns (assumed);
* the SRAM's tOH, 3 ns;
* the transceivers' and wires' minimums.

A 33 MHz-grade 68030 (#30 = 6 ns) would pass by 1.0 ns, but only on assumed minimums, and only at 20 MHz or more: that's its lowest rated clock.

With four slots the 25 MHz 1-clock setup is −0.4, so 1-clock beats are out at 25 MHz either way.

## 6 The DRAM card

### 6.1 A single access

The card runs RAS on every access (a closed page):
1. **RAS** falls, straight from SEL* through the CPLD ("comb"), or from SEL* registered at R2 ("safe").
2. **The column.** The address mux switches to the column at the first card edge after tRAH.
3. **CAS** falls at the first edge after the column has settled.
4. **The data** is valid at the latest of tRAC, tCAC and tAA, and then crosses the card's transceiver and the bus.

| The card's drive, -6 EDO, eight slots | 16 MHz | 20 MHz | 25 MHz |
|---|---|---|---|
| V4's drivers, a receiver before the muxes | 6 (comb RAS misses tASR by 1.0) | 6 | 7 |
| LVT CAS and LSBs, muxes on the bus | 5, comb (tASR +4.1) | 6, safe | 7, safe |
| ... split per SIMM pair (recommended) | **5**, comb (+31.9) | **6**, safe (+13.8) | **6**, safe (+1.3) |

* **Comb RAS needs the row there first.** At 16 MHz comb RAS works only with the muxes fed straight from the backplane. The row then reaches the SIMMs 4.1 ns before RAS's earliest fall; a receiver in front of the muxes (5.1 ns) would make it 1.0 ns late.
* **Above 16 MHz** SEL* can come sooner but the address doesn't, so comb RAS would miss tASR by 11.4 ns (20 MHz) and 17.9 ns (25 MHz). RAS has to wait for R2.
* **The card's sequencer sets the pace.** Each step waits for the next BCLK edge that's safe at both duty corners. Each step also loses the CPLD's 2-7 ns tCO spread and its driver's spread.
* **A faster sequencer** (a faster CPLD, or a small FPGA) would gain about a clock. It hasn't been modelled.

**Writes** are early writes:
* WE comes from SEL* and R/W before CAS falls (tWCS +60 ns at 16 MHz), and the data is on the DQs well before CAS (tDS +80).
* CAS and WE stay low until SEL* goes.
* With the split drive, a write takes 4 / 5 / 6 clocks. At 20 and 25 MHz the limit is tCAS against the earliest SEL* negation.

**RAS precharge:**
* RAS rises at the first card edge after both tRAS and tRSH are met. That's before the 68030 latches the data, which stays on while CAS is low.
* CAS and WE rise when SEL* goes.
* That leaves tRP for back-to-back accesses to the same card: +10.1 / +40.8 / +60.8 ns.
* If RAS instead waited for SEL* to go, back-to-back accesses at 16 MHz would miss tRP by 5 ns.

### 6.2 Open or closed page

| Split drive, eight slots | 16 MHz | 20 MHz | 25 MHz |
|---|---|---|---|
| Closed page, every access | 5 | 6 | 6 |
| Open page: a hit (CAS alone) | 4 | 4 | 4 |
| Open page: a miss (precharge first) | 7 | 8 | 8 |
| An open page pays above | 2/3 hits | 1/2 hits | 1/2 hits |

**Start with a closed page:**
* it's simpler;
* refresh needs no page bookkeeping;
* the 68030's own caches already take the easiest hits.

The CPLD could add an open page later, once a hit rate has been measured.

### 6.3 Bursts

EDO keeps its output while CAS is high, so CAS can rise and the column can step before the 68030 latches the previous beat.
* **The column LSBs step only once CAS is high.** With CAS low, the output would follow the address.
* **The search.** The model tries every placement of three card edges within the beat: the CAS rise, the LSB step and the CAS fall. It keeps the shortest beat that passes:
  * setup;
  * the previous beat's hold: tDOH after the next CAS fall;
  * tASC, tCP, tCAS and tCPA.

  It also checks the first beat after the single access.

| Split drive, eight slots | 16 MHz | 20 MHz | 25 MHz |
|---|---|---|---|
| Beat | 2 clocks | 2 clocks | 2 clocks |
| CAS rises, LSBs step, CAS falls | R(k), F(k), R(k+1) | R(k), F(k), R(k+1) | F(k−1), R(k), F(k) |
| Setup / hold | +31.9 / +26.1 | +13.8 / +20.5 | +23.3 / +2.0 |
| Burst | 5-2-2-2 | 6-2-2-2 | 6-2-2-2 |

F(k) is the edge where the 68030 latches the previous beat.
* **25 MHz** needs CAS to fall at that same edge. The hold of +2.0 ns then rests on the CPLD's assumed 2 ns minimum: at 1 ns it's +1.0, and at 0 the beat takes 3 clocks.
* **Without the split drive** beats take 3 clocks at 20 and 25 MHz, and V4's drivers need 3 at every speed.
* **FPM** turns its output off when CAS rises, so its beats would need CAS low through each latch (not modelled).

**FPM single accesses** (TMS417400A-70, LVT drive, muxes on the bus): reads 5 / 6 / 7 clocks, writes 5 / 6 / 6.

## 7 WAIT*, ACK* and bus turnaround

**WAIT*:**
* **Its path.** The selected card drives WAIT* from SEL*: through its CPLD (10 ns), its LVT driver's enable (5.5) and the bus, to the CPU card's receiver.
* **Its arrival.** It reaches the FPGA by R1 + 52.5 / 49.5 / 52.0 ns.
* **The sampling.** The FPGA samples it two clocks before the window ends: at R(N−2) for a DSACK window, or F(N−2) for a STERM one.
* **Where it works:** in windows of 4 / 5 / 5 clocks (DSACK) or 4 / 4 / 4 (STERM). That covers DRAM's 5- and 6-clock windows. A 3-clock SRAM window can't be stretched, and doesn't need to be.
* **DMA:** WAIT* stretches transfers to the DRAM card too (10.3).

**Releasing WAIT* and ACK*:**

| | 8 slots | 4 slots |
|---|---|---|
| Driven high by LVT | 13.5 | 8.5 |
| 330 ohm pull-up | 19.5 | 9.5 |
| 1K pull-up | 59.2 | 28.9 |

This is why the selected card drives them both ways. Only BERR*, SYSRESET* and the radial INTx* stay open-drain.

**ACK* windows:**
* The shortest is 4 / 5 / 5 clocks with ACK* driven alongside the data, and 5 / 5 / 6 if the card registers ACK* first.
* That's against 3 for a fixed-timing window. ACK* suits I/O devices, not memory.

**Turnaround:**
* After a 3-clock read, the card's drivers are off 40.2 / 19.1 / 5.1 ns before the CPU card can drive the next write's data (LVC: 37.1 / 16.0 / 2.0).
* A card's drivers turn off through its CPLD and its transceiver's disable time, about 16 ns after SEL* rises. Backplane.md's "within about 10 ns" can't be met with a -10 CPLD in that path, and doesn't need to be.
* A DMA card's write data after a read waits a clock (10.3).

## 8 Drivers and termination

**Drivers.** One crossing is a driver's input to the far slot settled:

| | 4 slots | 8 slots |
|---|---|---|
| LVT | 8.5 | 13.5 |
| LVC | 13.9 | 22.1 |
| AHCT (an estimate) | 10.8 | 15.5 |

| With LVC instead of LVT, eight slots | 16 MHz | 20 MHz | 25 MHz |
|---|---|---|---|
| SRAM read | 3 (+4.6) | 4 (3 misses by 10.6) | 4 (3 misses by 25.6) |
| SRAM 1-clock beats, setup | +0.4 | −12.1 | −20.1 |
| SRAM 2-clock beats, setup | +28.6 | +10.4 | −2.1 |

**Series resistors.** Backplane.md had 22-33 ohm series resistors at every driver. On a bussed line they hurt:
* **The first step is too small.** A driver in mid-bus sees the two halves of a 22 ohm loaded line in parallel, about 11 ohm. A 22-33 ohm resistor cuts the first step to well under half the swing, so every receiver waits for reflections.
* **The edge is slower.** 33 ohm into 116 pF is a 3.8 ns time constant.

Keep series resistors on the radial lines (SEL*, BCLK, the INTx*), which are point to point. Terminate the bussed lines at both ends of the backplane instead: RC, or Thevenin as VME does. Choose the values with an IBIS simulation of the layout.

## 9 The clock and its skew budget

**The buffer.**
* **The part.** One 1:10 LVCMOS fanout buffer, without a PLL: the TI CDCLVC1110 (up to 250 MHz, 50 ps output skew, 70 fs additive jitter, 2.3-3.6 V).
* **What it feeds,** straight from its outputs:
  * the 68030;
  * the FPGA;
  * each of the seven card slots.
* **Why no PLL.** Every clock input comes from the same buffer, so only its output skew and the trace mismatch count. A zero-delay buffer's PLL isn't needed, and its delay doesn't matter either.
* **Slot 0's second clock.** The 68030 and the FPGA each get an output, so slot 0 needs a second clock pin, on P2 row b. The 68882 is asynchronous to the CPU and can take any output.
* **The cards.** A card takes BCLK straight to its CPLD's global clock pin. Its own buffer would add its delay to the skew.

**The budget:** ±0.5 ns at each slot against the 68030's CLK. The buffer's 50 ps leaves the rest to trace matching (about 70 ps per 10 mm) and to the receivers' thresholds and edge rates.

**The duty cycle.** The model allows 45-55 %, but the 68030 needs tighter at the top of its grade:
* its shortest high or low time is 23 ns for the 20 MHz grade and 19 ns for the 25 MHz grade;
* that means 46-54 % at 20 MHz on a 20 MHz part, and 47.5-52.5 % at 25 MHz on a 25 MHz part.

So use an oscillator with a tight duty-cycle specification, or a CPU grade above the clock. The model's results hold either way, since a tighter duty cycle only helps.

**How the results move with the skew** (from [`backplane/skew_sens.py`](backplane/skew_sens.py)):

| Slot skew | 16 and 20 MHz | 25 MHz |
|---|---|---|
| ±0.5 ns | as tabled | as tabled |
| ±1.0 | no change | no change: the DRAM read +0.8, the SRAM write hold +1.3, the DRAM beat hold +1.5 |
| ±1.5 | no change | DRAM beats take 3 clocks |
| ±2.0 | no change | the DRAM read takes 7 clocks; the SRAM write hold is +0.3 |
| ±2.5 | no change (the tightest: 20 MHz 1-clock SRAM setup, +0.6) | the SRAM write fails, and no window length helps |

## 10 DMA transfers

[Backplane.md](Backplane.md) 6 has the protocol, and [CPUCard.md](CPUCard.md) 2.7 the CPU card's side. This section times a DMA card's single transfers to the SRAM and DRAM cards, and each turn's overhead. The FPGA still runs every transfer, so the targets see ordinary cycles.

**The DMA card** is built like the memory cards: a -10 CPLD clocked by BCLK, with LVT drivers and transceivers. It uses BCLK's rising edges only, and takes read data through its transceiver into its CPLD, a 30 pF load.

### 10.1 The card's lines reach the FPGA late

A DMA card's address, R/W and AS* reach the FPGA as the 68030's do: through the CPU card's turned-around bus buffers, then U_IN1-U_IN5. At eight slots:

| Step | ns after the card's BCLK edge, latest |
|---|---|
| The card's CPLD, with 0.5 ns of clock skew | 7.5 |
| Its LVT driver, settled at slot 0 | 21.0 |
| U_BADR1/U_BADR2 or U_BCTL (74LVTH16245, 74LVTH245) into the 70 pF local bus, and the wire | 30.4 |
| U_IN (74LVC541A) and the wire, at the FPGA's pin | **36.5** |

* The earliest is 5.1 ns, with every part at its minimum. With four slots the latest is 31.5 ns.
* So the edge at which the FPGA first sees a card's AS* isn't fixed. At 16 MHz AS* can arrive inside the hold window of the edge that sent it; at 25 MHz, inside the setup window of the next.

### 10.2 The start of a transfer

* **The start flop.** The FPGA takes the card's AS* into one flop. E is the first edge at which that flop shows AS* low.
* **At E** the FPGA registers the decode of the card's address, as it does at R1 in a 68030 cycle, and drives the target's SEL* and RD* or WR* from there. The target sees an ordinary cycle with E as its R1.
* **SEL* needs no gate** on the AS* pin, since the start flop already holds AS*. It reaches the far card E + 21.4 / 16.9 / 13.4 ns.
* **AS* goes a clock after the address.** The edge that might first take AS* can't be known exactly, so the decode needs the address settled at the earliest such edge:

| Eight slots | 16 MHz | 20 MHz | 25 MHz |
|---|---|---|---|
| E, in clocks after the card drives the address | 1 or 2 | 2 | 2 or 3 |
| The address at the decode, at the earliest E | +25.3 | +58.3 | +36.8 |
| If AS* went out with the address | fails: the start flop could take AS* at the edge that sent it, in a hold race (by 1.9 ns, on assumed minimums), before the address arrived | works (+8.3), but saves no clocks per transfer | fails: the first edge that might take AS* comes 3.2 ns before the address has settled |

* With four slots, 25 MHz could also send AS* with the address (+1.8), and again gains nothing per transfer. One rule at every speed is simpler for the cards.
* **The start flop is in effect a synchronizer,** since AS* can change inside an edge's setup and hold window. Metastability isn't modelled. Only a run's first transfer meets it: a streamed transfer's AS* stays low (10.5).

### 10.3 The end of a transfer

* **DTACK*.** The FPGA drives it from an I/O-block flop at S − 1 clock, through U_BRSV. The card samples it at S, a rising edge, and takes any read data at the same edge. The FPGA negates SEL*, RD* and WR* at S.
* **WAIT*** stretches a transfer as it does a 68030 cycle. The target drives it from SEL*, and the FPGA takes it into DTACK*'s flop at S − 1 clock. It's in time for every DRAM transfer. SRAM transfers can't be stretched above 16 MHz, and don't need to be.
* **The next transfer.** After S the FPGA ignores the start flop for a clock, or two at 25 MHz with eight slots, until it surely shows the AS* that the card negated at S. A streaming card's AS* stays low, so its next transfer starts as that hold-off ends (10.5).
* **Write data after a read** waits a clock after S, so that the target's drivers are off first: SEL* rises, then its CPLD and its transceiver's disable time. Otherwise it goes out with the address.

| Eight slots | 16 MHz | 20 MHz | 25 MHz |
|---|---|---|---|
| DTACK* at the card, at S: setup / hold | +27.0 / +5.7 | +19.0 / +2.7 | +12.5 / +1.2 |
| Read data hold after S, as SEL* rises | +10.0 | +7.0 | +5.5 |
| ... if the card drives its next address at S (the SRAM's tOH) | +8.4 | +8.4 | +8.4 |
| WAIT* at the FPGA / setup, for a DRAM transfer | E + 52.5 / +74.5 | E + 48.0 / +99.5 | E + 44.5 / +71.5 |
| A write's data after a read, from S + 1 clock | +28.1 | +20.1 | +13.6 |
| The grant (DGNT* and SEL*) at the card | +27.0 | +19.0 | +12.5 |

### 10.4 Each target

| Eight slots: S, in clocks after E (margin) | 16 MHz | 20 MHz | 25 MHz |
|---|---|---|---|
| SRAM read | 2 (+53.7) | 2 (+33.2) | 2 (+16.7) |
| SRAM write | 2 (hold +24.3) | 2 (+18.7) | 2 (+14.2) |
| DRAM read | 3 (+2.8) | 5 (+40.3) | 5 (+20.3) |
| DRAM write | 3 (+39.4) | 4 (+26.9) | 4 (+16.9) |

* **The targets run as they do for the 68030.**
  * The SRAM card's WE follows its own count from E (5.2), and the DMA card holds its write data until S.
  * The DRAM card uses comb RAS at 16 MHz and safe RAS above (6.1).
  * **The targets take the card's address straight off the bus.** It can go out as little as a clock before E (two at 25 MHz with eight slots): in a streamed transfer, or a plain one at 16 MHz. A write's data after a read can go out as late as E itself (a clock before E at 25 MHz with eight slots). Even then:
    * tASR at the DRAM card is +21.6 ns or more, the least at 16 MHz, where RAS comes straight from SEL*;
    * the write data's setup is +31.6 ns or more at the SRAM (tDW), and +97.1 or more at the DRAM (tDS).
* **The card latches at a rising edge,** half a clock before or after the edge where the 68030 would latch in its own cycle.
  * At 16 MHz a DRAM read latches at E + 3 clocks, half a clock before the 68030's latch in its 5-clock cycle. Its margin, +2.8 ns (+7.8 with four slots), is DMA's thinnest.
  * At 20 and 25 MHz a DRAM read latches at E + 5, half a clock after the 68030's latch in its 6-clock cycle. So it costs a clock more.
  * A card that could also latch at a falling edge, with DTACK* from a falling-edge flop, would save that half clock at 20 MHz. That isn't modelled.
* **tRP.** Transfers to the DRAM card start no closer together than the 68030's cycles, so its precharge keeps 6.1's margins. The exception is 25 MHz with four slots: 5 clocks apart against 6, and tRP still has +20.8 ns.

### 10.5 Streaming, and clocks per transfer

From one address to the next, back to back:
* **Streaming** is part of the protocol (Jeff, 6 Dec 2026; Backplane.md 6). A card with its next transfer ready keeps AS* low, and drives the next address at S. The FPGA starts that transfer a clock after S, or two at 25 MHz with eight slots, once the address has surely reached its decode.
* **Plain:** otherwise the card negates AS* at S, drives its next address at the same edge or later, and asserts AS* a clock after the address. A card's first transfer in a turn is plain.
* **The FPGA treats both alike:** the next transfer starts at the first edge, no sooner than that, at which the start flop shows AS* low.

| Streaming, eight slots | 16 MHz | 20 MHz | 25 MHz |
|---|---|---|---|
| The next transfer starts, after S | 1 clock | 1 clock | 2 clocks |
| The next address at the FPGA's decode then | +25.3 | +8.3 | +36.8 |
| Read after read from another card: the first card's drivers off before the next card's come on | +34.9 | +23.9 | +55.9 |
| BCLK edges at which the target sees its SEL* high between transfers (setup, hold) | 1 (+33.6, +5.8) | 1 (+25.6, +2.8) | 2 (+19.1, +1.3) |

* **The start flop has no race** on a streamed transfer: AS* stays low, so it can't change inside an edge's setup and hold window. A run's first transfer still meets the race (10.2).
* **Targets go by SEL*.** SEL* high at a single edge must end a cycle, as it can between the 68030's own back-to-back cycles. AS* stays low through a stream, so a target mustn't use it.
* **A stream isn't a burst.** Each transfer is a single cycle with its own address, decoded at its own E, so a stream can move between windows and cards. A read after a read from another card is the closest handover, in the table above; a write after a read waits a clock (10.3).
* **With four slots at 25 MHz** the FPGA could start a streamed transfer a clock after S, but the address would reach its decode with only +1.8 ns. Two clocks, as with eight slots, leave +41.8.

| Eight slots: plain / streaming / the 68030's own cycle | 16 MHz | 20 MHz | 25 MHz |
|---|---|---|---|
| SRAM read | 4 / 3 / 3 | 4 / 3 / 3 | 5 / 4 / 4 |
| SRAM write | 4 / 3 / 3 | 4 / 3 / 3 | 5 / 4 / 3 |
| DRAM read | 5 / 4 / 5 | 7 / 6 / 6 | 8 / 7 / 6 |
| DRAM write | 5 / 4 / 4 | 6 / 5 / 5 | 7 / 6 / 6 |

* **Streaming saves a clock per transfer,** and costs a card nothing. It matches the 68030 at 16 and 20 MHz, and beats it on 16 MHz DRAM reads.
* **At 25 MHz with eight slots** the FPGA's two-clock restart leaves SRAM writes and DRAM reads a clock behind the 68030.
* **With four slots,** 25 MHz takes 20 MHz's counts if streams restart a clock after S: SRAM 4 / 3, DRAM reads 7 / 6, DRAM writes 6 / 5. 16 and 20 MHz don't change.

### 10.6 A turn on the bus

On an idle bus, the same at all three speeds:

| Taking the bus | Clocks after the card pulls INTB* low |
|---|---|
| INTB* has passed a 2-flop synchronizer, and the FPGA registers BGACK* | 3 |
| The 68030 takes BGACK* through U_MEM2 (#47A) | F4 |
| The FPGA has seen AS* high at R5 and R6, and grants: DGNT* and SEL* | 6 |
| The card samples the grant | 7 |
| **The card's first address** | **8** |

| Giving it back | Clocks after the last S |
|---|---|
| The card has turned its drivers off, and releases INTB* | 1 |
| INTB* has risen through its 1K pull-up (to +5 V, into an estimated 35 pF) and the synchronizer; the FPGA lowers BUS_DIR and releases BGACK* | 4 |
| The 68030 takes BGACK* high | F5 |
| **The 68030's next cycle can start** (#58: a clock later) | **7** |

So a turn costs 15 clocks besides its transfers: 8 before the first address, and 7 after the last S.

| A turn of 64 transfers, eight slots: clocks, MB/s | 16 MHz | 20 MHz | 25 MHz |
|---|---|---|---|
| SRAM reads or writes | 271, 15.1 | 271, 18.9 | 335, 19.1 |
| ... streaming | 208, 19.7 | 208, 24.6 | 272, 23.5 |
| DRAM reads | 335, 12.2 | 463, 11.1 | 527, 12.1 |
| ... streaming | 272, 15.1 | 400, 12.8 | 464, 13.8 |
| DRAM writes | 335, 12.2 | 399, 12.8 | 463, 13.8 |
| ... streaming | 272, 15.1 | 336, 15.2 | 400, 16.0 |
| For comparison, the 68030's own SRAM reads, back to back: single / with 2-clock-beat bursts, MB/s | 21.3 / 28.4 | 26.7 / 35.6 | 25.0 / 40.0 |

* **The 68030 is off its bus for the whole turn:** 17 us at 16 MHz, or 13 us streaming, with Backplane.md 6's limit of 64 transfers. It can't take an interrupt until the turn ends.
* **Against a copy loop:** the 68030 needs a read and a write for each longword it copies. That's at least 6 clocks with SRAM at both ends, or 10.7 MB/s at 16 MHz.
* **With four slots** at 25 MHz, a turn of SRAM transfers takes 271 clocks, 23.6 MB/s (208, 30.8 streaming).

### 10.7 Not modelled

* DMA to 8- and 16-bit windows, ACK* windows and I/O windows. The FPGA would time them from E, as it times a 68030 cycle from R1.
* A DMA card that also latches at falling edges (10.4).
* The start flop's metastability, which only a run's first transfer meets (10.2).
* A turn that begins while the 68030 is in a cycle: the grant waits for that cycle to end.
* LVC drivers on a DMA card.

## 11 Sources

* **Data sheets in the repo:**
  * the [MC68030 data sheet (1991)](../datasheets/MC68030_Data_Sheet_1991.pdf), pp. 37-40;
  * the [MC68030 user's manual](../datasheets/MC68030UM.pdf): 7.1.1, the cycles the 68030 can drop before AS*, and 7.7.4 with Figure 7-62, single-wire arbitration;
  * the [KM44C16104B](../datasheets/KM44C16104B.pdf) (-6 column);
  * the [TMS417400A](../datasheets/TMS417400-DRAM.pdf) (-70 column);
  * the [R1RP0416D](../datasheets/R1RP0416D_Series.pdf) (-12);
  * the ATF1504AS (`datasheets/ATF1504AS(L).pdf`). It didn't extract to text here, so its -10 figures are the ones the repo's CPLD docs use: check them against the sheet.
* **Roscoe:**
  * [`roscoe_timing.xdc`](../fpga/roscoe_timing.xdc) and [Roscoe_FPGA_Redesign.md](../fpga/Roscoe_FPGA_Redesign.md) 16: V4's method, FPGA figures and DRAM real loads;
  * [SRAMBurstProposal.md](SRAMBurstProposal.md): the 68030's burst rules and V4's on-board burst;
  * [Backplane.md](Backplane.md) 6 and [CPUCard.md](CPUCard.md) 2.7: the DMA protocol and the CPU card's buffers.
* **Web:**
  * TI [SN74LVT245B](https://www.ti.com/product/SN74LVT245B): −32/+64 mA;
  * NXP's [74LVT245 data sheet](https://www.mouser.com/datasheet/2/302/74LVT245_2-187517.pdf): tPLH/tPHL 1.0-4.0 ns at 3.3 V ± 0.3 V. This is another maker's part, so check TI's own figure before relying on it;
  * TI [SN74ABT245B](https://www.ti.com/product/SN74ABT245B): −32/+64 mA;
  * TI [CDCLVC1110](https://www.ti.com/product/CDCLVC1110): 1:10, 50 ps output skew, 70 fs additive jitter.
* **The model** is two scripts in [`backplane/`](backplane/). Any Python 3 runs them, and they need no packages.
  * [`bp_timing.py`](backplane/bp_timing.py) is the model.
    * `python bp_timing.py summary` prints the figures behind Section 1's tables.
    * `python bp_timing.py dma` prints Section 10's.
    * With no argument it prints every case, including LVC drivers, the FPM SIMM and all four DRAM drive options, and then the DMA figures.
  * [`skew_sens.py`](backplane/skew_sens.py) reruns it at slot skews of ±0.5 to ±2.5 ns (Section 9's table) and at CPLD minimum delays of 1 and 0 ns (Section 2).

## History

| Version | Date | Change |
|---|---|---|
| 0.1 | 6 Dec 2026 | First model: the SRAM and DRAM cards at 16, 20 and 25 MHz, with 4 and 8 slots and LVT or LVC drivers. Card edges are chosen to work at both duty-cycle corners. Adds the skew budget, the duty cycle the 68030 needs, page-mode and burst-schedule searches, and the design rules in 1.2. |
| 0.2 | 6 Dec 2026 | The model's two scripts are now in the repo, in docs/backplane: bp_timing.py and skew_sens.py (Sections 2, 9 and 10). Section 2 now says what the CPLD's assumed minimum delay changes. |
| 0.3 | 6 Dec 2026 | **DMA timing** (new Section 10). A DMA card's address and AS* reach the FPGA 5.1-36.5 ns after its BCLK edge. So the FPGA takes AS* into one start flop, and the card sends AS* a clock after the address. Plain transfers take a clock more than the 68030's cycles, and streaming ones (AS* kept low) mostly match them. A turn costs 15 clocks besides its transfers. New tables in 1.1 and item 12 in 1.2; Sources become Section 11, and the script gains a `dma` mode. **A correction:** the 68030's AS* reaches the FPGA too late for R1 above 16 MHz. So there SEL*'s AS* gate sets its timing, and a 3-clock window must end with STERM (new item 11, Section 4). SEL* now reaches a card R1 + 18.4 ns at 20 MHz and R1 + 20.9 ns at 25 MHz, not 16.9 and 13.4. The SRAM read's margins fall to +5.2 and +30.2, and with four slots the 25 MHz SRAM read no longer fits in 3 clocks. No other clock count changes. Section 3 adds #9, #58 and the FPGA's input figures for the decode and for hold. |
| 0.4 | 6 Dec 2026 | **Streaming is part of the DMA protocol (Jeff;** [Backplane.md](Backplane.md) 0.15**).** 10.5 adds its checks: a streamed address reaches the FPGA's decode with +25.3 / +8.3 / +36.8 ns, read data hands over between cards, and the target sees SEL* high for a clock or more. The start flop has no race on a streamed transfer (10.2). 1.1 and item 12 in 1.2 updated. **A correction:** 0.3 checked the targets with the card's address going out as many clocks before E as a plain transfer allows, not as few. They're now checked at the fewest, which streaming sets (a clock, or two at 25 MHz), with a write's data as late as E after a read (10.4). tASR falls to +21.6 ns at 16 MHz, tDW to +31.6 and tDS to +97.1; no clock count changes. The script prints the new checks in its `dma` mode. |
