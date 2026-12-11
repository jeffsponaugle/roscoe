# Roscoe V4: schematic fixes found while building

**Version 0.6, 10 Dec 2026.** These are changes for the next schematic revision, found while building the first V4 board.
* **This board:** it's built with the values in [HowToBuild.md](HowToBuild.md).
* **Other open items:** the ones left from the schematic review are in [PCBtodo.md](PCBtodo.md).

## 1 LED colours and series resistors

The rule (Jeff, 10 Dec 2026): red and blue LEDs take 2k, and green and yellow 1k. Every 7-segment display's segment resistors are 1k. For each LED below:
* put its colour in its value field. D3 and D6-D12 have none yet; their part names are P0-P7.
* set its resistor to match.

| LED | What it shows | Colour | Resistor | Schematic now | Change to |
|---|---|---|---|---|---|
| D4 | +5VSB (ATX_PWR) | yellow | R42 | 240 | **1k** |
| D5 | Main +5V (MAIN_PWR) | green | R43 | 240 | **1k** |
| D3 | Status bit 0 (P0) | blue | R36 | 240 | **2k** |
| D6 | Status bit 1 (P1) | blue | R37 | 240 | **2k** |
| D7 | Status bit 2 (P2) | green | R38 | 240 | **1k** |
| D8 | Status bit 3 (P3) | green | R39 | 240 | **1k** |
| D9 | Status bit 4 (P4) | yellow | R40 | 240 | **1k** |
| D10 | Status bit 5 (P5) | yellow | R53 | 240 | **1k** |
| D11 | Status bit 6 (P6) | red | R54 | 240 | **2k** |
| D12 | Status bit 7 (P7) | red | R55 | 240 | **2k** |
| DS1 | Digit A segments (LTS-4801) | yellow | R13, R14, R15, R23-R27 | 240 | **1k** |
| DS2 | Digit B segments (LTS-4801) | yellow | R28-R35 | 240 | **1k** |
| D1 | Reset held (RESET) | red | R5 | 240 | **2k** |
| D2 | CPU halted (HALT) | yellow | R6 | 240 | **1k** |

D1's and D2's values, RESET and HALT, name them on the silkscreen, though beside the wrong LEDs (section 2). Keep those values, and put the colour in another field.

**Why, beyond brightness.** The 74HCT273 latches U7, U9 and U10 allow at most 50 mA through their VCC or GND pin (TI SN74HCT273 data sheet, absolute maximum ratings). Every reset lights all their outputs:
* **At 240 ohm:** a yellow digit draws about 85 mA through its latch.
* **At 1k:** about 23 mA.

## 2 Labels

| Part | Now | Change to |
|---|---|---|
| J19 | value "INTTETP0" | "ISP": it's U65's programming header |
| U65 | value empty (part POWER_CONTROLLER) | "ATtiny24A" |
| D1, D2 (PCB silkscreen) | "RESET" printed beside D2, and "HALT" beside D1 | The other way round. D1 is reset: U1 pin 10, through R5. D2 is halt: U1 pin 12, through R6. Found by Jeff in build Phase 3 and checked in the copper. |

## 3 Decoupling

**U44 has no 0.1 uF of its own** (found preparing build Phase 3, from the Gerbers). U44 (NextPCB's U_CLK, a 74LVC1G34) buffers CPU_CLK into the FPGA. That's the design's only clock.
* **+3V3_FPGA** has eight 0.1 uF for nine ICs. Each of the other eight has one: C111 sits under U58, and C77-C80 and C113-C115 under the translators and U45.
* **The fix:** give U44 its own 0.1 uF, beside pin 5. V4Final dropped C112 on this rail (PCBtodo 3).
* **This board:** HowToBuild 3.2 tacks one onto U44.

## 4 The reset button's capacitor (C21)

**C21 goes to GND, not +5VSB** (found in build Phase 3: pressing reset turned main power off, and taking C21 off cured it).

| Part | Now | Change to |
|---|---|---|
| C21, the reset button's filter (1 uF, 1206) | between 5VALWAYSON (+5VSB) and PWR_RSTBUTTON | from PWR_RSTBUTTON **to GND**, 0.1 uF; or leave it out. R152, the pull-up, stays on 5VALWAYSON. |

**Why.** 5VALWAYSON is U65's supply, and its only capacitor there is C66 (0.1 uF).
* With the button up, both ends of C21 sit at +5VSB, so it holds no charge.
* A press grounds one end, and C21 then charges from U65's supply. The two capacitors share their charge, so for a moment U65's supply drops to about 0.45 V (5 V x 0.1 / 1.1).
* U65 has no brown-out detection at its factory fuses. It resets or loses its place, its PS_ON pin lets go, and the supply turns main power off.
* The power button's line has no capacitor, which is why it never did this.

**Where it came from:** NextPCB 7.1 put both the pull-up and the capacitor on 5VALWAYSON. That's right for the pull-up only.

**It isn't needed:** U65 debounces both buttons itself, for 150 ms (main.c).

**This board:** C21 is left out (HowToBuild 1.1).

## 5 To consider

These aren't decided.

**The Au's USB cable powers Roscoe's +5V** (found preparing build Phase 3). The Au feeds its VCC from its USB-C through an ideal diode (IC1, a TI LM73100; Au schematic sheet 5), and Br pin 119 joins that VCC to Roscoe's +5V.
* **With main power off,** a cable from a PC powers Roscoe's whole +5V rail.
* **With main power on,** the PC's port shares the load whenever its voltage is the higher.
* **This board:** HowToBuild 3.7 works around it.
* **A later board:** it could feed pin 119 through its own diode or ideal diode, so that a cable powers only the Au and the +3V3_FPGA translators. Check the Au's input range against the diode's drop first.

## History

| Version | Date | Change |
|---|---|---|
| 0.1 | 10 Dec 2026 | First version: the LED colours and resistors from build Phases 1 and 2, and two labels. |
| 0.2 | 10 Dec 2026 | The rule now says every 7-segment display takes 1k segment resistors (Jeff). |
| 0.3 | 10 Dec 2026 | Section 3, to consider: the Au's USB cable powers Roscoe's +5V. |
| 0.4 | 10 Dec 2026 | Build Phase 3:<br>**Section 1:** D1 (reset) red with R5 at 2k, and D2 (halt) yellow with R6 at 1k.<br>**New section 3, decoupling:** U44 has no 0.1 uF.<br>**"To consider"** is now section 4. |
| 0.5 | 10 Dec 2026 | Section 2: the silkscreen's RESET and HALT words are swapped between D1 and D2. |
| 0.6 | 10 Dec 2026 | **New section 4:** C21, the reset button's capacitor, goes to GND (or is left out), not to 5VALWAYSON. On 5VALWAYSON each press dragged U65's supply down and turned main power off. "To consider" is now section 5. |
