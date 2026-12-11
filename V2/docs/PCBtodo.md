# Roscoe V4: schematic to-do

**What's left after the V4Final review** (`schematic/RoscoeMainboardV4Final`, netlist and PDF exported 29 Nov 2026 at 7:30 PM), checked against [NextPCB.md](NextPCB.md) v1.14. V4Final has V4j's signals, except that the IDE byte lanes are swapped (NextPCB 6), and it drops eight 0.1 uF. Only open items are listed. Tick them off as they're done. **The V4 PCB was ordered on 29 Nov 2026** from V4Final (`RoscoeV4PCBFinal`, Gerbers in `schematic/RoscoeV4PCBFinal_gerber.zip`), with none of the optional parts, so Section 3's layout items can now only be checked on the boards. [PCBnetmap.md](PCBnetmap.md) describes V4Final, and holds the map from NextPCB's part names to the schematic's. Fixes found while building the board, such as the LED resistors, are in [SchematicFixes.md](SchematicFixes.md).

## 1 Parts list

- [ ] **The bulk capacitors' voltage rating.** These 1206 capacitors are:
  * 100 uF: C20, C22-C24, C67 and C68;
  * 10 uF: C25, C69-C71 and C82.

  Ceramics lose much of their capacitance under DC bias. C68 sits on +5V, and so do C20, C22-C25 and C69-C71 when J9 is set for 5 V SIMMs. A 6.3 V 100 uF can lose most of its capacitance at 5 V. Buy 10 V parts where they're made in 1206, and check each part's DC-bias curve.
- [ ] **The 22 ohm arrays' value.** R12, R147 and R148 (YC324-JK-0722RL) have an empty value field, so the BOM shows no resistance for them. Set it to 22.

## 2 Labels and names

These don't change the circuit.

- [ ] **RTC sheet:** U33's body still says "DS12877". That text belongs to the symbol, so change it in the component editor.
- [ ] **DRAMCTRL sheet: the note beside U29-U32** still describes V3. It says their output enable is grounded, DIR is held at GND, and nDRAM_DATA_EN comes from the Bus Control CPLD. On V4, /OE is nDRAM_BUF_OE from the FPGA (through U60), and DIR is CPU_RW: high for reads (DRAM to CPU), low for writes.
- [ ] **Optional: net and pin names that match NextPCB.**
  * DEV_CODE0-3, nDEV_EN and FPGA_DONE (now F_DEVCODE0-3, F_nDEV_EN and F_FPGA_DONE);
  * nEXP_IRQ1-3 (now nEXP_INT3A, 3B and 2A);
  * DRAM_AM0-AM11 for the mux outputs, between U26, U72 and U27 and their arrays. V4Final leaves them unnamed (V4i called them DRAM_MA0-MA11);
  * the slot connector's pin names of NextPCB 8. The symbol still has the CPLD-era names (EXP_BC_CPLD1, EXP_DM_CPLD1, EXP_n8BDEVCS and so on).

## 3 At layout (NextPCB 9 and 11)

- [ ] **The rerouted board** (RoscoeV4PCBFinal, 7:30 PM). The IDE swap went in by rerouting the whole board: every pad is where it was, but the copper and vias are all new. Before the fab uses the new Gerbers, run DipTrace's design-rule check, net-connectivity check and comparison with the schematic.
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
  * U71 just outside the Br's outline.
- [ ] **Supply copper.** The pours or planes for 5V, 3V3_ATX, +3V3_FPGA, DRAMPOWER and 5VALWAYSON follow their nets and don't touch.
- [ ] **The SIMM supply.** Run wide copper from J9 to the sockets' VCC pins (10, 30 and 59 on each). Spread C20 and C22-C24 (100 uF) along it, and C25 and C69-C71 (10 uF), with a 10 uF beside each pair of sockets (NextPCB 5). Put two of the 0.1 uF (C38 and C51-C57) at each socket's VCC pins.
- [ ] **Decoupling: check it on the boards.** V4Final dropped eight 0.1 uF: C26, C32, C34, C37, C41, C42, C87 and C112. Each 0.1 uF should sit next to its part. +3V3_FPGA is checked: U44 is the part without one ([SchematicFixes.md](SchematicFixes.md) 3). Still to check:
  * **3V3_ATX:** C27, C58-C60 and C72-C76, nine for ten parts (U26, U27, U72, U29-U32 and U59-U61). Unless two parts share one, a part lost its own with C26.
  * **+5V:** 43 are drawn: C11 on the BIOS sheet by U3, and 42 on SUPPORT, including C2 and C3 beside Y1. That's exactly the 43 needed, as long as C2 and C3 aren't both at Y1:

    | Parts | Needed |
    |---|---|
    | U1, U3, U7, U9, U10, U13, U33-U42, U49-U57, U62, U63, U68 and Y1 (one VCC pin each) | 29 |
    | U2, the 68030 (10 VCC pins) | 5, one per pair |
    | U22, the 68882 (8 VCC pins; SIZE and A0 are tie-highs) | 4, one per side |
    | U11, IOCTRL | 4 |
    | U6, the SRAM riser connector | 1 |
    | **Total** | **43** |

  A part left without a 0.1 uF of its own gets one added at assembly, as close to its VCC pin as it will go. C67 (100 uF, 3V3_ATX) should be by U29-U32, and C68 (100 uF, +5V) by the slots. The four 1 uF (C16 on the UART sheet, C17-C19 on POST) are as drawn.
- [ ] **Silkscreen** (NextPCB 9):
  * **J9:** "3.3V" and "5V" at its two positions, and "SIMM VCC: check the chips first";
  * **J25:** "HOLD RESET";
  * **U71:** "FPGA 3.3V ONLY", and the pod names CLK1, CLK2, D0-D6 and GND;
  * **by the Au:** "Qwiic: leave unplugged";
  * **J3 (RAMSIZE) and J21 (RIA/BOOTSEL):** a note that each always needs a shunt. Without one, DRAMMUXSHUFFLE (U26 pin 2) or the UART's /RIA floats;
  * **D17 and D16:** "IDE1" and "IDE2";
  * **J14:** IOCTRL's pins, 22 and 31.
