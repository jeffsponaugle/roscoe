# Roscoe V4: schematic to-do

**What's left after the V4i review** (`schematic/RoscoeMainboardV4i`, netlist and PDF exported 28 Nov 2026 at 8:05 AM), checked against [NextPCB.md](NextPCB.md) v1.9. Only open items are listed. Tick them off as they're done. Nothing here blocks layout. [PCBnetmap.md](PCBnetmap.md) describes V4i, and holds the map from NextPCB's part names to the schematic's.

## 1 Circuit

- [ ] **Delete R12** (BUSDRVR sheet) with its nEXP_CACHE_CTRL label. Slot pin A28 is no longer connected, so R12 pulls up a net with nothing else on it. It's harmless, but it's a part with nothing to do.

## 2 Parts list

- [ ] **The bulk capacitors' voltage rating.** These 1206 capacitors are:
  * 100 uF: C20, C22-C24, C67 and C68;
  * 10 uF: C25, C69-C71 and C82.

  Ceramics lose much of their capacitance under DC bias. C68 sits on +5V, and so do C20, C22-C25 and C69-C71 when J9 is set for 5 V SIMMs. A 6.3 V 100 uF can lose most of its capacitance at 5 V. Buy 10 V parts where they're made in 1206, and check each part's DC-bias curve.

## 3 Labels and names

These don't change the circuit.

- [ ] **RTC sheet:** U33's body still says "DS12877". That text belongs to the symbol, so change it in the component editor.
- [ ] **Optional: net and pin names that match NextPCB.**
  * DEV_CODE0-3, nDEV_EN and FPGA_DONE (now F_DEVCODE0-3, F_nDEV_EN and F_FPGA_DONE);
  * nEXP_IRQ1-3 (now nEXP_INT3A, 3B and 2A);
  * the slot connector's pin names of NextPCB 8. The symbol still has the CPLD-era names (EXP_BC_CPLD1, EXP_DM_CPLD1, EXP_n8BDEVCS and so on).

## 4 At layout (NextPCB 9 and 11)

- [ ] **The upside-down Br:**
  * the mirrored pattern: Bank A and Control on the left, Bank B on the right, pin 1 at J7-1;
  * the four mounting holes;
  * parts under the Br clear of the DF40 receptacles. The 1206 capacitor footprint allows parts up to 1.9 mm tall;
  * the socket and spacer heights;
  * USB-C access with the Au on top;
  * a 3D check in DipTrace.
- [ ] **The clock.** Keep a quiet zone around Br pin 22. U71's traces from pins 7-9 should leave J7 on the far side from it.
- [ ] **Placement:**
  * the input translators at the Br's headers, over solid ground, with C82 (10 uF) beside them;
  * U59-U61 and the address muxes by the SIMM sockets, with R147-R149 right at the mux outputs;
  * U29-U32 as close to the SIMM sockets as they'll go, with the data lines over solid ground and clear of RAS, CAS and WE (NextPCB 5);
  * R154-R161 right at U39's and U42's outputs;
  * IOCTRL near the IDE buffers and the RTC;
  * U68 next to the 68882;
  * U43 by the control headers;
  * U71 just outside the Br's outline.
- [ ] **Supply copper.** The pours or planes for 5V, 3V3_ATX, +3V3_FPGA, DRAMPOWER and 5VALWAYSON follow their nets and don't touch.
- [ ] **The SIMM supply.** Run wide copper from J9 to the sockets' VCC pins. Spread C20 and C22-C24 (100 uF) along it, and C25 and C69-C71 (10 uF), with a 10 uF beside each pair of sockets (NextPCB 5).
- [ ] **Decoupling.** Put each 0.1 uF next to its part:
  * **3V3_ATX:** C26, C27, C58-C60 and C72-C76, for U26, U27, U72, U29-U32 and U59-U61;
  * **+3V3_FPGA:** C77-C80 and C111-C115, for U12, U14-U17, U43-U45 and U58;
  * **+5V:** 55 are drawn: C11 on the BIOS sheet, by U3, and 54 on the SUPPORT sheet. 43 are needed, and the 12 spares fill out the 68030, the 68882 and the slots, which places all 55:

    | Parts | Needed | With the spares |
    |---|---|---|
    | U1, U3, U7, U9, U10, U13, U33-U42, U49-U57, U62, U63, U68 and Y1 (one VCC pin each) | 29 | 29 |
    | U2, the 68030 (10 VCC pins) | 5, one per pair | 10, one per pin |
    | U22, the 68882 (8 VCC pins; SIZE and A0 are tie-highs) | 4, one per side | 8, one per pin |
    | U11, IOCTRL | 4 | 4 |
    | U6, the SRAM riser connector | 1 | 1 |
    | U46-U48, the slots | 0 | 3, one per slot |
    | **Total** | **43** | **55** |

  Put C67 (100 uF, 3V3_ATX) by U29-U32, and C68 (100 uF, +5V) by the slots. The six 1 uF (C2, C3, C16-C19) stay as drawn.
- [ ] **If the second address-mux set fits** (NextPCB 5), give it new reference designators: NextPCB's U71-U73 clash with U71, the spare-pin header, and U72, a first-set mux. Its nets are DRAM2_AM0-AM11 and DRAM2_A0-A11, for sockets 3 and 4.
- [ ] **Silkscreen** (NextPCB 9):
  * **J9:** "3.3V" and "5V" at its two positions, and "SIMM VCC: check the chips first";
  * **J25:** "HOLD RESET";
  * **U71:** "FPGA 3.3V ONLY", and the pod names CLK1, CLK2, D0-D6 and GND;
  * **by the Au:** "Qwiic: leave unplugged";
  * **J3 (RAMSIZE) and J21 (RIA/BOOTSEL):** a note that each always needs a shunt. Without one, DRAMMUXSHUFFLE (U26 pin 2) or the UART's /RIA floats;
  * **D17 and D16:** "IDE1" and "IDE2";
  * **J14:** IOCTRL's pins, 22 and 31.

## 5 Optional

- [ ] **22 ohm on IDE DA0-DA2** (NextPCB 7.1), left off for now. U39 pins 11, 12 and 13 run straight to J4 pins 35, 33 and 36, and U42's to J6. That's six resistors, at U39's and U42's outputs beside R154-R161. A drive reads DA0-DA2 only during a strobe, by which time they've settled.
- [ ] **22 ohm on the DRAM data lines, if the layout has room** (NextPCB 5).
  * **Parts:** eight 4-resistor arrays, the same YC124 as R147-R149.
  * **Where:** between U29-U32's A side (pins 2-9) and DRAM_D0-D31, within about 1 cm of the 245s.
  * **Names:** the nets between them are DRAM_DB0-DB31.
  * **Why:** they add overshoot margin for 3.3 V SIMMs. Timing doesn't need them.
- [ ] **The other 12 IOCTRL pull-ups** (NextPCB 4.7). D15 covers them, so they matter only if the board is powered with IOCTRL blank and J25 off.
