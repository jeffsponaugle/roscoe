# Roscoe V4i: net map

**Generated 28 Nov 2026 from `schematic/RoscoeMainboardV4i.net`** (exported 8:05 AM). Every signal net, by sheet: what drives it, what reads it, its pull-up or pull-down, any series resistor, and the sweep's verdict. A net that runs through a series resistor (33 ohm into the FPGA, 15 ohm on RAS/CAS, 22 ohm on the address arrays, clocks and IDE strobes, and the IDE LEDs' 470 ohm) is one row, with both names. Power and ground nets are left out. What's still to do is in [PCBtodo.md](PCBtodo.md).

**How it was checked.**
* **Directions:** every pin has one, from the part's data sheet or its logic family: the 68030, 68882, DS12887, ST16C2550, SST39SF040, the SRAM riser, the SIMMs, IOCTRL (from its PLD), the Br (from `fpga/BrWide_pinlist.csv`), and the off-board side of the IDE, slot and ATX connectors.
* **Per net:** driver count, push-pull outputs fighting, inputs with no driver and no pull, inputs set only by a button or jumper (which float while it's open), open-drain lines with no pull-up, and nets that reach nothing but a probe pin.
* **Levels:** every driver against every load. A 3.3 V or TTL-level high into a 5 V CMOS (AC, AHC, HC) input is flagged, and so is any 5 V reaching a 3.3 V-only pin.
* **Supplies:** read from the netlist. The rails are 5V (the +5V symbol), 3V3_ATX, +3V3_FPGA, 5VALWAYSON, and DRAMPOWER for the SIMM sockets (from J9). Every IC's supply pins sit on their intended rail, and each pull resistor's rail below is the net its far end sits on.

**Verdicts:** 509 signal nets; 9 flagged, listed first, each with a note where it's expected. **ok** means a driver (or a pull for a static line), at least one load, and levels that work.

**Table columns:** *Driven by* holds outputs, three-state and open-drain pins, and the off-board side of connectors (a card, a drive). *Read by* holds inputs. Bidirectional pins (data buses) appear in both.

## NextPCB names on the V4i schematic

| NextPCB | V4i schematic | Notes |
|---|---|---|
| Rails +5V (VCC), 3V3, 3V3_FPGA, VDRAM | 5V, 3V3_ATX, +3V3_FPGA, DRAMPOWER | net names; the +5V symbol makes a net called 5V |
| J32, the Br Wide | J13 |  |
| U_IN1-U_IN6 | U12, U14, U15, U16, U17, U43 | 33 ohm: R71-R105 and R3, R7, R16, R17; 1K: R106; 100 ohm: R107-R114 |
| U_CLK | U44 | 33 ohm: R2 |
| U_DATA | U45 | 33 ohm: R115-R122 |
| 10 uF on 3V3_FPGA (3) | C82 |  |
| U_CPU | U58 |  |
| U_DRAM1, U_DRAM2, U_DRAM3 | U59, U60, U61 | 15 ohm: R123-R134; 0 ohm (WE): R135, R136 |
| U_MEM1, U_MEM2 | U62, U63 |  |
| U_FPUCS | U68 |  |
| U74, the spare-pin header | U71 |  |
| RN1-RN5, RN6 | R137-R141, R142 | YC358TJK-0710KL, 10K bussed (T-type: common on pins 5 and 10, tied inside) |
| Address muxes U26, U27, U28 | U26, U72, U27 | U72 does NextPCB's U27 (bits 4-7), and U27 its U28 (bits 8-11) |
| DRAM_AM0-AM11, the mux outputs (5) | DRAM_MA0-MA11 | between the muxes and R147-R149 |
| RN7, RN8, RN9 | R147, R148, R149 | YC124-FR-0722RL, 22 ohm isolated (pairs 1-8, 2-7, 3-6, 4-5), at U26, U72 and U27 |
| AS, R/W pull-ups; DONE pull-down; RTC_A_SEL pull-down | R145, R144; R143; R146 |  |
| IOCTRL's four required pull-ups (4.7) | R1, R20, R21, R22 | on nCPU_RD, nIDE1_BUFFER_EN, nIDE2_BUFFER_EN and RTC_D_SEL |
| Slot IRQ pull-ups (Sections 6 and 8) | R58, R18, R19 | R58 is drawn on the BUSDRVR sheet, R18 and R19 on the IOCTL sheet |
| Clock series resistors (7.1) | R150, R151 | 22 ohm, at U1 pins 8 and 4 |
| Reset- and power-button pull-ups (7.1) | R152, R153 | 10K to 5VALWAYSON |
| IDE CSEL jumpers (7.1) | J10 (IDE1), J1 (IDE2) |  |
| IDE series resistors (7.1) | R154-R157 (IDE1), R158-R161 (IDE2) | 22 ohm on /IOW, /IOR, /CS0 and /CS1, at U39's and U42's outputs; the nets on U39's and U42's side are IDE1_IOW, IDE1_IOR, IDE1_CS0, IDE1_CS1 and IDE2's |
| IDE activity LEDs (7.1) | D17 with R163 (IDE1, J4), D16 with R162 (IDE2, J6) | 470 ohm; DASP nets IDE1_ACT and IDE2_ACT |
| IOCTLPROBE, the header on IOCTRL's spare pins 22 and 31 (4.6, 9) | J14 | not the Br's J14 |
| The reset diode | D15 |  |
| PROGRAM_B header | J8 |  |
| The VDRAM jumper | J9 | one for all four sockets |

## Flagged nets

| Net | Driven by | Read by | Series, pulls, LEDs, headers | Verdict |
|---|---|---|---|---|
| DRAMMUXSHUFFLE | - | U26 1I0 | J3 | NO PULL: floats while J3 is open (J3 (RAMSIZE) picks CPU_A13 or CPU_A25: always fit its shunt) |
| IDE1_ACT / Net_39 | J4 /ACT | - | series R163 470; D17 | open-drain, no pull-up (IDE1's activity LED: R163 and D17 pull DASP up to +5V, which the sweep doesn't count as a pull-up) |
| IDE2_ACT / Net_38 | J6 /ACT | - | series R162 470; D16 | open-drain, no pull-up (IDE2's activity LED: R162 and D16 pull DASP up to +5V, which the sweep doesn't count as a pull-up) |
| Net_451 | - | U11 TCK | J11 | NO PULL: floats while J11 is open (harmless: TMS has its pull-up (R57), so stray TCK edges only hold IOCTRL's TAP in reset, as on V3) |
| PWROK_ATX | U64 PWR_OK | U65 PWR_OK |  | LEVEL: U65 (POWER_CONTROLLER) needs a CMOS high (a TTL-level output into a CMOS input, unchanged since V3; ATX supplies drive PWR_OK near 5 V) |
| UARTA_RIA | - | U36 /RIA | J21 | NO PULL: floats while J21 is open (J21 (RIA/BOOTSEL) ties it to GND or to R301: always fit its shunt) |
| UARTOSCPD | U36 XTAL2 | - | R4 2k to 5V | unused output (the UART's XTAL2 output, with R4 as on V3; the UART's clock comes from the oscillator on XTAL1) |
| nEXP_CACHE_CTRL | - | - | R12 10k to 5V | unused net: only R12 (V4i disconnected slot pin A28, so R12 pulls up nothing: delete R12 (PCBtodo 1)) |
| nEXP_INT5A | U46 EXP_INT5A, U47 EXP_INT5A, U48 EXP_INT5A | - | R59 10k to 5V | unused output (an unused slot line, bussed to every slot with R59's pull-up (NextPCB 8)) |

## Sheet SUPPORT

| Net | Driven by | Read by | Series, pulls, LEDs, headers | Verdict |
|---|---|---|---|---|
| CLK_OUTPUT | Y1 OUT | U1 2A, U1 4A |  | ok |
| CPU_CLK / Net_13 | U1 4Y | U11 CPU_CLK, U2 CLK, U22 CLK, U44 A | series R150 22; U70, U8 | ok |
| EBUS_CPU_CLK / Net_30 | U1 2Y | U46 EXP_CPU_CLK, U47 EXP_CPU_CLK, U48 EXP_CPU_CLK | series R151 22 | ok |
| EXTRAPU1 | - | - | R44 10k to 5V; J23 | ok |
| EXTRAPU2 | - | - | R45 10k to 5V; J23 | ok |
| HALT_LED / HALT_LED_SIG | U1 6Y | - | series R6 240; D2 | ok |
| RESET_LED / RESET_LED_SIG | U1 5Y | - | series R5 240; D1 | ok |

## Sheet POST

| Net | Driven by | Read by | Series, pulls, LEDs, headers | Verdict |
|---|---|---|---|---|
| SEG2A_R / Net_6 | U10 Q0 | - | series R28 240; DS2 | ok |
| SEG2B_R / Net_7 | U10 Q1 | - | series R29 240; DS2 | ok |
| SEG2C_R / Net_40 | U10 Q2 | - | series R30 240; DS2 | ok |
| SEG2DP_R / Net_45 | U10 Q7 | - | series R35 240; DS2 | ok |
| SEG2D_R / Net_41 | U10 Q3 | - | series R31 240; DS2 | ok |
| SEG2E_R / Net_42 | U10 Q4 | - | series R32 240; DS2 | ok |
| SEG2F_R / Net_43 | U10 Q5 | - | series R33 240; DS2 | ok |
| SEG2G_R / Net_44 | U10 Q6 | - | series R34 240; DS2 | ok |
| SPARELED1_P / Net_477 | - | - | series R60 240; D13, J12 | ok |
| SPARELED2_P / Net_478 | - | - | series R61 240; D14, J12 | ok |
| Net_14 / Net_22 | U9 Q0 | - | series R13 240; DS1 | ok |
| Net_15 / Net_23 | U9 Q1 | - | series R14 240; DS1 | ok |
| Net_16 / Net_24 | U9 Q2 | - | series R15 240; DS1 | ok |
| Net_17 / Net_25 | U9 Q3 | - | series R23 240; DS1 | ok |
| Net_18 / Net_26 | U9 Q4 | - | series R24 240; DS1 | ok |
| Net_19 / Net_27 | U9 Q5 | - | series R25 240; DS1 | ok |
| Net_20 / Net_28 | U9 Q6 | - | series R26 240; DS1 | ok |
| Net_21 / Net_29 | U9 Q7 | - | series R27 240; DS1 | ok |
| Net_46 / Net_54 | U7 Q0 | - | series R36 240; D3 | ok |
| Net_47 / Net_55 | U7 Q1 | - | series R37 240; D6 | ok |
| Net_48 / Net_56 | U7 Q2 | - | series R38 240; D7 | ok |
| Net_49 / Net_57 | U7 Q3 | - | series R39 240; D8 | ok |
| Net_50 / Net_58 | U7 Q4 | - | series R40 240; D9 | ok |
| Net_51 / Net_59 | U7 Q5 | - | series R53 240; D10 | ok |
| Net_52 / Net_60 | U7 Q6 | - | series R54 240; D11 | ok |
| Net_53 / Net_61 | U7 Q7 | - | series R55 240; D12 | ok |

## Sheet CPU

| Net | Driven by | Read by | Series, pulls, LEDs, headers | Verdict |
|---|---|---|---|---|
| CPU_A0 | U2 A0 | U16 A0, U3 A0, U34 A0, U36 A0, U49 A0 |  | ok |
| CPU_A1 | U2 A1 | U16 A1, U22 A1, U3 A1, U34 A1, U36 A1, U49 A1 |  | ok |
| CPU_A10 | U2 A10 | U12 A2, U27 1I1, U3 A10, U50 A2, U6 A10 |  | ok |
| CPU_A11 | U2 A11 | U12 A3, U27 2I1, U3 A11, U50 A3, U6 A11 |  | ok |
| CPU_A12 | U2 A12 | U12 A4, U27 3I1, U3 A12, U50 A4, U6 A12 |  | ok |
| CPU_A13 | U2 A13 | U12 A5, U27 4I1, U3 A13, U50 A5, U6 A13 | J3 | ok |
| CPU_A14 | U2 A14 | U12 A6, U26 2I0, U3 A14, U50 A6, U6 A14 |  | ok |
| CPU_A15 | U2 A15 | U12 A7, U26 3I0, U3 A15, U50 A7, U6 A15 |  | ok |
| CPU_A16 | U2 A16 | U14 A0, U26 4I0, U3 A16, U51 A0, U6 A16, U68 E2 |  | ok |
| CPU_A17 | U2 A17 | U14 A1, U3 A17, U51 A1, U6 A17, U68 E3, U72 1I0 |  | ok |
| CPU_A18 | U2 A18 | U14 A2, U3 A18, U51 A2, U6 A18, U72 2I0 |  | ok |
| CPU_A19 | U2 A19 | U14 A3, U51 A3, U6 A19, U68 E1, U72 3I0 |  | ok |
| CPU_A2 | U2 A2 | U17 A4, U22 A2, U26 1I1, U3 A2, U34 A2, U36 A2, U49 A2 |  | ok |
| CPU_A20 | U2 A20 | U14 A4, U51 A4, U72 4I0 |  | ok |
| CPU_A21 | U2 A21 | U14 A5, U27 1I0, U51 A5 |  | ok |
| CPU_A22 | U2 A22 | U14 A6, U27 2I0, U51 A6 |  | ok |
| CPU_A23 | U2 A23 | U14 A7, U27 3I0, U51 A7 |  | ok |
| CPU_A24 | U2 A24 | U15 A0, U27 4I0, U52 A0 |  | ok |
| CPU_A25 | U2 A25 | U15 A1, U52 A1 | J3 | ok |
| CPU_A26 | U2 A26 | U15 A2, U52 A2 |  | ok |
| CPU_A27 | U2 A27 | U15 A3, U52 A3 |  | ok |
| CPU_A28 | U2 A28 | U15 A4, U52 A4 |  | ok |
| CPU_A29 | U2 A29 | U15 A5, U52 A5 |  | ok |
| CPU_A3 | U2 A3 | U17 A5, U22 A3, U26 2I1, U3 A3, U34 A3, U49 A3 |  | ok |
| CPU_A30 | U2 A30 | U15 A6, U52 A6 |  | ok |
| CPU_A31 | U2 A31 | U15 A7, U52 A7 |  | ok |
| CPU_A4 | U2 A4 | U22 A4, U26 3I1, U3 A4, U34 A4, U49 A4, U6 A4 |  | ok |
| CPU_A5 | U2 A5 | U26 4I1, U3 A5, U34 A5, U39 A7, U42 A7, U49 A5, U6 A5 |  | ok |
| CPU_A6 | U2 A6 | U3 A6, U34 A6, U39 A6, U42 A6, U49 A6, U6 A6, U72 1I1 |  | ok |
| CPU_A7 | U2 A7 | U3 A7, U34 A7, U39 A5, U42 A5, U49 A7, U6 A7, U72 2I1 |  | ok |
| CPU_A8 | U2 A8 | U12 A0, U3 A8, U50 A0, U6 A8, U72 3I1 |  | ok |
| CPU_A9 | U2 A9 | U12 A1, U3 A9, U50 A1, U6 A9, U72 4I1 |  | ok |
| CPU_D0 | U2 D0, U22 D0, U29 B0, U54 A8, U6 D0 | U2 D0, U22 D0, U29 B0, U54 A8, U6 D0 |  | ok |
| CPU_D1 | U2 D1, U22 D1, U29 B1, U54 A7, U6 D1 | U2 D1, U22 D1, U29 B1, U54 A7, U6 D1 |  | ok |
| CPU_D10 | U2 D10, U22 D10, U30 B2, U55 A6, U6 D10 | U2 D10, U22 D10, U30 B2, U55 A6, U6 D10 |  | ok |
| CPU_D11 | U2 D11, U22 D11, U30 B3, U55 A5, U6 D11 | U2 D11, U22 D11, U30 B3, U55 A5, U6 D11 |  | ok |
| CPU_D12 | U2 D12, U22 D12, U30 B4, U55 A4, U6 D12 | U2 D12, U22 D12, U30 B4, U55 A4, U6 D12 |  | ok |
| CPU_D13 | U2 D13, U22 D13, U30 B5, U55 A3, U6 D13 | U2 D13, U22 D13, U30 B5, U55 A3, U6 D13 |  | ok |
| CPU_D14 | U2 D14, U22 D14, U30 B6, U55 A2, U6 D14 | U2 D14, U22 D14, U30 B6, U55 A2, U6 D14 |  | ok |
| CPU_D15 | U2 D15, U22 D15, U30 B7, U55 A1, U6 D15 | U2 D15, U22 D15, U30 B7, U55 A1, U6 D15 |  | ok |
| CPU_D16 | U2 D16, U22 D16, U31 B0, U38 B1, U41 B1, U56 A8, U6 D16 | U2 D16, U22 D16, U31 B0, U38 B1, U41 B1, U56 A8, U6 D16 |  | ok |
| CPU_D17 | U2 D17, U22 D17, U31 B1, U38 B2, U41 B2, U56 A7, U6 D17 | U2 D17, U22 D17, U31 B1, U38 B2, U41 B2, U56 A7, U6 D17 |  | ok |
| CPU_D18 | U2 D18, U22 D18, U31 B2, U38 B3, U41 B3, U56 A6, U6 D18 | U2 D18, U22 D18, U31 B2, U38 B3, U41 B3, U56 A6, U6 D18 |  | ok |
| CPU_D19 | U2 D19, U22 D19, U31 B3, U38 B4, U41 B4, U56 A5, U6 D19 | U2 D19, U22 D19, U31 B3, U38 B4, U41 B4, U56 A5, U6 D19 |  | ok |
| CPU_D2 | U2 D2, U22 D2, U29 B2, U54 A6, U6 D2 | U2 D2, U22 D2, U29 B2, U54 A6, U6 D2 |  | ok |
| CPU_D20 | U2 D20, U22 D20, U31 B4, U38 B5, U41 B5, U56 A4, U6 D20 | U2 D20, U22 D20, U31 B4, U38 B5, U41 B5, U56 A4, U6 D20 |  | ok |
| CPU_D21 | U2 D21, U22 D21, U31 B5, U38 B6, U41 B6, U56 A3, U6 D21 | U2 D21, U22 D21, U31 B5, U38 B6, U41 B6, U56 A3, U6 D21 |  | ok |
| CPU_D22 | U2 D22, U22 D22, U31 B6, U38 B7, U41 B7, U56 A2, U6 D22 | U2 D22, U22 D22, U31 B6, U38 B7, U41 B7, U56 A2, U6 D22 |  | ok |
| CPU_D23 | U2 D23, U22 D23, U31 B7, U38 B8, U41 B8, U56 A1, U6 D23 | U2 D23, U22 D23, U31 B7, U38 B8, U41 B8, U56 A1, U6 D23 |  | ok |
| CPU_D24 | U2 D24, U22 D24, U3 D0, U32 B0, U35 B8, U36 D0, U37 B1, U40 B1, U45 B0, U57 A8, U6 D24 | U10 D0, U2 D24, U22 D24, U3 D0, U32 B0, U35 B8, U36 D0, U37 B1, U40 B1, U45 B0, U57 A8, U6 D24, U7 D0, U9 D0 |  | ok |
| CPU_D25 | U2 D25, U22 D25, U3 D1, U32 B1, U35 B7, U36 D1, U37 B2, U40 B2, U45 B1, U57 A7, U6 D25 | U10 D1, U2 D25, U22 D25, U3 D1, U32 B1, U35 B7, U36 D1, U37 B2, U40 B2, U45 B1, U57 A7, U6 D25, U7 D1, U9 D1 |  | ok |
| CPU_D26 | U2 D26, U22 D26, U3 D2, U32 B2, U35 B6, U36 D2, U37 B3, U40 B3, U45 B2, U57 A6, U6 D26 | U10 D2, U2 D26, U22 D26, U3 D2, U32 B2, U35 B6, U36 D2, U37 B3, U40 B3, U45 B2, U57 A6, U6 D26, U7 D2, U9 D2 |  | ok |
| CPU_D27 | U2 D27, U22 D27, U3 D3, U32 B3, U35 B5, U36 D3, U37 B4, U40 B4, U45 B3, U57 A5, U6 D27 | U10 D3, U2 D27, U22 D27, U3 D3, U32 B3, U35 B5, U36 D3, U37 B4, U40 B4, U45 B3, U57 A5, U6 D27, U7 D3, U9 D3 |  | ok |
| CPU_D28 | U2 D28, U22 D28, U3 D4, U32 B4, U35 B4, U36 D4, U37 B5, U40 B5, U45 B4, U57 A4, U6 D28 | U10 D4, U2 D28, U22 D28, U3 D4, U32 B4, U35 B4, U36 D4, U37 B5, U40 B5, U45 B4, U57 A4, U6 D28, U7 D4, U9 D4 |  | ok |
| CPU_D29 | U2 D29, U22 D29, U3 D5, U32 B5, U35 B3, U36 D5, U37 B6, U40 B6, U45 B5, U57 A3, U6 D29 | U10 D5, U2 D29, U22 D29, U3 D5, U32 B5, U35 B3, U36 D5, U37 B6, U40 B6, U45 B5, U57 A3, U6 D29, U7 D5, U9 D5 |  | ok |
| CPU_D3 | U2 D3, U22 D3, U29 B3, U54 A5, U6 D3 | U2 D3, U22 D3, U29 B3, U54 A5, U6 D3 |  | ok |
| CPU_D30 | U2 D30, U22 D30, U3 D6, U32 B6, U35 B2, U36 D6, U37 B7, U40 B7, U45 B6, U57 A2, U6 D30 | U10 D6, U2 D30, U22 D30, U3 D6, U32 B6, U35 B2, U36 D6, U37 B7, U40 B7, U45 B6, U57 A2, U6 D30, U7 D6, U9 D6 |  | ok |
| CPU_D31 | U2 D31, U22 D31, U3 D7, U32 B7, U35 B1, U36 D7, U37 B8, U40 B8, U45 B7, U57 A1, U6 D31 | U10 D7, U2 D31, U22 D31, U3 D7, U32 B7, U35 B1, U36 D7, U37 B8, U40 B8, U45 B7, U57 A1, U6 D31, U7 D7, U9 D7 |  | ok |
| CPU_D4 | U2 D4, U22 D4, U29 B4, U54 A4, U6 D4 | U2 D4, U22 D4, U29 B4, U54 A4, U6 D4 |  | ok |
| CPU_D5 | U2 D5, U22 D5, U29 B5, U54 A3, U6 D5 | U2 D5, U22 D5, U29 B5, U54 A3, U6 D5 |  | ok |
| CPU_D6 | U2 D6, U22 D6, U29 B6, U54 A2, U6 D6 | U2 D6, U22 D6, U29 B6, U54 A2, U6 D6 |  | ok |
| CPU_D7 | U2 D7, U22 D7, U29 B7, U54 A1, U6 D7 | U2 D7, U22 D7, U29 B7, U54 A1, U6 D7 |  | ok |
| CPU_D8 | U2 D8, U22 D8, U30 B0, U55 A8, U6 D8 | U2 D8, U22 D8, U30 B0, U55 A8, U6 D8 |  | ok |
| CPU_D9 | U2 D9, U22 D9, U30 B1, U55 A7, U6 D9 | U2 D9, U22 D9, U30 B1, U55 A7, U6 D9 |  | ok |
| CPU_FC0 | U2 FC0 | U16 A4, U68 A0 | U4 | ok |
| CPU_FC1 | U2 FC1 | U16 A5, U68 A1 | U4 | ok |
| CPU_FC2 | U2 FC2 | U16 A6, U68 A2 | U4 | ok |
| CPU_RW | U2 R/W | U11 CPU_RW, U16 A7, U22 R_/W, U29 DIR, U3 /WE, U30 DIR, U31 DIR, U32 DIR, U33 R-/W, U35 DIR, U36 /IOW, U37 DIR, U38 DIR, U40 DIR, U41 DIR, U45 DIR, U53 A0, U6 nWR | R144 10K to 5V; U70 | ok |
| CPU_SIZ0 | U2 SIZ0 | U16 A2, U53 A3 | U70 | ok |
| CPU_SIZ1 | U2 SIZ1 | U16 A3, U53 A4 | U70 | ok |
| nCPU_AS | U2 /AS | U11 nCPU_AS, U17 A0, U22 nAS, U53 A1 | R145 10K to 5V; U70 | ok |
| nCPU_AVEC | - | U2 /AVEC | R49 10K to 5V | static: pull only |
| nCPU_BGACK | - | U2 /BGACK | R11 10k to 5V | static: pull only |
| nCPU_BR | - | U2 /BR | R50 10K to 5V | static: pull only |
| nCPU_CBREQ | U2 /CBREQ | U17 A1 |  | ok |
| nCPU_DS | U2 /DS | U22 nDS |  | ok |
| nCPU_DSACK0 | U22 nDSACK0, U58 1Y0 | U2 /DSACK0 | R51 1K to 5V; U70 | ok |
| nCPU_DSACK1 | U22 nDSACK1, U58 1Y1 | U2 /DSACK1 | R52 1K to 5V; U70 | ok |
| nCPU_HALT | U2 /HALT | U1 6A | R8 10K to 5V; U4 | ok |
| nSYS_RESET | U11 nSYS_RESET, U2 /RESET | U1 5A, U10 MR, U17 A2, U22 nRESET, U33 /RESET, U39 A0, U42 A0, U53 A2, U7 MR, U9 MR | R47 10K to 5V; D15, U70 | ok |
| Net_479 | - | U2 /CDIS | R63 10K to 5V | static: pull only |
| Net_480 | - | U2 /MMUDIS | R62 10K to 5V | static: pull only |

## Sheet DRAM

| Net | Driven by | Read by | Series, pulls, LEDs, headers | Verdict |
|---|---|---|---|---|
| DRAM_D0 | U18 D1, U19 D1, U20 D1, U21 D1, U29 A0 | U18 D1, U19 D1, U20 D1, U21 D1, U29 A0 |  | ok |
| DRAM_D1 | U18 D2, U19 D2, U20 D2, U21 D2, U29 A1 | U18 D2, U19 D2, U20 D2, U21 D2, U29 A1 |  | ok |
| DRAM_D10 | U18 D11, U19 D11, U20 D11, U21 D11, U30 A2 | U18 D11, U19 D11, U20 D11, U21 D11, U30 A2 |  | ok |
| DRAM_D11 | U18 D12, U19 D12, U20 D12, U21 D12, U30 A3 | U18 D12, U19 D12, U20 D12, U21 D12, U30 A3 |  | ok |
| DRAM_D12 | U18 D13, U19 D13, U20 D13, U21 D13, U30 A4 | U18 D13, U19 D13, U20 D13, U21 D13, U30 A4 |  | ok |
| DRAM_D13 | U18 D14, U19 D14, U20 D14, U21 D14, U30 A5 | U18 D14, U19 D14, U20 D14, U21 D14, U30 A5 |  | ok |
| DRAM_D14 | U18 D15, U19 D15, U20 D15, U21 D15, U30 A6 | U18 D15, U19 D15, U20 D15, U21 D15, U30 A6 |  | ok |
| DRAM_D15 | U18 D16, U19 D16, U20 D16, U21 D16, U30 A7 | U18 D16, U19 D16, U20 D16, U21 D16, U30 A7 |  | ok |
| DRAM_D16 | U18 D17, U19 D17, U20 D17, U21 D17, U31 A0 | U18 D17, U19 D17, U20 D17, U21 D17, U31 A0 |  | ok |
| DRAM_D17 | U18 D18, U19 D18, U20 D18, U21 D18, U31 A1 | U18 D18, U19 D18, U20 D18, U21 D18, U31 A1 |  | ok |
| DRAM_D18 | U18 D19, U19 D19, U20 D19, U21 D19, U31 A2 | U18 D19, U19 D19, U20 D19, U21 D19, U31 A2 |  | ok |
| DRAM_D19 | U18 D20, U19 D20, U20 D20, U21 D20, U31 A3 | U18 D20, U19 D20, U20 D20, U21 D20, U31 A3 |  | ok |
| DRAM_D2 | U18 D3, U19 D3, U20 D3, U21 D3, U29 A2 | U18 D3, U19 D3, U20 D3, U21 D3, U29 A2 |  | ok |
| DRAM_D20 | U18 D21, U19 D21, U20 D21, U21 D21, U31 A4 | U18 D21, U19 D21, U20 D21, U21 D21, U31 A4 |  | ok |
| DRAM_D21 | U18 D22, U19 D22, U20 D22, U21 D22, U31 A5 | U18 D22, U19 D22, U20 D22, U21 D22, U31 A5 |  | ok |
| DRAM_D22 | U18 D23, U19 D23, U20 D23, U21 D23, U31 A6 | U18 D23, U19 D23, U20 D23, U21 D23, U31 A6 |  | ok |
| DRAM_D23 | U18 D24, U19 D24, U20 D24, U21 D24, U31 A7 | U18 D24, U19 D24, U20 D24, U21 D24, U31 A7 |  | ok |
| DRAM_D24 | U18 D25, U19 D25, U20 D25, U21 D25, U32 A0 | U18 D25, U19 D25, U20 D25, U21 D25, U32 A0 |  | ok |
| DRAM_D25 | U18 D26, U19 D26, U20 D26, U21 D26, U32 A1 | U18 D26, U19 D26, U20 D26, U21 D26, U32 A1 |  | ok |
| DRAM_D26 | U18 D27, U19 D27, U20 D27, U21 D27, U32 A2 | U18 D27, U19 D27, U20 D27, U21 D27, U32 A2 |  | ok |
| DRAM_D27 | U18 D28, U19 D28, U20 D28, U21 D28, U32 A3 | U18 D28, U19 D28, U20 D28, U21 D28, U32 A3 |  | ok |
| DRAM_D28 | U18 D29, U19 D29, U20 D29, U21 D29, U32 A4 | U18 D29, U19 D29, U20 D29, U21 D29, U32 A4 |  | ok |
| DRAM_D29 | U18 D30, U19 D30, U20 D30, U21 D30, U32 A5 | U18 D30, U19 D30, U20 D30, U21 D30, U32 A5 |  | ok |
| DRAM_D3 | U18 D4, U19 D4, U20 D4, U21 D4, U29 A3 | U18 D4, U19 D4, U20 D4, U21 D4, U29 A3 |  | ok |
| DRAM_D30 | U18 D31, U19 D31, U20 D31, U21 D31, U32 A6 | U18 D31, U19 D31, U20 D31, U21 D31, U32 A6 |  | ok |
| DRAM_D31 | U18 D32, U19 D32, U20 D32, U21 D32, U32 A7 | U18 D32, U19 D32, U20 D32, U21 D32, U32 A7 |  | ok |
| DRAM_D4 | U18 D5, U19 D5, U20 D5, U21 D5, U29 A4 | U18 D5, U19 D5, U20 D5, U21 D5, U29 A4 |  | ok |
| DRAM_D5 | U18 D6, U19 D6, U20 D6, U21 D6, U29 A5 | U18 D6, U19 D6, U20 D6, U21 D6, U29 A5 |  | ok |
| DRAM_D6 | U18 D7, U19 D7, U20 D7, U21 D7, U29 A6 | U18 D7, U19 D7, U20 D7, U21 D7, U29 A6 |  | ok |
| DRAM_D7 | U18 D8, U19 D8, U20 D8, U21 D8, U29 A7 | U18 D8, U19 D8, U20 D8, U21 D8, U29 A7 |  | ok |
| DRAM_D8 | U18 D9, U19 D9, U20 D9, U21 D9, U30 A0 | U18 D9, U19 D9, U20 D9, U21 D9, U30 A0 |  | ok |
| DRAM_D9 | U18 D10, U19 D10, U20 D10, U21 D10, U30 A1 | U18 D10, U19 D10, U20 D10, U21 D10, U30 A1 |  | ok |

## Sheet DRAMCTRL

| Net | Driven by | Read by | Series, pulls, LEDs, headers | Verdict |
|---|---|---|---|---|
| DRAMMUXSHUFFLE | - | U26 1I0 | J3 | NO PULL: floats while J3 is open (J3 (RAMSIZE) picks CPU_A13 or CPU_A25: always fit its shunt) |
| DRAM_A0 / DRAM_MA0 | U26 1Y | U18 A0, U19 A0, U20 A0, U21 A0 | series R147 22 | ok |
| DRAM_A1 / DRAM_MA1 | U26 2Y | U18 A1, U19 A1, U20 A1, U21 A1 | series R147 22 | ok |
| DRAM_A10 / DRAM_MA10 | U27 3Y | U18 A10, U19 A10, U20 A10, U21 A10 | series R149 22 | ok |
| DRAM_A11 / DRAM_MA11 | U27 4Y | U18 NC/A11, U19 NC/A11, U20 NC/A11, U21 NC/A11 | series R149 22 | ok |
| DRAM_A2 / DRAM_MA2 | U26 3Y | U18 A2, U19 A2, U20 A2, U21 A2 | series R147 22 | ok |
| DRAM_A3 / DRAM_MA3 | U26 4Y | U18 A3, U19 A3, U20 A3, U21 A3 | series R147 22 | ok |
| DRAM_A4 / DRAM_MA4 | U72 1Y | U18 A4, U19 A4, U20 A4, U21 A4 | series R148 22 | ok |
| DRAM_A5 / DRAM_MA5 | U72 2Y | U18 A5, U19 A5, U20 A5, U21 A5 | series R148 22 | ok |
| DRAM_A6 / DRAM_MA6 | U72 3Y | U18 A6, U19 A6, U20 A6, U21 A6 | series R148 22 | ok |
| DRAM_A7 / DRAM_MA7 | U72 4Y | U18 A7, U19 A7, U20 A7, U21 A7 | series R148 22 | ok |
| DRAM_A8 / DRAM_MA8 | U27 1Y | U18 A8, U19 A8, U20 A8, U21 A8 | series R149 22 | ok |
| DRAM_A9 / DRAM_MA9 | U27 2Y | U18 A9, U19 A9, U20 A9, U21 A9 | series R149 22 | ok |

## Sheet RTC

| Net | Driven by | Read by | Series, pulls, LEDs, headers | Verdict |
|---|---|---|---|---|
| RTCCLR | - | U33 RCLR | J2 | set by J2 |
| RTC_D0 | U33 AD0, U34 Y0, U35 A8 | U33 AD0, U35 A8 |  | ok |
| RTC_D1 | U33 AD1, U34 Y1, U35 A7 | U33 AD1, U35 A7 |  | ok |
| RTC_D2 | U33 AD2, U34 Y2, U35 A6 | U33 AD2, U35 A6 |  | ok |
| RTC_D3 | U33 AD3, U34 Y3, U35 A5 | U33 AD3, U35 A5 |  | ok |
| RTC_D4 | U33 AD4, U34 Y4, U35 A4 | U33 AD4, U35 A4 |  | ok |
| RTC_D5 | U33 AD5, U34 Y5, U35 A3 | U33 AD5, U35 A3 |  | ok |
| RTC_D6 | U33 AD6, U34 Y6, U35 A2 | U33 AD6, U35 A2 |  | ok |
| RTC_D7 | U33 AD7, U34 Y7, U35 A1 | U33 AD7, U35 A1 |  | ok |
| vINT1A | U33 /IRQ | U43 A4 | R64 10K to 5V | ok |

## Sheet UART

| Net | Driven by | Read by | Series, pulls, LEDs, headers | Verdict |
|---|---|---|---|---|
| UARTA_CD | - | U36 /CDA | R301 100k to 5V | static: pull only |
| UARTA_CTS | - | U36 /CTSA | R301 100k to 5V; J301 | set by J301, with its pull |
| UARTA_DSR | - | U36 /DSRA | R301 100k to 5V; J301 | set by J301, with its pull |
| UARTA_DTR | U36 /DTRA | - | J301 | ok |
| UARTA_RIA | - | U36 /RIA | J21 | NO PULL: floats while J21 is open (J21 (RIA/BOOTSEL) ties it to GND or to R301: always fit its shunt) |
| UARTA_RTS | U36 /RTSA | - | J301 | ok |
| UARTA_RX | - | U36 RXA | R301 100k to 5V; J301 | set by J301, with its pull |
| UARTA_TX | U36 TXA | - | J301 | ok |
| UARTB_CD | - | U36 /CDB | R301 100k to 5V | static: pull only |
| UARTB_CTS | - | U36 /CTSB | R301 100k to 5V; J20 | set by J20, with its pull |
| UARTB_DSR | - | U36 /DSRB | R301 100k to 5V; J20 | set by J20, with its pull |
| UARTB_DTR | U36 /DTRB | - | J20 | ok |
| UARTB_RIB | - | U36 /RIB | R301 100k to 5V | static: pull only |
| UARTB_RTS | U36 /RTSB | - | J20 | ok |
| UARTB_RX | - | U36 RXB | R301 100k to 5V; J20 | set by J20, with its pull |
| UARTB_TX | U36 TXB | - | J20 | ok |
| UARTOSCPD | U36 XTAL2 | - | R4 2k to 5V | unused output (the UART's XTAL2 output, with R4 as on V3; the UART's clock comes from the oscillator on XTAL1) |
| UARTS_BSPU | - | - | R301 100k to 5V; J21 | ok |
| vINT4A | U36 INTA | U43 A2 |  | ok |
| vINT4B | U36 INTB | U43 A3 |  | ok |
| Net_399 | U13 OUT | U36 XTAL1 |  | ok |

## Sheet IDE

| Net | Driven by | Read by | Series, pulls, LEDs, headers | Verdict |
|---|---|---|---|---|
| IDE1_A0 | U39 Y7 | J4 A0 |  | ok |
| IDE1_A1 | U39 Y6 | J4 A1 |  | ok |
| IDE1_A2 | U39 Y5 | J4 A2 |  | ok |
| IDE1_ACT / Net_39 | J4 /ACT | - | series R163 470; D17 | open-drain, no pull-up (IDE1's activity LED: R163 and D17 pull DASP up to +5V, which the sweep doesn't count as a pull-up) |
| IDE1_CS0 / Net_316 | U39 Y2 | J4 /CS0 | series R156 22 | ok |
| IDE1_CS1 / Net_317 | U39 Y1 | J4 /CS1 | series R157 22 | ok |
| IDE1_D0 | J4 D0, U38 A1 | J4 D0, U38 A1 |  | ok |
| IDE1_D1 | J4 D1, U38 A2 | J4 D1, U38 A2 |  | ok |
| IDE1_D10 | J4 D10, U37 A3 | J4 D10, U37 A3 |  | ok |
| IDE1_D11 | J4 D11, U37 A4 | J4 D11, U37 A4 |  | ok |
| IDE1_D12 | J4 D12, U37 A5 | J4 D12, U37 A5 |  | ok |
| IDE1_D13 | J4 D13, U37 A6 | J4 D13, U37 A6 |  | ok |
| IDE1_D14 | J4 D14, U37 A7 | J4 D14, U37 A7 |  | ok |
| IDE1_D15 | J4 D15, U37 A8 | J4 D15, U37 A8 |  | ok |
| IDE1_D2 | J4 D2, U38 A3 | J4 D2, U38 A3 |  | ok |
| IDE1_D3 | J4 D3, U38 A4 | J4 D3, U38 A4 |  | ok |
| IDE1_D4 | J4 D4, U38 A5 | J4 D4, U38 A5 |  | ok |
| IDE1_D5 | J4 D5, U38 A6 | J4 D5, U38 A6 |  | ok |
| IDE1_D6 | J4 D6, U38 A7 | J4 D6, U38 A7 |  | ok |
| IDE1_D7 | J4 D7, U38 A8 | J4 D7, U38 A8 | R68 10k to GND | ok |
| IDE1_D8 | J4 D8, U37 A1 | J4 D8, U37 A1 |  | ok |
| IDE1_D9 | J4 D9, U37 A2 | J4 D9, U37 A2 |  | ok |
| IDE1_IOR / Net_334 | U39 Y3 | J4 /IOR | series R155 22 | ok |
| IDE1_IOW / Net_335 | U39 Y4 | J4 /IOW | series R154 22 | ok |
| IDE1_PWR | - | - | J5 | ok |
| IDE1_RESET | U39 Y0 | J4 /RESET |  | ok |
| IDE2PWR | - | - | J7 | ok |
| IDE2_A0 | U42 Y7 | J6 A0 |  | ok |
| IDE2_A1 | U42 Y6 | J6 A1 |  | ok |
| IDE2_A2 | U42 Y5 | J6 A2 |  | ok |
| IDE2_ACT / Net_38 | J6 /ACT | - | series R162 470; D16 | open-drain, no pull-up (IDE2's activity LED: R162 and D16 pull DASP up to +5V, which the sweep doesn't count as a pull-up) |
| IDE2_CS0 / Net_355 | U42 Y2 | J6 /CS0 | series R160 22 | ok |
| IDE2_CS1 / Net_356 | U42 Y1 | J6 /CS1 | series R161 22 | ok |
| IDE2_D0 | J6 D0, U41 A1 | J6 D0, U41 A1 |  | ok |
| IDE2_D1 | J6 D1, U41 A2 | J6 D1, U41 A2 |  | ok |
| IDE2_D10 | J6 D10, U40 A3 | J6 D10, U40 A3 |  | ok |
| IDE2_D11 | J6 D11, U40 A4 | J6 D11, U40 A4 |  | ok |
| IDE2_D12 | J6 D12, U40 A5 | J6 D12, U40 A5 |  | ok |
| IDE2_D13 | J6 D13, U40 A6 | J6 D13, U40 A6 |  | ok |
| IDE2_D14 | J6 D14, U40 A7 | J6 D14, U40 A7 |  | ok |
| IDE2_D15 | J6 D15, U40 A8 | J6 D15, U40 A8 |  | ok |
| IDE2_D2 | J6 D2, U41 A3 | J6 D2, U41 A3 |  | ok |
| IDE2_D3 | J6 D3, U41 A4 | J6 D3, U41 A4 |  | ok |
| IDE2_D4 | J6 D4, U41 A5 | J6 D4, U41 A5 |  | ok |
| IDE2_D5 | J6 D5, U41 A6 | J6 D5, U41 A6 |  | ok |
| IDE2_D6 | J6 D6, U41 A7 | J6 D6, U41 A7 |  | ok |
| IDE2_D7 | J6 D7, U41 A8 | J6 D7, U41 A8 | R67 10k to GND | ok |
| IDE2_D8 | J6 D8, U40 A1 | J6 D8, U40 A1 |  | ok |
| IDE2_D9 | J6 D9, U40 A2 | J6 D9, U40 A2 |  | ok |
| IDE2_IOR / Net_338 | U42 Y3 | J6 /IOR | series R159 22 | ok |
| IDE2_IOW / Net_337 | U42 Y4 | J6 /IOW | series R158 22 | ok |
| IDE2_RESET | U42 Y0 | J6 /RESET |  | ok |
| IDE_IORDY | J4 IO_CH_RDY, J6 IO_CH_RDY | U17 A6 | R69 1k to 5V; U4 | ok |
| vINT5B | J4 IRQR | U43 A0 | R65 10k to GND | ok |
| vINT5C | J6 IRQR | U43 A1 | R66 10k to GND | ok |
| Net_12 | - | J4 ALE | J10 | set by J10 |
| Net_633 | - | J6 ALE | J1 | set by J1 |

## Sheet POWER

| Net | Driven by | Read by | Series, pulls, LEDs, headers | Verdict |
|---|---|---|---|---|
| AVR_MISO | U65 AVR_MISO | - | J19 | ok |
| AVR_MOSI | - | U65 AVR_MOSI | J19 | set by J19 |
| AVR_SCK | - | U65 ACR_SCK | J19 | set by J19 |
| MAINPWRLED | - | - | R43 240 to 5V; D5 | ok |
| POWERBTN_BT | - | U65 POWER_BUTTON | R153 10k to 5VALWAYSON; J18, U67 | set by J18, U67, with its pull |
| PSON_ATX | U65 PSON | U64 /PS_ON |  | ok |
| PWROK_ATX | U64 PWR_OK | U65 PWR_OK |  | LEVEL: U65 (POWER_CONTROLLER) needs a CMOS high (a TTL-level output into a CMOS input, unchanged since V3; ATX supplies drive PWR_OK near 5 V) |
| PWR_RESET_SINK | U65 RESET_SINK | U11 nPWR_RESET_SINK | D15, J25 | ok |
| PWR_RSTBUTTON | - | U65 RESET_BUTTON | R152 10k to 5VALWAYSON; J17, U66 | set by J17, U66, with its pull |
| VSBLED | - | - | R42 240 to GND; D4 | ok |
| nAVR_RESET | - | U65 nAVR_RESET | R41 10k to 5VALWAYSON; J19 | set by J19, with its pull |

## Sheet BUS

| Net | Driven by | Read by | Series, pulls, LEDs, headers | Verdict |
|---|---|---|---|---|
| EXP_D0 | U46 EXP_D0, U47 EXP_D0, U48 EXP_D0, U54 B8 | U46 EXP_D0, U47 EXP_D0, U48 EXP_D0, U54 B8 | U23 | ok |
| EXP_D1 | U46 EXP_D1, U47 EXP_D1, U48 EXP_D1, U54 B7 | U46 EXP_D1, U47 EXP_D1, U48 EXP_D1, U54 B7 | U23 | ok |
| EXP_D10 | U46 EXP_D10, U47 EXP_D10, U48 EXP_D10, U55 B6 | U46 EXP_D10, U47 EXP_D10, U48 EXP_D10, U55 B6 | U23 | ok |
| EXP_D11 | U46 EXP_D11, U47 EXP_D11, U48 EXP_D11, U55 B5 | U46 EXP_D11, U47 EXP_D11, U48 EXP_D11, U55 B5 | U23 | ok |
| EXP_D12 | U46 EXP_D12, U47 EXP_D12, U48 EXP_D12, U55 B4 | U46 EXP_D12, U47 EXP_D12, U48 EXP_D12, U55 B4 | U23 | ok |
| EXP_D13 | U46 EXP_D13, U47 EXP_D13, U48 EXP_D13, U55 B3 | U46 EXP_D13, U47 EXP_D13, U48 EXP_D13, U55 B3 | U23 | ok |
| EXP_D14 | U46 EXP_D14, U47 EXP_D14, U48 EXP_D14, U55 B2 | U46 EXP_D14, U47 EXP_D14, U48 EXP_D14, U55 B2 | U23 | ok |
| EXP_D15 | U46 EXP_D15, U47 EXP_D15, U48 EXP_D15, U55 B1 | U46 EXP_D15, U47 EXP_D15, U48 EXP_D15, U55 B1 | U23 | ok |
| EXP_D16 | U46 EXP_D16, U47 EXP_D16, U48 EXP_D16, U56 B8 | U46 EXP_D16, U47 EXP_D16, U48 EXP_D16, U56 B8 | U69 | ok |
| EXP_D17 | U46 EXP_D17, U47 EXP_D17, U48 EXP_D17, U56 B7 | U46 EXP_D17, U47 EXP_D17, U48 EXP_D17, U56 B7 | U69 | ok |
| EXP_D18 | U46 EXP_D18, U47 EXP_D18, U48 EXP_D18, U56 B6 | U46 EXP_D18, U47 EXP_D18, U48 EXP_D18, U56 B6 | U69 | ok |
| EXP_D19 | U46 EXP_D19, U47 EXP_D19, U48 EXP_D19, U56 B5 | U46 EXP_D19, U47 EXP_D19, U48 EXP_D19, U56 B5 | U69 | ok |
| EXP_D2 | U46 EXP_D2, U47 EXP_D2, U48 EXP_D2, U54 B6 | U46 EXP_D2, U47 EXP_D2, U48 EXP_D2, U54 B6 | U23 | ok |
| EXP_D20 | U46 EXP_D20, U47 EXP_D20, U48 EXP_D20, U56 B4 | U46 EXP_D20, U47 EXP_D20, U48 EXP_D20, U56 B4 | U69 | ok |
| EXP_D21 | U46 EXP_D21, U47 EXP_D21, U48 EXP_D21, U56 B3 | U46 EXP_D21, U47 EXP_D21, U48 EXP_D21, U56 B3 | U69 | ok |
| EXP_D22 | U46 EXP_D22, U47 EXP_D22, U48 EXP_D22, U56 B2 | U46 EXP_D22, U47 EXP_D22, U48 EXP_D22, U56 B2 | U69 | ok |
| EXP_D23 | U46 EXP_D23, U47 EXP_D23, U48 EXP_D23, U56 B1 | U46 EXP_D23, U47 EXP_D23, U48 EXP_D23, U56 B1 | U69 | ok |
| EXP_D24 | U46 EXP_D24, U47 EXP_D24, U48 EXP_D24, U57 B8 | U46 EXP_D24, U47 EXP_D24, U48 EXP_D24, U57 B8 | U69 | ok |
| EXP_D25 | U46 EXP_D25, U47 EXP_D25, U48 EXP_D25, U57 B7 | U46 EXP_D25, U47 EXP_D25, U48 EXP_D25, U57 B7 | U69 | ok |
| EXP_D26 | U46 EXP_D26, U47 EXP_D26, U48 EXP_D26, U57 B6 | U46 EXP_D26, U47 EXP_D26, U48 EXP_D26, U57 B6 | U69 | ok |
| EXP_D27 | U46 EXP_D27, U47 EXP_D27, U48 EXP_D27, U57 B5 | U46 EXP_D27, U47 EXP_D27, U48 EXP_D27, U57 B5 | U69 | ok |
| EXP_D28 | U46 EXP_D28, U47 EXP_D28, U48 EXP_D28, U57 B4 | U46 EXP_D28, U47 EXP_D28, U48 EXP_D28, U57 B4 | U69 | ok |
| EXP_D29 | U46 EXP_D29, U47 EXP_D29, U48 EXP_D29, U57 B3 | U46 EXP_D29, U47 EXP_D29, U48 EXP_D29, U57 B3 | U69 | ok |
| EXP_D3 | U46 EXP_D3, U47 EXP_D3, U48 EXP_D3, U54 B5 | U46 EXP_D3, U47 EXP_D3, U48 EXP_D3, U54 B5 | U23 | ok |
| EXP_D30 | U46 EXP_D30, U47 EXP_D30, U48 EXP_D30, U57 B2 | U46 EXP_D30, U47 EXP_D30, U48 EXP_D30, U57 B2 | U69 | ok |
| EXP_D31 | U46 EXP_D31, U47 EXP_D31, U48 EXP_D31, U57 B1 | U46 EXP_D31, U47 EXP_D31, U48 EXP_D31, U57 B1 | U69 | ok |
| EXP_D4 | U46 EXP_D4, U47 EXP_D4, U48 EXP_D4, U54 B4 | U46 EXP_D4, U47 EXP_D4, U48 EXP_D4, U54 B4 | U23 | ok |
| EXP_D5 | U46 EXP_D5, U47 EXP_D5, U48 EXP_D5, U54 B3 | U46 EXP_D5, U47 EXP_D5, U48 EXP_D5, U54 B3 | U23 | ok |
| EXP_D6 | U46 EXP_D6, U47 EXP_D6, U48 EXP_D6, U54 B2 | U46 EXP_D6, U47 EXP_D6, U48 EXP_D6, U54 B2 | U23 | ok |
| EXP_D7 | U46 EXP_D7, U47 EXP_D7, U48 EXP_D7, U54 B1 | U46 EXP_D7, U47 EXP_D7, U48 EXP_D7, U54 B1 | U23 | ok |
| EXP_D8 | U46 EXP_D8, U47 EXP_D8, U48 EXP_D8, U55 B8 | U46 EXP_D8, U47 EXP_D8, U48 EXP_D8, U55 B8 | U23 | ok |
| EXP_D9 | U46 EXP_D9, U47 EXP_D9, U48 EXP_D9, U55 B7 | U46 EXP_D9, U47 EXP_D9, U48 EXP_D9, U55 B7 | U23 | ok |
| nEXP_ACK | U46 EXP_nDEV_WAIT, U47 EXP_nDEV_WAIT, U48 EXP_nDEV_WAIT | U17 A3 | R10 1k to 5V | ok |
| nEXP_DATA_EN | U46 EXP_nDATA_EN, U47 EXP_nDATA_EN, U48 EXP_nDATA_EN | U54 DIR, U55 DIR, U56 DIR, U57 DIR | R48 1k to 5V | ok |
| nEXP_INT2A | U46 EXP_nVIDRFSH_INT, U47 EXP_nVIDRFSH_INT, U48 EXP_nVIDRFSH_INT | U43 A7 | R19 10K to 5V | ok |
| nEXP_INT3A | U46 EXP_nINT3A, U47 EXP_nINT3A, U48 EXP_nINT3A | U43 A5 | R58 10k to 5V | ok |
| nEXP_INT3B | U46 EXP_nINT3B, U47 EXP_nINT3B, U48 EXP_nINT3B | U43 A6 | R18 10K to 5V | ok |
| nEXP_INT5A | U46 EXP_INT5A, U47 EXP_INT5A, U48 EXP_INT5A | - | R59 10k to 5V | unused output (an unused slot line, bussed to every slot with R59's pull-up (NextPCB 8)) |

## Sheet BUSDRVR

| Net | Driven by | Read by | Series, pulls, LEDs, headers | Verdict |
|---|---|---|---|---|
| EXP_A0 | U49 Y0 | U46 EXP_A0, U47 EXP_A0, U48 EXP_A0 | U25 | ok |
| EXP_A1 | U49 Y1 | U46 EXP_A1, U47 EXP_A1, U48 EXP_A1 | U25 | ok |
| EXP_A10 | U50 Y2 | U46 EXP_A10, U47 EXP_A10, U48 EXP_A10 | U25 | ok |
| EXP_A11 | U50 Y3 | U46 EXP_A11, U47 EXP_A11, U48 EXP_A11 | U25 | ok |
| EXP_A12 | U50 Y4 | U46 EXP_A12, U47 EXP_A12, U48 EXP_A12 | U25 | ok |
| EXP_A13 | U50 Y5 | U46 EXP_A13, U47 EXP_A13, U48 EXP_A13 | U25 | ok |
| EXP_A14 | U50 Y6 | U46 EXP_A14, U47 EXP_A14, U48 EXP_A14 | U25 | ok |
| EXP_A15 | U50 Y7 | U46 EXP_A15, U47 EXP_A15, U48 EXP_A15 | U25 | ok |
| EXP_A16 | U51 Y0 | U46 EXP_A16, U47 EXP_A16, U48 EXP_A16 | U24 | ok |
| EXP_A17 | U51 Y1 | U46 EXP_A17, U47 EXP_A17, U48 EXP_A17 | U24 | ok |
| EXP_A18 | U51 Y2 | U46 EXP_A18, U47 EXP_A18, U48 EXP_A18 | U24 | ok |
| EXP_A19 | U51 Y3 | U46 EXP_A19, U47 EXP_A19, U48 EXP_A19 | U24 | ok |
| EXP_A2 | U49 Y2 | U46 EXP_A2, U47 EXP_A2, U48 EXP_A2 | U25 | ok |
| EXP_A20 | U51 Y4 | U46 EXP_A20, U47 EXP_A20, U48 EXP_A20 | U24 | ok |
| EXP_A21 | U51 Y5 | U46 EXP_A21, U47 EXP_A21, U48 EXP_A21 | U24 | ok |
| EXP_A22 | U51 Y6 | U46 EXP_A22, U47 EXP_A22, U48 EXP_A22 | U24 | ok |
| EXP_A23 | U51 Y7 | U46 EXP_A23, U47 EXP_A23, U48 EXP_A23 | U24 | ok |
| EXP_A24 | U52 Y0 | U46 EXP_A24, U47 EXP_A24, U48 EXP_A24 | U24 | ok |
| EXP_A25 | U52 Y1 | U46 EXP_A25, U47 EXP_A25, U48 EXP_A25 | U24 | ok |
| EXP_A26 | U52 Y2 | U46 EXP_A26, U47 EXP_A26, U48 EXP_A26 | U24 | ok |
| EXP_A27 | U52 Y3 | U46 EXP_A27, U47 EXP_A27, U48 EXP_A27 | U24 | ok |
| EXP_A28 | U52 Y4 | U46 EXP_A28, U47 EXP_A28, U48 EXP_A28 | U24 | ok |
| EXP_A29 | U52 Y5 | U46 EXP_A29, U47 EXP_A29, U48 EXP_A29 | U24 | ok |
| EXP_A3 | U49 Y3 | U46 EXP_A3, U47 EXP_A3, U48 EXP_A3 | U25 | ok |
| EXP_A30 | U52 Y6 | U46 EXP_A30, U47 EXP_A30, U48 EXP_A30 | U24 | ok |
| EXP_A31 | U52 Y7 | U46 EXP_A31, U47 EXP_A31, U48 EXP_A31 | U24 | ok |
| EXP_A4 | U49 Y4 | U46 EXP_A4, U47 EXP_A4, U48 EXP_A4 | U25 | ok |
| EXP_A5 | U49 Y5 | U46 EXP_A5, U47 EXP_A5, U48 EXP_A5 | U25 | ok |
| EXP_A6 | U49 Y6 | U46 EXP_A6, U47 EXP_A6, U48 EXP_A6 | U25 | ok |
| EXP_A7 | U49 Y7 | U46 EXP_A7, U47 EXP_A7, U48 EXP_A7 | U25 | ok |
| EXP_A8 | U50 Y0 | U46 EXP_A8, U47 EXP_A8, U48 EXP_A8 | U25 | ok |
| EXP_A9 | U50 Y1 | U46 EXP_A9, U47 EXP_A9, U48 EXP_A9 | U25 | ok |
| EXP_RW | U53 Y0 | U46 EXP_RW, U47 EXP_RW, U48 EXP_RW |  | ok |
| nEXP_CPU_AS | U53 Y1 | U46 EXP_nCPU_AS, U47 EXP_nCPU_AS, U48 EXP_nCPU_AS |  | ok |
| nEXP_CPU_SIZ0 | U53 Y3 | U46 EXP_nCPU_SIZ0, U47 EXP_nCPU_SIZ0, U48 EXP_nCPU_SIZ0 |  | ok |
| nEXP_CPU_SIZ1 | U53 Y4 | U46 nEXP_CPU_SIZ1, U47 nEXP_CPU_SIZ1, U48 nEXP_CPU_SIZ1 |  | ok |
| nEXP_SYS_RESET | U53 Y2 | U46 EXP_nSYS_RESET, U47 EXP_nSYS_RESET, U48 EXP_nSYS_RESET |  | ok |

## Sheet IOCTL

| Net | Driven by | Read by | Series, pulls, LEDs, headers | Verdict |
|---|---|---|---|---|
| F_A0 / Net_475 | U16 Y0 | Br 2 (A0) | series R91 33 | ok |
| F_A1 / Net_476 | U16 Y1 | Br 3 (A1) | series R92 33 | ok |
| F_A10 / Net_453 | U12 Y2 | Br 80 (A10) | series R16 33 | ok |
| F_A11 / Net_1 | U12 Y3 | Br 81 (A11) | series R17 33 | ok |
| F_A12 / Net_2 | U12 Y4 | Br 82 (A12) | series R71 33 | ok |
| F_A13 / Net_456 | U12 Y5 | Br 83 (A13) | series R72 33 | ok |
| F_A14 / Net_457 | U12 Y6 | Br 84 (A14) | series R73 33 | ok |
| F_A15 / Net_3 | U12 Y7 | Br 77 (A15) | series R74 33 | ok |
| F_A16 / Net_459 | U14 Y0 | Br 34 (A16) | series R75 33 | ok |
| F_A17 / Net_460 | U14 Y1 | Br 35 (A17) | series R76 33 | ok |
| F_A18 / Net_461 | U14 Y2 | Br 36 (A18) | series R77 33 | ok |
| F_A19 / Net_462 | U14 Y3 | Br 37 (A19) | series R78 33 | ok |
| F_A2 / Net_487 | U17 Y4 | Br 42 (A2) | series R103 33 | ok |
| F_A20 / Net_463 | U14 Y4 | Br 38 (A20) | series R79 33 | ok |
| F_A21 / Net_464 | U14 Y5 | Br 39 (A21) | series R80 33 | ok |
| F_A22 / Net_465 | U14 Y6 | Br 40 (A22) | series R81 33 | ok |
| F_A23 / Net_466 | U14 Y7 | Br 41 (A23) | series R82 33 | ok |
| F_A24 / Net_467 | U15 Y0 | Br 44 (A24) | series R83 33 | ok |
| F_A25 / Net_468 | U15 Y1 | Br 48 (A25) | series R84 33 | ok |
| F_A26 / Net_469 | U15 Y2 | Br 49 (A26) | series R85 33 | ok |
| F_A27 / Net_470 | U15 Y3 | Br 50 (A27) | series R86 33 | ok |
| F_A28 / Net_4 | U15 Y4 | Br 51 (A28) | series R87 33 | ok |
| F_A29 / Net_472 | U15 Y5 | Br 52 (A29) | series R88 33 | ok |
| F_A3 / Net_488 | U17 Y5 | Br 55 (A3) | series R104 33 | ok |
| F_A30 / Net_473 | U15 Y6 | Br 53 (A30) | series R89 33 | ok |
| F_A31 / Net_474 | U15 Y7 | Br 54 (A31) | series R90 33 | ok |
| F_A8 / Net_0 | U12 Y0 | Br 78 (A8) | series R3 33 | ok |
| F_A9 / Net_452 | U12 Y1 | Br 79 (A9) | series R7 33 | ok |
| F_CPU_CLK / Net_455 | U44 Y | Br 22 (CPU_CLK) | series R2 33 | ok |
| F_DEVCODE0 | Br 10 (DEV_CODE0) | U11 DEVCODE0 | R142 10K to GND | ok |
| F_DEVCODE1 | Br 11 (DEV_CODE1) | U11 DEVCODE1 | R142 10K to GND | ok |
| F_DEVCODE2 | Br 12 (DEV_CODE2) | U11 DEVCODE2 | R142 10K to GND | ok |
| F_DEVCODE3 | Br 13 (DEV_CODE3) | U11 DEVCODE3 | R142 10K to GND | ok |
| F_FC0 / Net_10 | U16 Y4 | Br 6 (FC0) | series R95 33 | ok |
| F_FC1 / Net_11 | U16 Y5 | Br 27 (FC1) | series R96 33 | ok |
| F_FC2 / Net_481 | U16 Y6 | Br 17 (FC2) | series R97 33 | ok |
| F_FPGA_DONE | Br 125 (DONE) | U11 FPGA_DONE | R143 100K to GND | ok |
| F_IORDY / Net_489 | U17 Y6 | Br 76 (IORDY) | series R105 33 | ok |
| F_IRQ_IDE1 / Net_491 | U43 Y0 | Br 114 (IRQ_IDE1) | series R107 100 | ok |
| F_IRQ_IDE2 / Net_492 | U43 Y1 | Br 120 (IRQ_IDE2) | series R108 100 | ok |
| F_IRQ_UARTA / Net_493 | U43 Y2 | Br 115 (IRQ_UARTA) | series R109 100 | ok |
| F_IRQ_UARTB / Net_494 | U43 Y3 | Br 121 (IRQ_UARTB) | series R110 100 | ok |
| F_PWR_REQ / Net_490 | U17 Y7 | Br 23 (PWR_REQ) | series R106 1K | ok |
| F_RW / Net_482 | U16 Y7 | Br 18 (R/W) | series R98 33 | ok |
| F_SIZ0 / Net_5 | U16 Y2 | Br 4 (SIZ0) | series R93 33 | ok |
| F_SIZ1 / Net_9 | U16 Y3 | Br 5 (SIZ1) | series R94 33 | ok |
| F_nAS / Net_483 | U17 Y0 | Br 19 (nAS) | series R99 33 | ok |
| F_nCBREQ / Net_484 | U17 Y1 | Br 20 (nCBREQ) | series R100 33 | ok |
| F_nDEV_EN | Br 24 (nDEV_EN) | U11 nDEV_EN | R138 10K to +3V3_FPGA | ok |
| F_nEXP_ACK / Net_486 | U17 Y3 | Br 14 (nEXP_ACK) | series R102 33 | ok |
| F_nIRQ_EXP1 / Net_496 | U43 Y5 | Br 132 (nIRQ_EXP1) | series R112 100 | ok |
| F_nIRQ_EXP2 / Net_497 | U43 Y6 | Br 127 (nIRQ_EXP2) | series R113 100 | ok |
| F_nIRQ_EXP3 / Net_498 | U43 Y7 | Br 133 (nIRQ_EXP3) | series R114 100 | ok |
| F_nIRQ_RTC / Net_495 | U43 Y4 | Br 126 (nIRQ_RTC) | series R111 100 | ok |
| F_nSYS_RESET / Net_485 | U17 Y2 | Br 21 (nSYS_RESET) | series R101 33 | ok |
| POWER_CONTROL_OUT | U11 POWER_CONTROL_OUT, U65 PWR_REQGR | U17 A7 | R9 10K to GND, R46 10k to GND; J24 | ok |
| RTC_A_SEL | U11 RTC_A_SEL | U33 DS, U34 OE0, U34 OE1 | R146 10K to GND | ok |
| RTC_D_SEL | U11 RTC_D_SEL | U35 OE | R22 10K to 5V | ok |
| SYS_RESET_POS | U11 SYS_RESET_POS | U36 RESET |  | ok |
| nCPU_RD | U11 nCPU_RD | U3 /OE, U36 /IOR, U6 nRD | R1 10K to 5V | ok |
| nIDE1_BUFFER_EN | U11 nIDE1_BUFFER_EN | U37 OE, U38 OE | R20 10K to 5V; U4 | ok |
| nIDE1_CSA | U11 nIDE1_CSA | U39 A2 | U4 | ok |
| nIDE1_CSB | U11 nIDE1_CSB | U39 A1 |  | ok |
| nIDE2_BUFFER_EN | U11 nIDE2_BUFFER_EN | U40 OE, U41 OE | R21 10K to 5V | ok |
| nIDE2_CSA | U11 nIDE2_CSA | U42 A2 |  | ok |
| nIDE2_CSB | U11 nIDE2_CSB | U42 A1 |  | ok |
| nIDE_RD | U11 nIDE_RD | U39 A3, U42 A3 | U4 | ok |
| nIDE_WR | U11 nIDE_WR | U39 A4, U42 A4 | U4 | ok |
| nRTC_CS | U11 nRTC_CS | U33 /CS, U33 AS |  | ok |
| nSEVENSEGA_WR | U11 nSEVENSEGA_WR | U9 CP |  | ok |
| nSEVENSEGB_WR | U11 nSEVENSEGB_WR | U10 CP |  | ok |
| nSTATUSLED_WR | U11 nSTATUSLED_WR | U7 CP | U4 | ok |
| nUART_CSA | U11 nUART_CSA | U36 /CSA |  | ok |
| nUART_CSB | U11 nUART_CSB | U36 /CSB |  | ok |
| Net_451 | - | U11 TCK | J11 | NO PULL: floats while J11 is open (harmless: TMS has its pull-up (R57), so stray TCK edges only hold IOCTRL's TAP in reset, as on V3) |
| Net_454 | U11 TDO | - | J11 | ok |
| Net_471 | - | U11 TMS | R57 10K to 5V; J11 | set by J11, with its pull |
| Net_64 | U11 NC | - | J14 | ok |
| Net_65 | U11 NC | - | J14 | ok |
| Net_8 | - | U11 TDI | R56 10K to 5V; J11 | set by J11, with its pull |

## Sheet FPGA

| Net | Driven by | Read by | Series, pulls, LEDs, headers | Verdict |
|---|---|---|---|---|
| F_DBG_CLK1 | Br 103 (DBG_CLK1) | Br 103 (DBG_CLK1) | U71 | ok |
| F_DBG_CLK2 | Br 104 (DBG_CLK2) | Br 104 (DBG_CLK2) | U71 | ok |
| F_DBG_D0 | Br 16 (DBG_D0) | Br 16 (DBG_D0) | U71 | ok |
| F_DBG_D1 | Br 30 (DBG_D1) | Br 30 (DBG_D1) | U71 | ok |
| F_DBG_D2 | Br 74 (DBG_D2) | Br 74 (DBG_D2) | U71 | ok |
| F_DBG_D3 | Br 63 (DBG_D3) | Br 63 (DBG_D3) | U71 | ok |
| F_DBG_D4 | Br 7 (DBG_D4) | Br 7 (DBG_D4) | U71 | ok |
| F_DBG_D5 | Br 9 (DBG_D5) | Br 9 (DBG_D5) | U71 | ok |
| F_DBG_D6 | Br 8 (DBG_D6) | Br 8 (DBG_D6) | U71 | ok |
| nEXP_CACHE_CTRL | - | - | R12 10k to 5V | unused net: only R12 (V4i disconnected slot pin A28, so R12 pulls up nothing: delete R12 (PCBtodo 1)) |
| Net_458 | - | - | J8 | ok |

## Sheet LVC1

| Net | Driven by | Read by | Series, pulls, LEDs, headers | Verdict |
|---|---|---|---|---|
| DRAM_MUX | U60 Y5 | U26 S, U27 S, U72 S | U5 | ok |
| F_D24 / Net_549 | Br 95 (D24), U45 A0 | Br 95 (D24), U45 A0 | series R115 33 | ok |
| F_D25 / Net_550 | Br 96 (D25), U45 A1 | Br 96 (D25), U45 A1 | series R116 33 | ok |
| F_D26 / Net_551 | Br 97 (D26), U45 A2 | Br 97 (D26), U45 A2 | series R117 33 | ok |
| F_D27 / Net_552 | Br 98 (D27), U45 A3 | Br 98 (D27), U45 A3 | series R118 33 | ok |
| F_D28 / Net_553 | Br 109 (D28), U45 A4 | Br 109 (D28), U45 A4 | series R119 33 | ok |
| F_D29 / Net_554 | Br 110 (D29), U45 A5 | Br 110 (D29), U45 A5 | series R120 33 | ok |
| F_D30 / Net_555 | Br 111 (D30), U45 A6 | Br 111 (D30), U45 A6 | series R121 33 | ok |
| F_D31 / Net_556 | Br 112 (D31), U45 A7 | Br 112 (D31), U45 A7 | series R122 33 | ok |
| F_DRAM_MUX | Br 73 (DRAM_MUX) | U60 A5 |  | ok |
| F_SRAM_BA2 | Br 56 (SRAM_BA2) | U63 A3 |  | ok |
| F_SRAM_BA3 | Br 25 (SRAM_BA3) | U63 A1 |  | ok |
| F_nBE0 | Br 90 (nBE0) | U62 A4 | R139 10K to +3V3_FPGA | ok |
| F_nBE1 | Br 91 (nBE1) | U62 A5 | R139 10K to +3V3_FPGA | ok |
| F_nBE2 | Br 92 (nBE2) | U62 A6 | R139 10K to +3V3_FPGA | ok |
| F_nBE3 | Br 94 (nBE3) | U62 A7 | R139 10K to +3V3_FPGA | ok |
| F_nBERR | Br 102 (nBERR) | U58 2A0 | R137 10K to +3V3_FPGA | ok |
| F_nCAS0 | Br 67 (nCAS0) | U60 A0 | R140 10K to +3V3_FPGA | ok |
| F_nCAS1 | Br 68 (nCAS1) | U60 A1 | R140 10K to +3V3_FPGA | ok |
| F_nCAS2 | Br 69 (nCAS2) | U60 A2 | R140 10K to +3V3_FPGA | ok |
| F_nCAS3 | Br 70 (nCAS3) | U60 A3 | R140 10K to +3V3_FPGA | ok |
| F_nCBACK | Br 45 (nCBACK) | U58 2A1 | R137 10K to +3V3_FPGA | ok |
| F_nCIIN | Br 47 (nCIIN) | U58 2A2 | R137 10K to +3V3_FPGA | ok |
| F_nDATA_OE | Br 108 (nDATA_OE) | U45 OE | R138 10K to +3V3_FPGA | ok |
| F_nDRAM_BUF_OE | Br 75 (nDRAM_BUF_OE) | U60 A7 | R140 10K to +3V3_FPGA | ok |
| F_nDRAM_WE | Br 72 (nDRAM_WE) | U61 A0, U61 A1 | R140 10K to +3V3_FPGA | ok |
| F_nDSACK0 | Br 46 (nDSACK0) | U58 1A0 | R137 10K to +3V3_FPGA | ok |
| F_nDSACK1 | Br 31 (nDSACK1) | U58 1A1 | R137 10K to +3V3_FPGA | ok |
| F_nDSACK_OE | Br 32 (nDSACK_OE) | U58 1OE | R137 10K to +3V3_FPGA | ok |
| F_nEXP_VIO_CS | Br 28 (nEXP_VIO_CS) | U63 A7 | R140 10K to +3V3_FPGA | ok |
| F_nEXP_VMEM_CS | Br 26 (nEXP_VMEM_CS) | U63 A2 | R138 10K to +3V3_FPGA | ok |
| F_nFLASH_CE | Br 101 (nFLASH_CE) | U63 A0 | R138 10K to +3V3_FPGA | ok |
| F_nIPL0 | Br 100 (nIPL0) | U63 A4 | R138 10K to +3V3_FPGA | ok |
| F_nIPL1 | Br 105 (nIPL1) | U63 A5 | R138 10K to +3V3_FPGA | ok |
| F_nIPL2 | Br 106 (nIPL2) | U63 A6 | R138 10K to +3V3_FPGA | ok |
| F_nRAS0 | Br 58 (nRAS0) | U59 A0 | R141 10K to +3V3_FPGA | ok |
| F_nRAS1 | Br 59 (nRAS1) | U59 A1 | R141 10K to +3V3_FPGA | ok |
| F_nRAS2 | Br 60 (nRAS2) | U59 A2 | R141 10K to +3V3_FPGA | ok |
| F_nRAS3 | Br 61 (nRAS3) | U59 A3 | R141 10K to +3V3_FPGA | ok |
| F_nRAS4 | Br 62 (nRAS4) | U59 A4 | R141 10K to +3V3_FPGA | ok |
| F_nRAS5 | Br 64 (nRAS5) | U59 A5 | R141 10K to +3V3_FPGA | ok |
| F_nRAS6 | Br 65 (nRAS6) | U59 A6 | R141 10K to +3V3_FPGA | ok |
| F_nRAS7 | Br 66 (nRAS7) | U59 A7 | R141 10K to +3V3_FPGA | ok |
| F_nSRAM_CE0 | Br 86 (nSRAM_CE0) | U62 A0 | R139 10K to +3V3_FPGA | ok |
| F_nSRAM_CE1 | Br 87 (nSRAM_CE1) | U62 A1 | R139 10K to +3V3_FPGA | ok |
| F_nSRAM_CE2 | Br 88 (nSRAM_CE2) | U62 A2 | R139 10K to +3V3_FPGA | ok |
| F_nSRAM_CE3 | Br 89 (nSRAM_CE3) | U62 A3 | R139 10K to +3V3_FPGA | ok |
| F_nSTERM | Br 33 (nSTERM) | U58 2A3 | R137 10K to +3V3_FPGA | ok |
| SRAM_BA2 | U63 Y3 | U6 A2 |  | ok |
| SRAM_BA3 | U63 Y1 | U6 A3 |  | ok |
| nBFLASH_CE | U63 Y0 | U3 /CE |  | ok |
| nCPU_BERR | U58 2Y0 | U2 /BERR | U4 | ok |
| nCPU_CBACK | U58 2Y1 | U2 /CBACK | R70 10K to 5V | ok |
| nCPU_CIIN | U58 2Y2 | U2 /CIIN | U4 | ok |
| nCPU_IPL0 | U63 Y4 | U2 /IPL0 | U70 | ok |
| nCPU_IPL1 | U63 Y5 | U2 /IPL1 | U70 | ok |
| nCPU_IPL2 | U63 Y6 | U2 /IPL2 | U70 | ok |
| nCPU_STERM | U58 2Y3 | U2 /STERM | U70 | ok |
| nDRAM_BUF_OE | U60 Y7 | U29 OE, U30 OE, U31 OE, U32 OE | U5 | ok |
| nDRAM_CAS0 / Net_608 | U60 Y0 | U18 CAS0, U19 CAS0, U20 CAS0, U21 CAS0 | series R131 15; U5 | ok |
| nDRAM_CAS1 / Net_609 | U60 Y1 | U18 CAS1, U19 CAS1, U20 CAS1, U21 CAS1 | series R132 15; U5 | ok |
| nDRAM_CAS2 / Net_610 | U60 Y2 | U18 CAS2, U19 CAS2, U20 CAS2, U21 CAS2 | series R133 15; U5 | ok |
| nDRAM_CAS3 / Net_611 | U60 Y3 | U18 CAS3, U19 CAS3, U20 CAS3, U21 CAS3 | series R134 15; U5 | ok |
| nDRAM_S1A_RAS / Net_547 | U59 Y0 | U18 RAS0, U18 RAS2 | series R123 15; U5 | ok |
| nDRAM_S1B_RAS / Net_572 | U59 Y4 | U18 NC/RAS1, U18 NC/RAS3 | series R127 15; U5 | ok |
| nDRAM_S2A_RAS / Net_548 | U59 Y1 | U19 RAS0, U19 RAS2 | series R124 15; U5 | ok |
| nDRAM_S2B_RAS / Net_573 | U59 Y5 | U19 NC/RAS1, U19 NC/RAS3 | series R128 15; U5 | ok |
| nDRAM_S3A_RAS / Net_570 | U59 Y2 | U20 RAS0, U20 RAS2 | series R125 15; U5 | ok |
| nDRAM_S3B_RAS / Net_574 | U59 Y6 | U20 NC/RAS1, U20 NC/RAS3 | series R129 15; U5 | ok |
| nDRAM_S4A_RAS / Net_571 | U59 Y3 | U21 RAS0, U21 RAS2 | series R126 15; U5 | ok |
| nDRAM_S4B_RAS / Net_575 | U59 Y7 | U21 NC/RAS1, U21 NC/RAS3 | series R130 15; U5 | ok |
| nDRAM_WE_A / Net_613 | U61 Y0 | U18 WE, U19 WE | series R135 0; U5 | ok |
| nDRAM_WE_B / Net_614 | U61 Y1 | U20 WE, U21 WE | series R136 0; U5 | ok |
| nEXP_VIO_CS | U63 Y7 | U46 EXP_nVIO_CS, U47 EXP_nVIO_CS, U48 EXP_nVIO_CS |  | ok |
| nEXP_VMEM_CS | U63 Y2 | U46 EXP_nVMEM_CS, U47 EXP_nVMEM_CS, U48 EXP_nVMEM_CS |  | ok |
| nFPU_CS | U68 Y7 | U22 nCS | U4 | ok |
| nSRAM_BANK1_CE | U62 Y0 | U6 nCE_BANK1 | U70 | ok |
| nSRAM_BANK2_CE | U62 Y1 | U6 nCE_BANK2 | U4 | ok |
| nSRAM_BANK3_CE | U62 Y2 | U6 nCE_BANK3 | U4 | ok |
| nSRAM_BANK4_CE | U62 Y3 | U6 nCE_BANK4 | U4 | ok |
| nSRAM_LH_SEL | U62 Y5 | U6 nSEL_LH | U70 | ok |
| nSRAM_LL_SEL | U62 Y4 | U6 nSEL_LL | U70 | ok |
| nSRAM_UH_SEL | U62 Y7 | U6 nSEL_HH | U70 | ok |
| nSRAM_UL_SEL | U62 Y6 | U6 nSEL_HL | U70 | ok |
