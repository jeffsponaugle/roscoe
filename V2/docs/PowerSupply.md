# Roscoe V4: 5 V and 3.3 V supply protection

**Status: an experiment first (Jeff, 29 Nov 2026).** The V4 board was ordered on 29 Nov 2026 without it ([NextPCB.md](NextPCB.md) 1.12, Section 12). Jeff will try the circuit on its own before it goes on a board (Section 12). Everything below was worked out against the V4j schematic. The reference designators are free in V4j, and none clashes with a name NextPCB suggests; DipTrace may number the parts differently.

## 1 What it adds, and why

The ATX supply already protects against two things:
* **Hard shorts:** it shuts down and stays off.
* **Overvoltage:** it shuts down somewhere between 5.74 and 7.0 V on +5 V, and between 3.76 and 4.3 V on +3.3 V. 7.0 V is the absolute maximum of most of the board's 5 V parts.

It misses everything between the board's normal draw and its own current limit, typically 20-30 A on +5 V. A reversed chip, a bus fight from an HDL bug, a bad card or a solder bridge can draw 2-15 A for as long as the board stays on.

This change puts a hot-swap controller and an external MOSFET on each rail, right at the ATX connector U64. Each one adds:
* a current limit with a 1.2 ms timer, then latch-off;
* undervoltage and overvoltage cut-offs;
* power-good (PG);
* a current monitor (IMON).

Both PGs join PWR_OK, so a trip makes U65 turn the whole supply off (Section 7).

## 2 Why the LTC4218

| Option | Why not, or why |
|---|---|
| TI TPS25983 eFuse | 2.7 mΩ, but a 4 x 4 mm QFN that needs hot air. The board is too big for that. |
| ADI MAX17562 | Won't run from 3.3 V (4.5 V minimum), drops 0.3-0.4 V at 3-4 A on 5 V, and its limit tops out at 4.2 A. |
| 1206 PolyFuse (6 A hold) | Trips only above 12 A, and takes seconds to do it. |
| **ADI LTC4218 + TO-220 MOSFET** | **SSOP-16 with no exposed pad (only its DFN version has one), and a through-hole MOSFET. It has an adjustable limit, timer, latch-off, UV and OV cut-offs, PG and IMON, like the TPS25983.** Recommended for new designs, from $4.04 at 1k. |
| ADI LTC4361-1 | Simpler (ThinSOT-8, $2.36): a fixed 5.8 V OV cut-off, a 50 mV trip, PG and latch-off. Its OV cut-off does nothing on 3.3 V. |
| ADI LTC4224-1 | One MSOP-10 for both rails ($3.66), with a current limit and latch-off. It has no OV cut-off, PG or current monitor. |

## 3 Schematic

![LTC4218 protection on the 5 V and 3.3 V rails, with the PWR_OK path](PowerSupply_schematic.svg)

The two rails are drawn the same way. The 3.3 V rail has different values and no bring-up jumper.

## 4 What changes on the V4j schematic

| Item | V4j | With this change |
|---|---|---|
| U64 pins 4, 6, 21, 22, 23 (+5V) | net 5V | **5V_PSU** (new): U80, R164, R165, C116, C121 |
| U64 pins 1, 2, 12, 13 (+3.3V) | net 3V3_ATX | **3V3_PSU** (new): U81, R174, R175, C122, C126 |
| U64 pin 8 (PWR_OK) | PWROK_ATX | **PWROK_PSU** (new): R183 only |
| PWROK_ATX | U64 pin 8, U65 pin 6 | U65 pin 6, R183, U80 pin 10, U81 pin 10 |
| 5V | U64's +5V pins | Q1's source. Every load stays on it: the slots, the Au (J13 pin 119), IOCTRL, the 5 V logic, D5 (MAIN_PWR), J9's 5 V position. |
| 3V3_ATX | U64's +3.3V pins | Q2's source, with all its loads, including J9's 3.3 V position and J31. |

Nothing else moves: 5VALWAYSON (U64 pin 9, U65), +3V3_FPGA and DRAMPOWER (J9) stay as they are.

**Check U64's symbol.** In V4j, U64's +5V pins sit on 5V. Make sure that comes from the drawn wires, not from the symbol itself: on V4 the SIMM symbol tied its VCC pins to +5V by itself. The next netlist must show U64 pins 4, 6, 21, 22 and 23 on 5V_PSU and nowhere else.

### Pin by pin

| LTC4218 pin | U80 (5 V) | U81 (3.3 V) |
|---|---|---|
| 1 NC | open | open |
| 2 VDD | 5V_PSU, C116 to GND | 3V3_PSU, C122 to GND |
| 3 UV | R165-R166 junction | R175-R176 junction |
| 4 OV | R166-R167 junction | R176-R177 junction |
| 5 TIMER | C118 to GND | C124 to GND |
| 6 INTVCC | C117 to GND | C123 to GND |
| 7 GND | GND | GND |
| 8 SOURCE | 5V (Q1 pin 3) | 3V3_ATX (Q2 pin 3) |
| 9 GATE | R170 to Q1 pin 1; R171 and C119 in series to GND | R180 to Q2 pin 1; R181 and C125 to GND |
| 10 PG | PWROK_ATX | PWROK_ATX |
| 11 FLT | open | open |
| 12 FB | R168-R169 junction (R168 from 5V) | R178-R179 junction (R178 from 3V3_ATX) |
| 13 IMON | IMON_5V: R172 to GND, J34 pin 1 | IMON_3V3: R182 to GND, J34 pin 2 |
| 14 ISET | C120 to GND; R173 to J33 pin 1 (J33 pin 2 to GND) | open |
| 15 SENSE− | 5V_SNS: R164's load end, Kelvin trace | 3V3_SNS: R174's load end, Kelvin trace |
| 16 SENSE+ | 5V_PSU: R164's supply end, Kelvin trace | 3V3_PSU: R174's supply end, Kelvin trace |

Q1's drain (pin 2 and the tab) is 5V_SNS and Q2's is 3V3_SNS. The UV/OV chains run from 5V_PSU (R165) and 3V3_PSU (R175) to GND.

## 5 Parts

| RefDes | Part | Rating | Package | Notes |
|---|---|---|---|---|
| U80, U81 | ADI LTC4218CGN#PBF | hot-swap controller, 2.9-26.5 V | SSOP-16 (GN), 0.635 mm pitch | U80 on 5 V, U81 on 3.3 V. LTC4218IGN#PBF is the -40 to 85 °C grade. |
| Q1, Q2 | TI CSD18536KCS | N-channel, 60 V; 1.7 mΩ typ, 2.2 mΩ max at VGS = 4.5 V; VGS ±20 V | TO-220, through-hole | Pin 1 gate, pin 2 and tab drain, pin 3 source. |
| R164 | 2 mΩ, 1%, 1 W, metal strip | | 2512 | 5 V sense. For example Vishay WSL2512R0020FEA; check the exact number when ordering. |
| R174 | 5 mΩ, 1%, 1 W, metal strip | | 2512 | 3.3 V sense (WSL2512R0050FEA). |
| R165, R166, R167 | 34.0k, 2.87k, 10.0k | 1% | 0805 | 5 V UV/OV chain |
| R175, R176, R177 | 18.2k, 2.74k, 10.0k | 1% | 0805 | 3.3 V UV/OV chain |
| R168, R169 | 26.7k, 10.0k | 1% | 0805 | 5 V FB (PG and foldback) |
| R178, R179 | 14.3k, 10.0k | 1% | 0805 | 3.3 V FB |
| R170, R180 | 10 Ω | | 0805 | at the MOSFET's gate, against oscillation |
| R171, R181 | 1k | | 0805 | R_GATE: isolates C_GATE during a fast turn-off |
| R172, R182 | 20.0k | 1% | 0805 | IMON |
| R173 | 20.0k | 1% | 0805 | bring-up limit, through J33 |
| R183 | 2.2k | | 0805 | PWR_OK series resistor (Section 7) |
| C116, C122 | 0.1 µF | 16 V | 0805 | VDD bypass, at pin 2 |
| C117, C123 | 1 µF | 10 V | 0805 | INTVCC (3.1 V), at pin 6. The data sheet requires at least 1 µF. |
| C118, C124 | 0.1 µF | | 0805 | TIMER: 1.2 ms |
| C119, C125 | 47 nF | 25 V | 0805 | C_GATE. GATE reaches about 11.5 V on the 5 V rail. |
| C120 | 0.1 µF | | 0805 | ISET filter. The data sheet asks for it whenever a trace leaves ISET. |
| C121, C126 | 10 µF | 16 V, X7R | 1206 | input, at U64 |
| J33 | 1x2 header and shunt | | 2.54 mm | bring-up limit (Section 9) |
| J34 | 1x3 header | | 2.54 mm | IMON_5V, IMON_3V3, GND |

That's 2 controllers, 2 MOSFETs, 2 sense resistors, 18 small resistors, 11 capacitors and 2 headers.

## 6 Set-points

| | 5 V (U80) | 3.3 V (U81) |
|---|---|---|
| Current limit | 7.5 A (7.1-7.9) | 3.0 A (2.85-3.15) |
| Limit at a dead short (foldback) | 1.9 A (1.4 minimum) | 0.75 A (0.56 minimum) |
| With J33 fitted | 3.75 A (3.35-4.16) | - |
| Time at the limit before latch-off | 1.2 ms | 1.2 ms |
| Turns on above / off below (UV) | 4.50 V / 4.21 V | 3.00 V / 2.81 V |
| Turns off above / back on below (OV) | 5.79 V / 5.70 V | 3.82 V / 3.76 V |
| PG high above / low below | 4.51 V / 4.46 V | 2.99 V / 2.95 V |
| Limit folds back below | 2.20 V | 1.46 V |
| IMON at J34 | 0.267 V per amp (2.0 V at the limit) | 0.667 V per amp (2.0 V at the limit) |
| Turn-on ramp | 0.51 V/ms, about 10 ms | 0.51 V/ms, about 6.5 ms |
| Drop at full load | 21 mV at 5 A (Q1 2.2 mΩ max + R164 2 mΩ), plus copper | 22 mV at 3 A |

The UV, OV and PG thresholds are 2% parts, so with 1% resistors each lands within about 3% of its nominal value. The OV cut-offs sit above the ATX's ±5% tolerance (5.25 V and 3.465 V), and well below its own OVP (up to 7.0 V and 4.3 V).

**Equations** (LTC4218 data sheet, Rev H):
* Current limit = 15 mV / R_SENSE (14.25-15.75 mV). It folds back linearly to 3.75 mV as FB falls from 0.6 V to 0. With 20k from ISET to GND it's 7.5 mV (6.7-8.33 mV).
* UV: on above 1.235 V x (Ra + Rb + Rc) / (Rb + Rc), off below 1.155 V x the same ratio. Ra is R165 (R175), Rb R166 (R176) and Rc R167 (R177).
* OV: off above 1.235 V x (Ra + Rb + Rc) / Rc, back on below 1.215 V x the same ratio.
* PG: high above 1.23 V x (Rd + Re) / Re, provided GATE is more than 4.2 V above SOURCE, and low below 1.215 V x the same ratio. Foldback starts at 0.6 V x the ratio. Rd is R168 (R178) and Re R169 (R179).
* Fault time = 12 ms per µF of C_TIMER.
* Inrush current = C_LOAD x 24 µA / C_GATE, and the ramp is 24 µA / C_GATE.
* V_IMON = I_LOAD x R_SENSE x 6.67 µA/mV x R_IMON. The IMON pin works up to 2.4 V (INTVCC - 0.7 V).

**Inrush in practice.**
* **5V:** 109 µF in V4j (49 x 0.1 µF, four 1 µF and C68). J9's 5 V position adds DRAMPOWER's 441 µF.
* **3V3_ATX:** 101 µF, plus the same 441 µF at J9's 3.3 V position.
* **Plus:** the Au's input capacitors and the cards'.
* **Result:** at 0.51 V/ms, 550 µF draws 0.28 A. That's well under even the folded-back limits, so start-up never touches the current limit.

**MOSFET heating.**
* **Normal running:** about 55 mW in Q1 at 5 A.
* **In current limit:** at worst 21 W for the 1.2 ms on the 5 V rail, when the output sits near 2.1 V. On 3.3 V it's 5.5 W. A TO-220 with this die shrugs that off, so no heatsink is needed.

## 7 Power-good, PWR_OK and U65

**Wiring.**
* **The PGs:** both are open-drain, rated to 35 V, and sit on PWROK_ATX at U65 pin 6.
* **R183 (2.2k):** joins U64 pin 8, the supply's PWR_OK, to that net.
* **Result:** U65 sees PWR_OK only when the supply and both protected rails are good. Either PG low holds it low.

Don't put the PGs on U65 pin 11: the firmware drives that pin (PA2) as its power-LED output.

**Why 2.2k.** U65 enables its own pull-up on PA7 ([main.c:511](../firmware/PowerControlModule/main.c#L511)). R183 has to meet two conditions:
* **The supply's low must still read low.** Against a 20k pull-up, a low PWR_OK leaves PA7 at about 0.5 V. That's under the ATtiny's 1.5 V input-low limit (0.3 x VCC).
* **A PG must pull the net low against the supply's high.** With 2.2k, a PG sinks at most about 2.3 mA. The LTC4218 guarantees 0.8 V at 2 mA.

**What the firmware does with it** (firmware/PowerControlModule/main.c; no change needed):
* **Power-on** ([main.c:688](../firmware/PowerControlModule/main.c#L688)): it asserts reset, pulls PS_ON low and waits up to 2 s (PSON_TO_PWROK) for PWR_OK. If PWR_OK doesn't come, it turns the supply off and shows its fault pattern.
* **Running** ([main.c:463](../firmware/PowerControlModule/main.c#L463)): a falling PWR_OK asserts reset and turns PS_ON off. So a trip on either rail shuts the whole ATX supply down. That also clears the LTC4218's latch, which resets at its next power-up.
* **After a trip:** the firmware stays in its "on" state. The first press of the power button finishes the shutdown, and the second powers up again.

**Timing.**
* **The protected rails:** each LTC4218 waits 100 ms (50-150 ms) after its input is valid, ramps for 6-10 ms, then releases PG a few ms later. So the rails are good about 0.12 s after the supply's, and at worst about 0.17 s after.
* **The supply's PWR_OK:** ATX supplies raise it 100-500 ms after their outputs settle. Most of the time it comes last, and the PGs change nothing.
* **The 2 s limit:** the combined PWR_OK arrives well inside it.
* **Reset release:** when U65 releases reset, IOCTRL still holds nSYS_RESET until the FPGA reports DONE, and then for 1024 more clocks ([IOCTRL_REV1.PLD:35](../fpga/ioctrl/IOCTRL_REV1.PLD#L35)).

## 8 What happens when

| Event | What the LTC4218 does | Then |
|---|---|---|
| **Overload** (more than 7.5 A on 5 V, or 3 A on 3.3 V) | holds the current at the limit for 1.2 ms, then turns the MOSFET off and latches; FLT and PG go low | U65 asserts reset and turns the supply off |
| **Short circuit** | pulls the gate down within 1 µs (170 mA), then holds the folded-back current (1.9 A or 0.75 A) for the 1.2 ms and latches off | the same |
| **Input overvoltage** (above 5.79 V or 3.82 V) | turns the MOSFET off with a 250 µA gate pull-down: about 1 ms with C_GATE. It doesn't latch on OV. | PG low: U65 turns the supply off. The ATX's own OVP may latch too. |
| **Brown-out** (input below 4.21 V or 2.81 V, or output below 4.46 V or 2.95 V) | turns off (UV) or reports it (PG) | PG low: U65 turns the supply off |
| **Supply off** (power button, PS_ON high) | loses its supply. The latch clears at the next power-up. | nothing more |

The OV turn-off is about 1 ms, slower than the TPS25983's. That's fine for a supply drifting high, which is what this guards against.

## 9 Bring-up jumper J33 and the current monitor J34

* **J33 on the 5 V rail:** fitted, it puts R173 (20k) from ISET to GND and halves the limit to 3.75 A. Open, the limit is 7.5 A. Fit it for a new board's first power-up, along with J25, and take it off once IMON shows the real draw. The 3.3 V rail has no jumper; its 3 A is already low.
* **J34:** pin 1 is IMON_5V (0.267 V per amp), pin 2 IMON_3V3 (0.667 V per amp), pin 3 GND. Each is a 20k source, which a meter or scope reads directly. Both read 2.0 V at their rail's limit.
* **Trimming the limit:** once the real draw is known, a smaller limit is a sense-resistor change: 3 mΩ gives 5 A on 5 V.

## 10 Layout

* **Placement:** U80, U81, Q1, Q2, R164, R174, C121 and C126 go beside U64. 5V_PSU and 3V3_PSU stay short pours from U64's pins to the sense resistors. The 5V and 3V3_ATX pours start at Q1's and Q2's source pins.
* **Kelvin connections:** take SENSE+ and SENSE− from the inner ends of R164's pads (R174's for U81), as a pair of thin traces to pins 16 and 15. Don't connect them to the pours.
* **Copper:** the data sheet asks for at least 0.02 inch per amp of 1 oz copper, and 0.03 recommended. At 7.5 A that's 3.8 mm minimum and 5.7 mm recommended; on the 3.3 V side, 1.5 and 2.3 mm. 1 oz copper is about 0.5 mΩ per square, so use pours.
* **Q1 and Q2:** the tab is the drain (5V_SNS, 3V3_SNS), so keep other copper and parts clear of it. They need no heatsink. Put R170 (R180) right at the gate pin.
* **Capacitors at their pins:** C117 and C123 (INTVCC) closest, then C116 and C122 (VDD), C118 and C124 (TIMER), and C120 (ISET). ISET has a 20k source impedance and picks up noise, so keep the trace to R173 and J33 short.
* **Silkscreen:**
  * J33: "5V LIMIT: FIT 3.75A / OPEN 7.5A".
  * J34: "IMON 5V 0.27V/A", "IMON 3V3 0.67V/A", "GND".

## 11 Firmware notes (nothing changed)

* **[main.c:150](../firmware/PowerControlModule/main.c#L150):** `PWR_OK()` tests `1 << PWR_OK_PIN` (the PINA register's value) instead of `1 << PWR_OK_BIT`. As XC8 compiles it, it reads "PWR_OK high and the power button released", so it works, as V3 shows ([HowToBuild.md](HowToBuild.md) 1.4). It only matters if the button is held for about 2 s at switch-on. With the eFuse PGs on PWR_OK, the behaviour is the same.
* **[main.c:722](../firmware/PowerControlModule/main.c#L722):** reset is released as soon as PWR_OK rises. PWROK_TO_RESET's 150 ms only delays the switch to monitoring, though the comment at [main.c:41](../firmware/PowerControlModule/main.c#L41) describes a 150 ms hold. It's harmless on V4, because IOCTRL holds reset until the FPGA's DONE (Section 7).
* **U65 pin 11 (PA2):** the firmware's power-LED output is unconnected on V4j. Its power-up blink and its fault pattern after a trip aren't visible. Before wiring an LED there, note that `LED_POWER_SET` never drives the pin low: it switches between driven high and input with pull-up.

## 12 Trying it first

The V4 board takes +5V and 3V3 from U64 straight into its planes, so the circuit can't be added to it. It can be tried without touching either board:
* **An ATX pass-through adapter:** a small board with a 24-pin socket for the supply's plug, and a 24-pin plug into U64. It carries everything in Sections 3-5.
  * **Through the protection:** +5V and +3.3V, through U80/Q1 and U81/Q2.
  * **Straight through:** +12 V, -12 V, +5VSB, PS_ON and GND.
  * **Pin 8:** through R183, with both PGs on the board side, which is U65 pin 6 on the main board.
  * **Result:** U65 sees exactly what Section 7 describes. The adapter works on V3 too, which has the same supply connector and U65 wiring.
* **A bench test** with an electronic load or power resistors, which checks:
  * the trip current (7.5 A, and 3.75 A with J33);
  * the 1.2 ms timer and the latch;
  * the overvoltage cut-off, by raising a bench supply past 5.79 V;
  * the start-up ramp and IMON's scale.

## 13 Open questions

1. Keep J33, or fit a fixed 7.5 A?
2. Is 3 A right for 3.3 V? It carries the DRAM-side 74LVC parts, and the SIMMs when J9 is at 3.3 V (well under 1 A on average, NextPCB 5). IMON will show.
3. Fix [main.c:150](../firmware/PowerControlModule/main.c#L150)? It works as compiled, so this is optional.

## Sources

* LTC4218: [product page](https://www.analog.com/en/products/ltc4218.html) and [data sheet, Rev H](https://www.analog.com/media/en/technical-documentation/data-sheets/4218fh.pdf). Pins, thresholds, timer, IMON, inrush, layout.
* [LTC4361](https://www.analog.com/en/products/ltc4361.html) and [LTC4224](https://www.analog.com/en/products/ltc4224.html) product pages.
* CSD18536KCS: [product page](https://www.ti.com/product/CSD18536KCS) and [data sheet](https://www.ti.com/document-viewer/CSD18536KCS/datasheet).
* [ATX OVP limits (Tom's Hardware)](https://www.tomshardware.com/reviews/power-supplies-101%2C4193-21.html).
* [MAX17562](https://www.analog.com/en/products/max17562.html), [TPS25983 data sheet](https://www.ti.com/document-viewer/TPS25983/datasheet) and [Littelfuse 1206L600SL](https://www.littelfuse.com/products/fuses-overcurrent-protection/polyswitch-resettable-pptc-devices/surface-mount-polyswitch-resettable-pptc-devices/low-rho-smd/1206l600sl), for the options turned down.

## History

| Version | Date | Change |
|---|---|---|
| 1.0 | 29 Nov 2026 | First version: LTC4218 on each rail, PGs into PWR_OK, values for V4j. |
| 1.1 | 29 Nov 2026 | Adopted (Jeff): in NextPCB v1.11, Section 12, and in PCBtodo Sections 1, 2 and 4. The "adopt it?" question is gone. |
| 1.2 | 29 Nov 2026 | Not on V4 after all. The board was ordered without it, and Jeff will try it first (NextPCB 1.12), so it's out of PCBtodo again. New Section 12 on trying it; the open questions move to 13. |
| 1.3 | 10 Dec 2026 | Section 11: main.c line 150 works as XC8 compiles it, so the note no longer says V3 must run a different build. Section 13's question 3 is now optional. |
