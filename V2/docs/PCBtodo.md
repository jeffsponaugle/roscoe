# Roscoe V4: schematic to-do

**What's left after the V4j review** (`schematic/RoscoeMainboardV4j`, netlist and PDF exported 29 Nov 2026 at 11:26 AM), checked against [NextPCB.md](NextPCB.md) v1.11. Only open items are listed. Tick them off as they're done. Section 1 adds a circuit, the supply protection, so draw it before laying out the area around U64. Nothing else blocks layout. [PCBnetmap.md](PCBnetmap.md) describes V4j, and holds the map from NextPCB's part names to the schematic's.

## 1 Circuit

- [ ] **The supply protection** (NextPCB 12). [PowerSupply.md](PowerSupply.md) has the whole design, with its drawing. On the POWER sheet:
  * U80 and U81 (LTC4218CGN#PBF), Q1 and Q2 (CSD18536KCS, TO-220), R164-R183, C116-C126, J33 and J34, as drawn in [PowerSupply_schematic.svg](PowerSupply_schematic.svg). PowerSupply.md Section 4 lists every pin, and Section 5 every value;
  * U64's +5V pins (4, 6, 21, 22, 23) to 5V_PSU, its +3.3V pins (1, 2, 12, 13) to 3V3_PSU, and pin 8 to PWROK_PSU, all new nets. 5V and 3V3_ATX then start at Q1's and Q2's sources;
  * both PG pins (U80 and U81 pin 10) on PWROK_ATX, with R183 (2.2K) from PWROK_PSU;
  * check that U64's symbol doesn't tie its pins to 5V by itself, as the SIMM symbol did.

## 2 Parts list

- [ ] **The bulk capacitors' voltage rating.** These 1206 capacitors are:
  * 100 uF: C20, C22-C24, C67 and C68;
  * 10 uF: C25, C69-C71 and C82.

  Ceramics lose much of their capacitance under DC bias. C68 sits on +5V, and so do C20, C22-C25 and C69-C71 when J9 is set for 5 V SIMMs. A 6.3 V 100 uF can lose most of its capacitance at 5 V. Buy 10 V parts where they're made in 1206, and check each part's DC-bias curve.
- [ ] **The 22 ohm arrays' value.** R12, R147 and R148 (YC324-JK-0722RL) have an empty value field, so the BOM shows no resistance for them. Set it to 22.
- [ ] **The sense resistors' part numbers.** R164 (2 milliohm) and R174 (5 milliohm) are 2512, 1%, 1 W metal strip. Vishay's WSL2512R0020FEA and WSL2512R0050FEA follow its naming scheme, but neither turned up in a listing. Confirm them when ordering, or pick another 1 W metal-strip part.

## 3 Labels and names

These don't change the circuit.

- [ ] **RTC sheet:** U33's body still says "DS12877". That text belongs to the symbol, so change it in the component editor.
- [ ] **DRAMCTRL sheet: the note beside U29-U32** still describes V3. It says their output enable is grounded, DIR is held at GND, and nDRAM_DATA_EN comes from the Bus Control CPLD. On V4, /OE is nDRAM_BUF_OE from the FPGA (through U60), and DIR is CPU_RW: high for reads (DRAM to CPU), low for writes.
- [ ] **Optional: net and pin names that match NextPCB.**
  * DEV_CODE0-3, nDEV_EN and FPGA_DONE (now F_DEVCODE0-3, F_nDEV_EN and F_FPGA_DONE);
  * nEXP_IRQ1-3 (now nEXP_INT3A, 3B and 2A);
  * DRAM_AM0-AM11 for the mux outputs, between U26, U72 and U27 and their arrays. V4j leaves them unnamed (V4i called them DRAM_MA0-MA11);
  * the slot connector's pin names of NextPCB 8. The symbol still has the CPLD-era names (EXP_BC_CPLD1, EXP_DM_CPLD1, EXP_n8BDEVCS and so on).

## 4 At layout (NextPCB 9, 11 and 12)

- [ ] **The upside-down Br:**
  * the mirrored pattern: Bank A and Control on the left, Bank B on the right, pin 1 at J7-1;
  * the four mounting holes;
  * parts under the Br clear of the DF40 receptacles. The tallest capacitors are the 1206 bulk parts, whose footprint allows up to 1.9 mm; the 0.1 uF and 1 uF are 0805 now;
  * the socket and spacer heights;
  * USB-C access with the Au on top;
  * a 3D check in DipTrace.
- [ ] **The clock.** Keep a quiet zone around Br pin 22. U71's traces from pins 7-9 should leave J7 on the far side from it.
- [ ] **Placement:**
  * the input translators at the Br's headers, over solid ground, with C82 (10 uF) beside them;
  * U59-U61 and the address muxes by the SIMM sockets, with each array right at its mux's outputs: R12 at U26, R147 at U72 and R148 at U27;
  * U29-U32 as close to the SIMM sockets as they'll go, with the data lines over solid ground and clear of RAS, CAS and WE (NextPCB 5);
  * R154-R161 right at U39's and U42's outputs;
  * IOCTRL near the IDE buffers and the RTC;
  * U68 next to the 68882;
  * U43 by the control headers;
  * U71 just outside the Br's outline;
  * U80, U81, Q1, Q2, R164, R174, C121 and C126 beside U64.
- [ ] **Supply copper.** The pours or planes for 5V_PSU, 3V3_PSU, 5V, 3V3_ATX, +3V3_FPGA, DRAMPOWER and 5VALWAYSON follow their nets and don't touch. 5V and 3V3_ATX start at Q1's and Q2's source pins.
- [ ] **The supply protection** (PowerSupply.md 10):
  * Kelvin traces from the inner ends of R164's and R174's pads to their controller's SENSE+ (pin 16) and SENSE− (pin 15), not from the pours;
  * the 7.5 A path in pours, or in traces at least 3.8 mm wide (5.7 mm recommended), and 1.5 mm (2.3 mm) on the 3.3 V side;
  * Q1's and Q2's tabs are their drains, so keep other copper clear of them. They need no heatsink;
  * C117 and C123 (INTVCC) right at pin 6, then C116 and C122 (VDD), C118 and C124 (TIMER), and C120 (ISET), with a short trace on to R173 and J33. R170 and R180 go right at the MOSFETs' gates.
- [ ] **The SIMM supply.** Run wide copper from J9 to the sockets' VCC pins (10, 30 and 59 on each). Spread C20 and C22-C24 (100 uF) along it, and C25 and C69-C71 (10 uF), with a 10 uF beside each pair of sockets (NextPCB 5). Put two of the 0.1 uF (C38 and C51-C57) at each socket's VCC pins.
- [ ] **Decoupling.** Put each 0.1 uF next to its part:
  * **3V3_ATX:** C26, C27, C58-C60 and C72-C76, for U26, U27, U72, U29-U32 and U59-U61;
  * **+3V3_FPGA:** C77-C80 and C111-C115, for U12, U14-U17, U43-U45 and U58;
  * **+5V:** 49 are drawn:
    * C11 on the BIOS sheet, by U3;
    * C2 and C3 beside Y1 on the SUPPORT sheet;
    * 46 in SUPPORT's two banks.

    43 are needed. That leaves 6 spares: C3 already doubles up Y1's, and the other 5 bring the 68030 to one per VCC pin, which places all 49:

    | Parts | Needed | With the spares |
    |---|---|---|
    | U1, U3, U7, U9, U10, U13, U33-U42, U49-U57, U62, U63, U68 and Y1 (one VCC pin each) | 29 | 30 (Y1 has C2 and C3) |
    | U2, the 68030 (10 VCC pins) | 5, one per pair | 10, one per pin |
    | U22, the 68882 (8 VCC pins; SIZE and A0 are tie-highs) | 4, one per side | 4 |
    | U11, IOCTRL | 4 | 4 |
    | U6, the SRAM riser connector | 1 | 1 |
    | **Total** | **43** | **49** |

  Put C67 (100 uF, 3V3_ATX) by U29-U32, and C68 (100 uF, +5V) by the slots. The four 1 uF (C16 on the UART sheet, C17-C19 on POST) stay as drawn.
- [ ] **If the second address-mux set fits** (NextPCB 5), give it new reference designators: NextPCB's U71-U73 clash with U71, the spare-pin header, and U72, a first-set mux. Its nets are DRAM2_AM0-AM11 and DRAM2_A0-A11, for sockets 3 and 4.
- [ ] **Silkscreen** (NextPCB 9):
  * **J9:** "3.3V" and "5V" at its two positions, and "SIMM VCC: check the chips first";
  * **J25:** "HOLD RESET";
  * **U71:** "FPGA 3.3V ONLY", and the pod names CLK1, CLK2, D0-D6 and GND;
  * **by the Au:** "Qwiic: leave unplugged";
  * **J3 (RAMSIZE) and J21 (RIA/BOOTSEL):** a note that each always needs a shunt. Without one, DRAMMUXSHUFFLE (U26 pin 2) or the UART's /RIA floats;
  * **D17 and D16:** "IDE1" and "IDE2";
  * **J14:** IOCTRL's pins, 22 and 31;
  * **J33:** "5V LIMIT: FIT 3.75A / OPEN 7.5A";
  * **J34:** "IMON 5V 0.27V/A", "IMON 3V3 0.67V/A" and "GND".

## 5 Optional

- [ ] **22 ohm on IDE DA0-DA2** (NextPCB 7.1), left off for now. U39 pins 11, 12 and 13 run straight to J4 pins 35, 33 and 36, and U42's to J6. That's six resistors, at U39's and U42's outputs beside R154-R161. A drive reads DA0-DA2 only during a strobe, by which time they've settled.
- [ ] **22 ohm on the DRAM data lines, if the layout has room** (NextPCB 5).
  * **Parts:** eight 4-resistor arrays: the YC324 of R12, R147 and R148, or the smaller YC124 (2.0 x 1.0 mm) if room is short.
  * **Where:** between U29-U32's A side (pins 2-9) and DRAM_D0-D31, within about 1 cm of the 245s.
  * **Names:** the nets between them are DRAM_DB0-DB31.
  * **Why:** they add overshoot margin for 3.3 V SIMMs. Timing doesn't need them.
- [ ] **The other 12 IOCTRL pull-ups** (NextPCB 4.7). D15 covers them, so they matter only if the board is powered with IOCTRL blank and J25 off.
