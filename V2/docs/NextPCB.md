# Roscoe V4: the FPGA board

**Version 1.17, 10 Dec 2026.** The revision history is at the end.

V4 is the next main board, and the first with the FPGA. It is V3 with the three ATF1508 CPLDs and the PTC replaced by an Alchitry Au V2 FPGA module on a Br Wide breakout, plus every board fix collected since V2. Use this document to turn the V3 schematic into V4: what to delete, what to add, every new connection by pin number, and what changes on the nets that stay.

**What V4 is (Jeff, 2026-11-23).** An earlier plan kept the CPLDs on V4 and moved the FPGA to a later board. That board won't be built: V4 is the FPGA board.
* **Removed:** BUSCTRL (U58), DEVMAP (U59), INTCTRL (U60), the PTC (U11's ATF1504) and its oscillator (U12), with the CPLD JTAG chain and test headers.
* **The FPGA does** the bus control, memory map, DRAM controller and refresh, SRAM and flash selects, the interrupt controller, the device-cycle timing and the PTC's timers.
* **IOCTRL,** an ATF1504 in U11's place, turns the FPGA's 4-bit device code into the slow-device selects and strobes (IDE, RTC, UART, latches), holds reset until the FPGA has loaded, and keeps the power-off request bit.
* **Translators** stand between the 3.3 V FPGA and the 5 V board on every line, except the device code into IOCTRL's TTL inputs.
* **The DRAM side runs at 3.3 V,** so the SIMM sockets take 3.3 V or 5 V SIMMs (Section 5).

**Sources.**
* The design and its reasons: [`fpga/Roscoe_FPGA_Redesign.md`](../fpga/Roscoe_FPGA_Redesign.md) (sections 7-12 and 16).
* The FPGA pin map: `fpga/Roscoe_FPGA_pinmap_AuV2.xlsx`, and the pin list made from it, `fpga/BrWide_pinlist.csv`. The pin tables in Section 4 are generated from that list.
* The DipTrace symbol and pattern for the module: `fpga/Roscoe_BrWide.elixml` and `fpga/Roscoe_BrWide.libxml`.
* IOCTRL's logic and pinout: `fpga/ioctrl/IOCTRL_REV1.PLD`.
* Net names are V3's (`schematic/RoscoeMainboardV3.net`). "(new)" marks a new net.

**Schematic versions:**
* **V2** (`schematic/RoscoeMainboardV2Final`) is the schematic the PCB was made from.
* **V3** (`schematic/RoscoeMainboardV3`, 23 Nov 2026) is that same PCB with the patches that got the system working ([PatchWires.md](PatchWires.md)). It records the boards as they are.
* **V4** is V3 plus everything below. The board was ordered on 29 Nov 2026 from `schematic/RoscoeMainboardV4Final` and `schematic/RoscoeV4PCBFinal.dip`, with the Gerbers in `schematic/RoscoeV4PCBFinal_gerber.zip` (four layers: Top, GND, VCC, Bottom). Its IDE byte lanes were then swapped (Section 6), and the board was rerouted, with new Gerbers at 7:30 PM. No part moved.

**FPGA-side net names.** Give every net between the Br module and a translator an `F_` prefix: `F_nRAS0`, `F_A16`, `F_CPU_CLK`, and `F_RW` for the Br's R/W. Several Br pin names (CPU_CLK, nSYS_RESET, DRAM_MUX, nDRAM_WE, nEXP_ACK, nEXP_VMEM_CS, nEXP_VIO_CS, SRAM_BA2, SRAM_BA3) are also V3 board nets, and a label with the same name would short the two sides of a translator together. The exceptions are the lines that go straight from the FPGA to IOCTRL (DEV_CODE0-3, nDEV_EN and FPGA_DONE) and to the spare-pin header U74 (DBG_CLK1, DBG_CLK2, DBG_D0-DBG_D6): they keep their names.

## 1 What changes, at a glance

| | Parts |
|---|---|
| **Delete** | U58, U59, U60, U12, U68, U901; J1, J8, J9, J10, J26, J27, J28, J29; R1, R3, R7, R8, R16, R17, C27; the CPLDs' decoupling capacitors (Section 2) |
| **Reuse** | U11's TQFP-44 ATF1504 footprint becomes IOCTRL, rewired (Section 4.6); J11 with R56/R57 stays as its JTAG header |
| **Add: FPGA module** | J32, the Alchitry Br Wide V2 with the Au V2 under it (Section 3) |
| **Add: translators** | U_IN1-U_IN6, U_CLK, U_DATA, U_CPU (3V3_FPGA); U_DRAM1-U_DRAM3 (board 3V3); U_MEM1, U_MEM2 (+5V) (Section 4) |
| **Add: other** | U_FPUCS (the 68882's select); U74, a header for the FPGA's nine spare pins; the VDRAM jumper; D15, the reset diode (Section 4.6); pull-up and series-resistor networks, among them RN7-RN9 on the DRAM address lines (Sections 4 and 5). The optional second set of DRAM address muxes (U71-U73, RN10-RN12) isn't on the ordered board (Section 5). |
| **Change** | U26-U28 and U29-U32 (3.3 V DRAM parts), U53 (outward-only '541), and the glue-logic swaps (Section 7) |
| **Rewire** | the nets in Section 6 |

**Reference designators.** The new parts' names (U_IN1 ... U_FPUCS, RN1-RN6) are the ones the FPGA design files use. Use them as RefDes, or number the parts and note the mapping here. U71-U74, J32 and D15 follow V3's highest numbers, and RN7-RN12 follow RN1-RN6 (V3 has no RN parts); they're suggestions too. U71-U73 and RN10-RN12 are the optional second set of address muxes, which the ordered board doesn't have.
## 2 Parts to delete

| Ref | Part | Its job on V4 |
|---|---|---|
| U58 | BUSCTRL, ATF1508 | the FPGA |
| U59 | DEVMAP, ATF1508 | the FPGA, and IOCTRL for the slow-device strobes |
| U60 | INTCTRL, ATF1508 | the FPGA |
| U12 | 32.768 kHz oscillator, the PTC's timer A clock | none: the FPGA's timers count CPU_CLK |
| U68 | 74AHC244: SIZ0/1 out, two slot interrupts in | SIZ0/1 move to U53 (Section 7). nEXP_INT3A goes straight to U_IN6; nEXP_INT5A is unused. |
| U901, R8, R16, R17, C27 | the debug button (vINT7A, level 7) | dropped (FPGA doc section 11) |
| J1 | the CPLDs' JTAG header | the Au's USB carries the FPGA's JTAG; IOCTRL keeps J11 |
| J8, J9, J10, J26, R1, R3 | the JTAG chain's jumpers, TDI/TDO links and pull-ups | gone with the chain |
| J27, J28, J29 | the CPLDs' test headers | gone. J28 carried the CS1 and CS3 reworks (AS, IORDY); both are routed properly now. |
| R7 | RESET_CONTROL_IN pull-up | gone: the software reset is IOCTRL code 14 |

Also delete each CPLD's decoupling capacitors, and fit 0.1 uF at every new IC instead. The netlist doesn't tie a capacitor to a chip, and V3 draws every 0.1 uF on the SUPPORT sheet (except C11-C15, on the BIOS sheet), so pick them out by where they sit on the PCB. The parts that move from VCC to 3V3 keep theirs, moved to 3V3 (Section 5).

**U11's PTC wiring goes too.** Keep U11's footprint, power pins (VCC 9, 17, 29, 41; GND 4, 16, 24, 36) and JTAG pins (1, 7, 26, 32 to J11). Disconnect every other pin: CPU_D16-D31, CPU_A1, CPU_RW, nPTC_CS, CPU_CLK_DIV16, nSYS_RESET, the oscillator net and vINT6A/6B. Section 4.6 rewires it as IOCTRL.

## 3 The FPGA module (J32)

* **Part:** an Alchitry Br Wide V2 with the Au V2 (XC7A35T) plugged into it.
  * **The Br is mounted upside-down** (Jeff, 2026-11-24): its silkscreen side faces Roscoe, and the Au plugs in on top. The space under the Br is then free for parts, translators among them.
  * Roscoe carries the Br on female 0.1" sockets: four 2x14 and two 2x6. The Br gets the header kit's pins (Jeff, 22 Nov 2026), put in from its silkscreen side.
* **Symbol and pattern:** component Roscoe_BrWide_V2 (RefDes J) from `fpga/Roscoe_BrWide.elixml`, with its pattern from `fpga/Roscoe_BrWide.libxml` attached.
  * The symbol has three parts: Bank A (pins 1-56), Bank B (57-112) and Control (113-136), each on its own tab in DipTrace. Pin numbers are Roscoe's hole numbers, and pin names are the FPGA-side nets.
  * **The pattern is for the upside-down Br, so it is the Br's hole pattern mirrored left/right.** Seen from above Roscoe: Bank A and Control (the small field, at the top) on the left, Bank B on the right. Pin numbers are unchanged, so the symbol is too.
* **Pin numbering:** pin = 14 x (J - 7) + hole for J7-J14, and 112 + 6 x (J - 17) + hole for J17-J20. Pin 1 is J7-1.

**Power and control pins**

| Pin | Hole | Br name | Connect to |
|---|---|---|---|
| 1, 15, 29, 43, 57, 71, 85, 99 | hole 1 of J7-J14 | GND | GND |
| 119 | J18-1 | VCC_RAW | +5V (VCC). It powers the Au. |
| 113 | J17-1 | +3V3 | **3V3_FPGA** (new rail): the Au's 3.3 V regulator out, for U_IN1-U_IN6, U_CLK, U_DATA, U_CPU and RN1-RN5 only. Add 10 uF beside the translators. |
| 125 | J19-1 | DONE | FPGA_DONE, to IOCTRL pin 40, with 100K to GND (Section 4.7) |
| 122 | J18-4 | PROGRAM_B | optional: a 2-pin header to GND forces the FPGA to reload |
| 114, 115, 120, 121, 126, 127, 132, 133 | J17-J20 holes 2-3 | the Au's LED pins | the eight interrupt inputs, from U_IN6 (Section 4.1) |
| 116, 117, 118, 123, 124, 128, 129, 130, 131, 134, 135, 136 | the other control holes | RESET, JTAG, VBSEL_A/B, analog | no connection. VBSEL_A and VBSEL_B must stay open, so bank 34 stays at 3.3 V. |

**Spare pins:** 7, 8, 9, 16, 30, 63, 74, 103 and 104 go to the spare-pin header U74 (Section 4.8). Pins 93 and 107 (1.35 V, unusable) stay open.
* Pin 8 (J7-8) is the clock's pair partner, and pins 7 and 9 sit diagonal to the clock: slow or static signals only on those three.
* Pin 63 (J11-7) shares the Au's Qwiic connector. That connector must stay unplugged anyway, because J12-7 carries A15.

**Mechanics** (FPGA doc sections 5 and 15, item 9):
* **Under the Br:** the Br's lower face is 11 mm above Roscoe, with 8.5 mm sockets and 2.5 mm header spacers. Parts can go anywhere under it, between the header fields (pattern X 12.5-57.5), as long as they stay clear of the Br's three DF40 receptacles, which face down. They're the orange boxes on the assembly layer.
* **The Au** sits on top of the Br, 4 mm above it. Leave room for a USB-C cable at its USB-C, which the pattern marks.
* Put standoffs in the four Ø2.2 mounting holes, which pass through both boards.
* Keep a quiet zone around the clock pin, 22 (J8-8). The traces from pins 7, 8 and 9 to U74 leave J7 on the side away from J8, towards the middle of the Br, and don't run beside the clock's trace.
* **3D model:** the pattern carries Alchitry's BrWide.step, turned over for the upside-down Br. It shows the Br only, not the Au or the headers.
  * Check it in DipTrace's 3D view: the model's holes must sit on the pads, with the small field top-left.
  * DipTrace doesn't document the order of its X and Z rotations. If the model lands off the pads, turned half a turn, set its Rotate Z to 90, or rerun `fpga/gen-diptrace.ps1 -FlipRotateZ 90`.

## 4 Translators and IOCTRL, pin by pin

Each '541 channel n has its input on pin n + 1 and its output on pin 19 - n, with /OE on pins 1 and 19. Spare inputs go to GND. Put the input translators (U_IN1-U_IN6, U_CLK, U_DATA, U_CPU) right at the Br's headers, over solid ground; with the Br upside-down they can sit under it. Put U_DRAM1-U_DRAM3 by the SIMM sockets (Section 5).

**Supplies.**
* **3V3_FPGA,** from Br pin 113: U_IN1-U_IN6, U_CLK, U_DATA, U_CPU and RN1-RN5. They are then off whenever the FPGA is, so they can't back-drive it.
* **Board 3V3,** the ATX +3.3 V: U_DRAM1-U_DRAM3 and the DRAM parts of Section 5.
* **+5V:** U_MEM1, U_MEM2, U_FPUCS, IOCTRL.

### 4.1 Into the FPGA: U_IN1-U_IN6, U_CLK

Every output into the FPGA has 33 ohm in series, at the translator; the eight interrupt lines get 100 ohm, and the power request 1K.

**U_IN1 (74LVC541A, 3V3_FPGA, pins 1 and 19 to GND)**

| Ch | A pin | From (V3 net) | Y pin | Series R | Br pin | FPGA-side net |
|---|---|---|---|---|---|---|
| 1 | 2 | CPU_A8 | 18 | 33 ohm | 78 (J12-8) | F_A8 |
| 2 | 3 | CPU_A9 | 17 | 33 ohm | 79 (J12-9) | F_A9 |
| 3 | 4 | CPU_A10 | 16 | 33 ohm | 80 (J12-10) | F_A10 |
| 4 | 5 | CPU_A11 | 15 | 33 ohm | 81 (J12-11) | F_A11 |
| 5 | 6 | CPU_A12 | 14 | 33 ohm | 82 (J12-12) | F_A12 |
| 6 | 7 | CPU_A13 | 13 | 33 ohm | 83 (J12-13) | F_A13 |
| 7 | 8 | CPU_A14 | 12 | 33 ohm | 84 (J12-14) | F_A14 |
| 8 | 9 | CPU_A15 | 11 | 33 ohm | 77 (J12-7) | F_A15 |

**U_IN2 (74LVC541A, 3V3_FPGA, pins 1 and 19 to GND)**

| Ch | A pin | From (V3 net) | Y pin | Series R | Br pin | FPGA-side net |
|---|---|---|---|---|---|---|
| 1 | 2 | CPU_A16 | 18 | 33 ohm | 34 (J9-6) | F_A16 |
| 2 | 3 | CPU_A17 | 17 | 33 ohm | 35 (J9-7) | F_A17 |
| 3 | 4 | CPU_A18 | 16 | 33 ohm | 36 (J9-8) | F_A18 |
| 4 | 5 | CPU_A19 | 15 | 33 ohm | 37 (J9-9) | F_A19 |
| 5 | 6 | CPU_A20 | 14 | 33 ohm | 38 (J9-10) | F_A20 |
| 6 | 7 | CPU_A21 | 13 | 33 ohm | 39 (J9-11) | F_A21 |
| 7 | 8 | CPU_A22 | 12 | 33 ohm | 40 (J9-12) | F_A22 |
| 8 | 9 | CPU_A23 | 11 | 33 ohm | 41 (J9-13) | F_A23 |

**U_IN3 (74LVC541A, 3V3_FPGA, pins 1 and 19 to GND)**

| Ch | A pin | From (V3 net) | Y pin | Series R | Br pin | FPGA-side net |
|---|---|---|---|---|---|---|
| 1 | 2 | CPU_A24 | 18 | 33 ohm | 44 (J10-2) | F_A24 |
| 2 | 3 | CPU_A25 | 17 | 33 ohm | 48 (J10-6) | F_A25 |
| 3 | 4 | CPU_A26 | 16 | 33 ohm | 49 (J10-7) | F_A26 |
| 4 | 5 | CPU_A27 | 15 | 33 ohm | 50 (J10-8) | F_A27 |
| 5 | 6 | CPU_A28 | 14 | 33 ohm | 51 (J10-9) | F_A28 |
| 6 | 7 | CPU_A29 | 13 | 33 ohm | 52 (J10-10) | F_A29 |
| 7 | 8 | CPU_A30 | 12 | 33 ohm | 53 (J10-11) | F_A30 |
| 8 | 9 | CPU_A31 | 11 | 33 ohm | 54 (J10-12) | F_A31 |

**U_IN4 (74LVC541A, 3V3_FPGA, pins 1 and 19 to GND)**

| Ch | A pin | From (V3 net) | Y pin | Series R | Br pin | FPGA-side net |
|---|---|---|---|---|---|---|
| 1 | 2 | CPU_A0 | 18 | 33 ohm | 2 (J7-2) | F_A0 |
| 2 | 3 | CPU_A1 | 17 | 33 ohm | 3 (J7-3) | F_A1 |
| 3 | 4 | CPU_SIZ0 | 16 | 33 ohm | 4 (J7-4) | F_SIZ0 |
| 4 | 5 | CPU_SIZ1 | 15 | 33 ohm | 5 (J7-5) | F_SIZ1 |
| 5 | 6 | CPU_FC0 | 14 | 33 ohm | 6 (J7-6) | F_FC0 |
| 6 | 7 | CPU_FC1 | 13 | 33 ohm | 27 (J8-13) | F_FC1 |
| 7 | 8 | CPU_FC2 | 12 | 33 ohm | 17 (J8-3) | F_FC2 |
| 8 | 9 | CPU_RW | 11 | 33 ohm | 18 (J8-4) | F_RW |

**U_IN5 (74LVC541A, 3V3_FPGA, pins 1 and 19 to GND)**

| Ch | A pin | From (V3 net) | Y pin | Series R | Br pin | FPGA-side net |
|---|---|---|---|---|---|---|
| 1 | 2 | nCPU_AS | 18 | 33 ohm | 19 (J8-5) | F_nAS |
| 2 | 3 | nCPU_CBREQ (new: 68030 /CBREQ, PGA K1) | 17 | 33 ohm | 20 (J8-6) | F_nCBREQ |
| 3 | 4 | nSYS_RESET | 16 | 33 ohm | 21 (J8-7) | F_nSYS_RESET |
| 4 | 5 | nEXP_ACK (V3: nEXP_DEV_WAIT; slots A26, R10) | 15 | 33 ohm | 14 (J7-14) | F_nEXP_ACK |
| 5 | 6 | CPU_A2 | 14 | 33 ohm | 42 (J9-14) | F_A2 |
| 6 | 7 | CPU_A3 | 13 | 33 ohm | 55 (J10-13) | F_A3 |
| 7 | 8 | IDE_IORDY (J4/J6 pin 27, R69) | 12 | 33 ohm | 76 (J12-6) | F_IORDY |
| 8 | 9 | POWER_CONTROL_OUT (U65 pin 5, J24-2, R9/R46) | 11 | 1K | 23 (J8-9) | F_PWR_REQ |

**U_IN6 (74LVC541A, 3V3_FPGA, pins 1 and 19 to GND)**

The interrupt inputs. Each Br pin also drives one of the Au's LEDs (330 ohm to GND), and the 100 ohm keeps a bitstream that drives the LEDs from fighting U_IN6. Place U_IN6 by the control headers; the lines are slow. The three slot lines come straight from the slots: the old inward buffers are gone (U68, and U53's inward half).

| Ch | A pin | From (V3 net) | Y pin | Series R | Br pin | FPGA-side net |
|---|---|---|---|---|---|---|
| 1 | 2 | vINT5B (J4-31, R65) | 18 | 100 ohm | 114 (J17-2) | F_IRQ_IDE1 |
| 2 | 3 | vINT5C (J6-31, R66) | 17 | 100 ohm | 120 (J18-2) | F_IRQ_IDE2 |
| 3 | 4 | vINT4A (U36 pin 33) | 16 | 100 ohm | 115 (J17-3) | F_IRQ_UARTA |
| 4 | 5 | vINT4B (U36 pin 32) | 15 | 100 ohm | 121 (J18-3) | F_IRQ_UARTB |
| 5 | 6 | vINT1A (U33 pin 19, R64) | 14 | 100 ohm | 126 (J19-2) | F_nIRQ_RTC |
| 6 | 7 | nEXP_INT3A (slots B21, R58) | 13 | 100 ohm | 132 (J20-2) | F_nIRQ_EXP1 |
| 7 | 8 | nEXP_INT3B (slots A23, R18) | 12 | 100 ohm | 127 (J19-3) | F_nIRQ_EXP2 |
| 8 | 9 | nEXP_INT2A (slots A24, R19) | 11 | 100 ohm | 133 (J20-3) | F_nIRQ_EXP3 |

**U_CLK (74LVC1G34, 3V3_FPGA)**

| Pin | Net |
|---|---|
| 2 | A: CPU_CLK |
| 4 | Y: through 33 ohm to Br pin 22 (J8-8), F_CPU_CLK |
| 3 | GND |
| 5 | 3V3_FPGA |
| 1 | NC |

### 4.2 The CPU's data and control: U_DATA, U_CPU

**U_DATA (74LVC245A, 3V3_FPGA; pin 1 DIR = CPU_RW, pin 19 /OE = F_nDATA_OE from Br pin 108)**

D24-D31 for the FPGA's registers, interrupt vectors and the PTC. The FPGA only turns it on for writes it must see and for reads it answers itself.

| Ch | A pin (FPGA side) | A-side net | B pin (CPU side) | B-side net |
|---|---|---|---|---|
| 1 | 2 | F_D24, through 33 ohm to Br pin 95 (J13-11) | 18 | CPU_D24 |
| 2 | 3 | F_D25, through 33 ohm to Br pin 96 (J13-12) | 17 | CPU_D25 |
| 3 | 4 | F_D26, through 33 ohm to Br pin 97 (J13-13) | 16 | CPU_D26 |
| 4 | 5 | F_D27, through 33 ohm to Br pin 98 (J13-14) | 15 | CPU_D27 |
| 5 | 6 | F_D28, through 33 ohm to Br pin 109 (J14-11) | 14 | CPU_D28 |
| 6 | 7 | F_D29, through 33 ohm to Br pin 110 (J14-12) | 13 | CPU_D29 |
| 7 | 8 | F_D30, through 33 ohm to Br pin 111 (J14-13) | 12 | CPU_D30 |
| 8 | 9 | F_D31, through 33 ohm to Br pin 112 (J14-14) | 11 | CPU_D31 |

**U_CPU (74LVC244A, 3V3_FPGA; pin 1 /1OE = F_nDSACK_OE from Br pin 32, pin 19 /2OE = GND)**

Group 1 drives DSACK0/1 and then three-states them, since the 68882 shares them; R51/R52 stay as the pull-ups. Group 2 always drives STERM, CIIN, CBACK and BERR. R70 can stay on CBACK: the LVC output tolerates it, and it holds CBACK negated while U_CPU is unpowered.

BERR is push-pull, as BUSCTRL drives it today; only the CPU and U4 share nCPU_BERR, so it needs no pull-up. It moved here from U_MEM2 on 24 Nov 2026, to free a 5 V channel for SRAM_BA3 (Section 4.4). Its Br pin, 102 (J14-4), is on the far side of the Br from U_CPU's other pins, so its trace crosses the carrier, about 55 mm.

| Ch | In pin | From | Out pin | To (V3 net) |
|---|---|---|---|---|
| 1 | 2 | F_nDSACK0 (Br pin 46) | 18 | nCPU_DSACK0 |
| 2 | 4 | F_nDSACK1 (Br pin 31) | 16 | nCPU_DSACK1 |
| 3 | 6 | GND (unused) | 14 | open |
| 4 | 8 | GND (unused) | 12 | open |
| 5 | 11 | F_nSTERM (Br pin 33) | 9 | nCPU_STERM |
| 6 | 13 | F_nCIIN (Br pin 47) | 7 | nCPU_CIIN |
| 7 | 15 | F_nCBACK (Br pin 45) | 5 | Net_10, the 68030's /CBACK (PGA J1, R70); name it nCPU_CBACK |
| 8 | 17 | F_nBERR (Br pin 102) | 3 | nCPU_BERR |

### 4.3 DRAM strobes: U_DRAM1-U_DRAM3

On the board's 3V3, so the SIMM sockets take either kind of SIMM (Section 5). Put the 15 ohm resistors right at the outputs, on footprints that take 0-22 ohm.

Keep other signals off these three parts. A refresh switches all four CAS lines on U_DRAM2 together, and it can run in the middle of an SRAM cycle, so a line sharing that package can bounce while the SRAMs are being written. That is why SRAM_BA3 moved to U_MEM2 on 24 Nov 2026.

**U_DRAM1 (74LVC541A, board 3V3, pins 1 and 19 to GND)**

| Ch | A pin | From | Y pin | Series R | To (V3 net) |
|---|---|---|---|---|---|
| 1 | 2 | F_nRAS0 (Br pin 58) | 18 | 15 ohm | nDRAM_S1A_RAS |
| 2 | 3 | F_nRAS1 (Br pin 59) | 17 | 15 ohm | nDRAM_S2A_RAS |
| 3 | 4 | F_nRAS2 (Br pin 60) | 16 | 15 ohm | nDRAM_S3A_RAS |
| 4 | 5 | F_nRAS3 (Br pin 61) | 15 | 15 ohm | nDRAM_S4A_RAS |
| 5 | 6 | F_nRAS4 (Br pin 62) | 14 | 15 ohm | nDRAM_S1B_RAS |
| 6 | 7 | F_nRAS5 (Br pin 64) | 13 | 15 ohm | nDRAM_S2B_RAS |
| 7 | 8 | F_nRAS6 (Br pin 65) | 12 | 15 ohm | nDRAM_S3B_RAS |
| 8 | 9 | F_nRAS7 (Br pin 66) | 11 | 15 ohm | nDRAM_S4B_RAS |

**U_DRAM2 (74LVC541A, board 3V3, pins 1 and 19 to GND)**

| Ch | A pin | From | Y pin | Series R | To (V3 net) |
|---|---|---|---|---|---|
| 1 | 2 | F_nCAS0 (Br pin 67) | 18 | 15 ohm | nDRAM_CAS0 |
| 2 | 3 | F_nCAS1 (Br pin 68) | 17 | 15 ohm | nDRAM_CAS1 |
| 3 | 4 | F_nCAS2 (Br pin 69) | 16 | 15 ohm | nDRAM_CAS2 |
| 4 | 5 | F_nCAS3 (Br pin 70) | 15 | 15 ohm | nDRAM_CAS3 |
| 5 | 6 | GND (spare) | 14 | | open |
| 6 | 7 | F_DRAM_MUX (Br pin 73) | 13 | | DRAM_MUX (pin 1 of U26-U28, and of U71-U73 if fitted) |
| 7 | 8 | GND (spare) | 12 | | open |
| 8 | 9 | F_nDRAM_BUF_OE (Br pin 75) | 11 | | nDRAM_BUF_OE (new: pin 19 of U29-U32) |

**U_DRAM3 (74LVC541A, board 3V3, pins 1 and 19 to GND)**

WE split in two, two sockets each (the second address-mux set, if fitted, splits the address lines the same way).

| Ch | A pin | From | Y pin | Series R | To (V3 net) |
|---|---|---|---|---|---|
| 1 | 2 | F_nDRAM_WE (Br pin 72) | 18 | 0 ohm footprint | nDRAM_WE_A (new: U18/U19 pin 47) |
| 2 | 3 | F_nDRAM_WE (Br pin 72) | 17 | 0 ohm footprint | nDRAM_WE_B (new: U20/U21 pin 47) |
| 3 | 4 | GND (spare) | 16 | | open |
| 4 | 5 | GND (spare) | 15 | | open |
| 5 | 6 | GND (spare) | 14 | | open |
| 6 | 7 | GND (spare) | 13 | | open |
| 7 | 8 | GND (spare) | 12 | | open |
| 8 | 9 | GND (spare) | 11 | | open |

### 4.4 Memory selects, SRAM burst address and IPL: U_MEM1, U_MEM2

5 V outputs, so they drive CMOS-threshold inputs too. The byte lanes: nBE0 = D31-D24 (V3's LL), nBE1 = D23-D16 (LH), nBE2 = D15-D8 (UL), nBE3 = D7-D0 (UH).

**U_MEM1 (74AHCT541, +5V, pins 1 and 19 to GND)**

| Ch | A pin | From | Y pin | To (V3 net) |
|---|---|---|---|---|
| 1 | 2 | F_nSRAM_CE0 (Br pin 86) | 18 | nSRAM_BANK1_CE |
| 2 | 3 | F_nSRAM_CE1 (Br pin 87) | 17 | nSRAM_BANK2_CE |
| 3 | 4 | F_nSRAM_CE2 (Br pin 88) | 16 | nSRAM_BANK3_CE |
| 4 | 5 | F_nSRAM_CE3 (Br pin 89) | 15 | nSRAM_BANK4_CE |
| 5 | 6 | F_nBE0 (Br pin 90) | 14 | nSRAM_LL_SEL |
| 6 | 7 | F_nBE1 (Br pin 91) | 13 | nSRAM_LH_SEL |
| 7 | 8 | F_nBE2 (Br pin 92) | 12 | nSRAM_UL_SEL |
| 8 | 9 | F_nBE3 (Br pin 94) | 11 | nSRAM_UH_SEL |

**U_MEM2 (74AHCT541, +5V, pins 1 and 19 to GND)**

Both SRAM burst address bits come from here, so the SRAMs' A0 and A1 have the same 5 V part and the same delay. SRAM_BA3 took ch2 on 24 Nov 2026, from U_DRAM2 (Section 4.3); BERR, which had ch2, moved to U_CPU ch8. IPL0-2 need no pull-ups.

| Ch | A pin | From | Y pin | To (V3 net) |
|---|---|---|---|---|
| 1 | 2 | F_nFLASH_CE (Br pin 101) | 18 | nBFLASH_CE (U3 pin 22) |
| 2 | 3 | F_SRAM_BA3 (Br pin 25) | 17 | SRAM_BA3 (new: riser U6 B18) |
| 3 | 4 | F_nEXP_VMEM_CS (Br pin 26) | 16 | nEXP_VMEM_CS (slots A21) |
| 4 | 5 | F_SRAM_BA2 (Br pin 56) | 15 | SRAM_BA2 (new: riser U6 A18) |
| 5 | 6 | F_nIPL0 (Br pin 100) | 14 | nCPU_IPL0 |
| 6 | 7 | F_nIPL1 (Br pin 105) | 13 | nCPU_IPL1 |
| 7 | 8 | F_nIPL2 (Br pin 106) | 12 | nCPU_IPL2 |
| 8 | 9 | F_nEXP_VIO_CS (Br pin 28) | 11 | nEXP_VIO_CS (slots A30) |

### 4.5 The 68882's select: U_FPUCS

A 74AHCT138 on +5V, next to the 68882, decoding the CPU's own lines (FPGA doc section 16, "The 68882's select"). Y7 is low only for coprocessor cycles: FC = 7, A17 = 1, A19 = A16 = 0. Prefer a part whose sheet guarantees at least 2 ns minimum delay, for the 68882's CS hold; an F or ACT '138 also works, but not HCT or LS.

| Pin | Net |
|---|---|
| 1 (A), 2 (B), 3 (C) | CPU_FC0, CPU_FC1, CPU_FC2 |
| 6 (G1) | CPU_A17 |
| 4 (/G2A) | CPU_A19 |
| 5 (/G2B) | CPU_A16 |
| 7 (Y7) | nFPU_CS (U22 pin 29, U4 pin 14), which BUSCTRL pin 84 drove |
| 9-15 (Y6-Y0) | open |
| 16, 8 | +5V, GND |

### 4.6 IOCTRL: U11, rewired

An ATF1504AS-10 (the 5 V part) in TQFP-44, in U11's footprint. Its logic is `fpga/ioctrl/IOCTRL_REV1.PLD` (FPGA doc section 10). Every select and strobe is registered on the falling CPU_CLK edge from the FPGA's device code. Most of its nets are V3's DEVMAP nets: only the driver changes.

**Placement is free** (Jeff, 21 Nov 2026). Put it near the IDE buffers and the RTC, which take most of its lines, and keep the DEV_CODE lines from the Br short. Then reshuffle the pins to suit the routing: edit the PLD's Pin[] lines and rerun `fpga/ioctrl/check-ioctrl.ps1`, which takes seconds. Keep CPU_CLK on pin 37 (the global clock) and JTAG on 1, 7, 26 and 32.

| Pin | Signal | Dir | Net and loads |
|---|---|---|---|
| 1, 7, 26, 32 | TDI, TMS, TCK, TDO | | J11 pins 9, 5, 1, 3 (V3 nets Net_8 with R56, Net_471 with R57, Net_473, Net_474): unchanged |
| 2 | nIDE1_CSA | out | nIDE1_CSA: U39 pin 4, U4 pin 15 |
| 3 | nIDE1_CSB | out | nIDE1_CSB: U39 pin 3 |
| 5 | nIDE1_BUFFER_EN | out | nIDE1_BUFFER_EN: U37/U38 pin 19, U4 pin 16 |
| 6 | nIDE2_CSA | out | nIDE2_CSA: U42 pin 4 |
| 8 | nIDE2_CSB | out | nIDE2_CSB: U42 pin 3 |
| 10 | nIDE2_BUFFER_EN | out | nIDE2_BUFFER_EN: U40/U41 pin 19 |
| 11 | nIDE_RD | out | **nIDE_RD (new): U39 pin 5, U42 pin 5, U4 pin 18.** The IDE has its own read strobe now; on V3, U39 and U42 took nCPU_RD on pin 8. |
| 12 | nIDE_WR | out | nIDE_WR: U39/U42 pin 6, U4 pin 17 |
| 13 | nRTC_CS | out | nRTC_CS: U33 pins 13 and 14 (/CS and AS) |
| 14 | RTC_A_SEL | out | RTC_A_SEL: U33 pin 17 (DS), U34 pins 1 and 19 |
| 15 | RTC_D_SEL | out | RTC_D_SEL: U35 pin 19 |
| 18 | nUART_CSA | out | nUART_CSA: U36 pin 16 |
| 19 | nUART_CSB | out | nUART_CSB: U36 pin 17 |
| 20 | SYS_RESET_POS | out | SYS_RESET_POS: U36 pin 39 (the UART's reset) |
| 21 | nCPU_RD | out | nCPU_RD: U3 pin 24 (flash /OE), U6 A32 (SRAM /OE), U36 pin 24 (UART /IOR). It is NOT CPU_RW, held high until the FPGA has loaded. |
| 22 | spare | out | pin 1 of the probe header IOCTLPROBE; driven low |
| 23 | nSEVENSEGA_WR | out | nSEVENSEGA_WR: U9 pin 11 |
| 25 | nSEVENSEGB_WR | out | nSEVENSEGB_WR: U10 pin 11 |
| 27 | nSTATUSLED_WR | out | nSTATUSLED_WR: U7 pin 11, U4 pin 13 |
| 28 | nSYS_RESET | io | nSYS_RESET (R47 pull-up, D15 anode): driven low in reset, high for two clocks at release, otherwise Hi-Z, and read back |
| 30 | POWER_CONTROL_OUT | out | POWER_CONTROL_OUT: U65 pin 5, J24-2, R9/R46, and U_IN5 ch8 through 1K. High while the power-off bit is set, otherwise Hi-Z. |
| 31 | spare | out | pin 2 of the probe header IOCTLPROBE; driven low |
| 33 | nCPU_AS | in | nCPU_AS |
| 34, 35, 42, 43 | DEV_CODE0-3 | in | from Br pins 10, 11, 12, 13 (direct, Section 4.7) |
| 44 | nDEV_EN | in | from Br pin 24 (direct) |
| 37 | CPU_CLK | in | CPU_CLK (GCLK1) |
| 38 | CPU_RW | in | CPU_RW |
| 39 | nPWR_RESET_SINK | in | PWR_RESET_SINK: U65 pin 10, J25-2, D15 cathode (the power-on and reset-button reset, and the reset jumper) |
| 40 | FPGA_DONE | in | from Br pin 125 (direct) |
| 9, 17, 29, 41 | VCC | | +5V |
| 4, 16, 24, 36 | GND | | GND |

**Holding reset while IOCTRL is programmed: D15 (new, 26 Nov 2026).** Jeff fits J25, the reset jumper, whenever he reflashes a programmable part, so the whole system sits in reset. On V3 that worked because BUSCTRL turned PWR_RESET_SINK into nSYS_RESET and kept running. On V4, PWR_RESET_SINK reaches only U65 and IOCTRL pin 39, and IOCTRL is nSYS_RESET's only driver. IOCTRL's pins are high-Z while it is being programmed, and while it is blank (ATF1504AS data sheet, "ISP Programming Protection"; its pin-keepers are off). R47 would then release reset, and the CPU would run with every IOCTRL select floating.

D15, a BAT54 Schottky (SOT-23) or similar, fixes that. Its anode goes on nSYS_RESET and its cathode on PWR_RESET_SINK.
* **J25 and U65 hold reset directly.** With PWR_RESET_SINK low, D15 holds nSYS_RESET at about 0.3 V against R47's 0.5 mA, whatever IOCTRL is doing. Every nSYS_RESET input switches at TTL levels (0.8 V), except U1's AC04 (1.35 V).
* **IOCTRL still times the release.** Its pin 39 sees the same low, so when J25 comes off, it still waits its 1024 clocks and gives the two-clock high edge.
* **Resets from the other side stay where they are.** D15 blocks a low on nSYS_RESET, so the 68030's RESET instruction and IOCTRL's software reset (code 14) don't reach U65 or IOCTRL's pin 39.
* **No path between the supplies.** In standby nSYS_RESET is at 0 V, so D15 can't feed +5VSB into the main +5V.
* **Power-up.** While U65 holds reset as the main supply comes up, D15 holds nSYS_RESET low before IOCTRL is running.

**Fit J25 to program IOCTRL, and on a new board before its first power-up.** IOCTRL is blank then, and J25 holds reset until it has been programmed. Even with reset held, four IOCTRL outputs still need their pull-ups, and RTC_A_SEL its pull-down (Section 4.7).

### 4.7 Direct lines, pull-ups and pull-downs

**FPGA to IOCTRL, direct (3.3 V into IOCTRL's TTL inputs)**

| Br pin | Hole | Net | IOCTRL pin |
|---|---|---|---|
| 10 | J7-10 | DEV_CODE0 | 34 |
| 11 | J7-11 | DEV_CODE1 | 35 |
| 12 | J7-12 | DEV_CODE2 | 42 |
| 13 | J7-13 | DEV_CODE3 | 43 |
| 24 | J8-10 | nDEV_EN | 44 |
| 125 | J19-1 | FPGA_DONE (Br pin name DONE) | 40 |

**Pull-ups and pull-downs**

| Part | To | On | Why |
|---|---|---|---|
| RN1-RN5, 10K bussed x8 | 3V3_FPGA | the 35 active-low FPGA outputs, on the F_ side: F_nDSACK_OE, F_nSTERM, F_nCIIN, F_nCBACK, F_nBERR, F_nRAS0-7, F_nCAS0-3, F_nDRAM_WE, F_nDRAM_BUF_OE, F_nSRAM_CE0-3, F_nBE0-3, F_nFLASH_CE, F_nIPL0-2, F_nDATA_OE, F_nEXP_VMEM_CS, F_nEXP_VIO_CS and nDEV_EN; and two of the five spares on F_nDSACK0/1 | The Au ties PUDC_B high, so every FPGA pin floats while it configures. The strobes then stay negated, and U_CPU's inputs don't float. |
| RN6, 10K x4 | GND | DEV_CODE0-3 | IOCTRL's inputs sit at code 0 while the FPGA configures (its pin-keepers are off) |
| 100K | GND | FPGA_DONE (IOCTRL pin 40) | A missing Au reads as unconfigured; the Au's own pull-ups still give about 3.2 V |
| 10K each (new) | +5V | nCPU_AS and CPU_RW | The 68030 three-states both in reset. IOCTRL's AS-tied outputs depend on AS being high then, and U_IN4/U_IN5 inputs don't float. |
| 10K each, 4 (new, **required**) | +5V | nIDE1_BUFFER_EN, nIDE2_BUFFER_EN, RTC_D_SEL, nCPU_RD | These float whenever IOCTRL's pins do: while it is being programmed, and while it is blank. Reset doesn't turn their buffers off, and with the 68030 in reset, R/W's pull-up (read) points them at the CPU bus. U37/U38 and U40/U41 would both drive CPU_D16-D31, against each other, and U35 CPU_D24-D31. nCPU_RD is the flash's and SRAM's /OE and the UART's /IOR. |
| 10K (new, **required**) | GND | RTC_A_SEL | The same reason: it keeps U34 off RTC_D0-D7, and the RTC's DS low. |
| 10K each, 12 (optional) | +5V | nIDE1_CSA, nIDE1_CSB, nIDE2_CSA, nIDE2_CSB, nIDE_RD, nIDE_WR, nRTC_CS, nUART_CSA, nUART_CSB, nSEVENSEGA_WR, nSEVENSEGB_WR, nSTATUSLED_WR | Not needed while reset is held (D15 and J25, Section 4.6). The drives are in reset through U39/U42. The RTC can't be read or written with DS low and R/W at read. nCPU_RD and R/W cover the UART. /MR holds the '273s clear. **Without D15, fit all 16.** |

**Array commons.** Where a 10-pin bussed x8 array (RN1-RN6) brings out its common depends on the part. The schematic puts the rail on pin 10 and the signals on pins 1-4 and 6-9. That fits Yageo's YC358T, the T-type, which V4i uses: its common is on pins 5 and 10, joined inside. The L-type, YC358L, has its common on pins 1 and 6; wired this way, it shorts FPGA outputs together. Check any other part against its maker's circuit diagram.

**Until the Au has loaded,** the RN1-RN5 pull-ups sit at 0 V, since 3V3_FPGA comes from the Au. U_DRAM1-3 and U_MEM1/2 then assert the strobes behind them. That is harmless (FPGA doc section 12): IOCTRL holds reset while DONE is low, and holds nCPU_RD high, so neither the SRAM nor the flash can drive the data bus. While IOCTRL is blank, J25 (through D15) holds reset instead, and nCPU_RD's pull-up keeps it high.

### 4.8 The spare-pin header: U74

The FPGA's nine spare pins go straight to one 2x10 0.1" header, so they're in one place for debugging or later use (Jeff, 2026-11-24). It is the board's logic-analyzer header part, LOGICA-HDR-2x10 (hence a U number, like U4 and U69), with the same pinout, so an analyzer pod plugs straight in. The FPGA can then show internal signals on D0-D6 and make a state clock on CLK1 or CLK2; the old headers' clock pins lost their CPLD drivers (Section 6).

| U74 pin | Pod name | Net (new) | Br pin | Hole | Au pin | FPGA ball | Use |
|---|---|---|---|---|---|---|---|
| 3 | CLK1 | DBG_CLK1 | 103 | J14-5 | B24 | T14 | anything |
| 2 | CLK2 | DBG_CLK2 | 104 | J14-6 | B30 | R15 | anything |
| 19 | D0 | DBG_D0 | 16 | J8-2 | A5 | M6 | anything |
| 18 | D1 | DBG_D1 | 30 | J9-2 | A4 | P9 | anything |
| 17 | D2 | DBG_D2 | 74 | J12-4 | B17 | R6 | anything |
| 16 | D3 | DBG_D3 | 63 | J11-7 | B33 | K5 | anything; it also reaches the Au's Qwiic connector, which stays unplugged |
| 15 | D4 | DBG_D4 | 7 | J7-7 | A33 | G1 | slow or static only: diagonal to the clock |
| 14 | D5 | DBG_D5 | 9 | J7-9 | A45 | E5 | slow or static only: diagonal to the clock |
| 13 | D6 | DBG_D6 | 8 | J7-8 | A39 | C4 | static or slow only: CPU_CLK's pair partner on the Br, so its edges couple straight into the clock |
| 20 | GND | GND | | | | | |
| 1, 4-12 | (none), D15-D7 | open | | | | | as on U4 and U69 |

* **3.3 V only.** These are bare FPGA pins, with no translator and no series resistor, and not 5 V tolerant. Never wire one to the 5 V board. Checklist item 2 (Section 11) lists them among its exceptions.
* **D4-D6** carry static or slow signals only, such as a mode jumper or a status bit: never a clock, a strobe or a fast bus signal. As outputs, give them SLEW SLOW and DRIVE 4.
* **The order is free.** Swap the lines to suit the routing; pins 7, 8 and 9 keep their slow-or-static rule wherever they land. Record a swap in the workbook's spare rows (FPGA pins columns K and N, and the Br Wide footprint sheet's column E), then regenerate as in Section 10.
* **The HDL doesn't use them yet.** `fpga/roscoe_busctrl_au.xdc` lists all nine at its end, commented out, as dbg_clk1, dbg_clk2 and dbg_d0-dbg_d6. Uncomment the ones a design uses and add the ports to roscoe_top.v. Until then Vivado leaves them as inputs with a weak pull-down, its default for unused pins; while the FPGA loads, they float.
* **Placement:** just outside the Br's outline, for example along its notch edge, with the USB-C edge kept clear. The Br's lower face is only 11 mm up, too low for a pod's connector. The traces from pins 7-9 leave J7 on the side away from the clock (Section 3, Mechanics).

## 5 DRAM: the 3.3 V side and the SIMM supply

Everything that drives a SIMM pin runs from the board's 3V3, the ATX +3.3 V, so the sockets take 3.3 V or 5 V SIMMs (Jeff, 2026-11-23; FPGA doc section 2, "DRAM side at 3.3V").
* **3.3 V SIMMs** (Samsung KM44V16104AK) allow their inputs only 0.3 V above their supply, or 1.3 V for up to 15 ns. 5 V AHCT outputs break that; 3.3 V LVC outputs can't.
* **5 V SIMMs** have TTL inputs (the KM44C16104B's VIH is 2.4 V). A 3.3 V output reaches 2.9 V or more, about 0.5 V to spare.
* **LVC parts accept 5.5 V** on every input and port, so a 5 V SIMM's read data is safe on U29-U32.
* `fpga/roscoe_timing.xdc` checks the DRAM timing with these parts, at the drive their sheets guarantee, and it passes (FPGA doc section 16).

**Supplies**

| Net | Where | What |
|---|---|---|
| **VDRAM** (new) | U18-U21 pins 10, 30 and 59 (on VCC in V3) | Fed through a 3-pin header and shunt, next to the sockets, from 3V3 or VCC. Build it with the shunt on 3V3. All four sockets hold the same kind of SIMM: the data lines are shared, so a 5 V SIMM's read data would put 5 V on a 3.3 V SIMM's pins. A 5 V SIMM on 3.3 V just doesn't work; a 3.3 V SIMM on 5 V is overstressed. |
| VDRAM capacitors | by the sockets | 100 uF bulk, plus 10 uF by each pair of sockets: a CBR refresh fires every rank at once, several amps for about 100 ns. V4j also puts two 0.1 uF at each socket's VCC pins. |
| **3V3,** the ATX +3.3 V (U64 pins 1, 2, 12 and 13) | a pour to the DRAM area | On V3 it only reaches header J31. It now supplies the address muxes, U29-U32, U_DRAM1-U_DRAM3 and the VDRAM header. Four 3.3 V SIMMs draw well under 1 A on average. |
| **3V3 decoupling** | at U26-U32, U_DRAM1-U_DRAM3, and U71-U73 if fitted | 0.1 uF at each part, on 3V3. The capacitors beside U26-U32 are on VCC in V3: move them to 3V3, or those parts have no local bypass. The netlist doesn't say which capacitors they are (Section 2), so pick them out by where they sit on the PCB. U_DRAM1-U_DRAM3 (and U71-U73) are new and get new ones. |

**Address muxes: 74LVC257As, SOIC-16, on 3V3. One set on the ordered board**

U26-U28 drive all four sockets, as V3's '157s do. Each output has 22 ohm in series: one x4 array per mux, right at its outputs (RN7-RN9). The CY74FCT2257 chosen earlier had its 25 ohm inside; the LVC257A doesn't, and a single SIMM on the lines is a light load that would ring.

**One set first (Jeff, 25 Nov 2026).** Board space is tight around the muxes and the data buffers, so V4 starts with one set and gets the second if the layout has room. The layout had no room: the ordered board (V4Final) has one set.
* **What one set gives up:** each address line carries about 382 pF. At the LVC257A's guaranteed 24 mA a bit then takes 51-54 ns to settle, about as long as V3's AHC157s (51). Against the 4-clock DRAM access (one wait state), that misses the worst-case figures by about 12 ns on the column (tASC and tAA, before CAS) and about 8 ns on the row (tASR: the CPU's new address before RAS). Real parts are much quicker than those figures, the LVC257A more so than the AHC157, so like V3 it should work, but not by the data sheets.
* **If the board needs more margin:** the second set, or a second DRAM wait state in the FPGA. That is a 5-clock access that gives both the row and the column more time, one clock (62.5 ns at 16 MHz) more per access (FPGA doc section 16).
* **The second set:** U71-U73, three more 74LVC257As, with RN10-RN12. It takes sockets 3-4 (U20, U21), so each set drives two sockets (198 pF) and settles in 31 ns, which meets the worst case with one wait state. It needs nothing new from the FPGA: DRAM_MUX (U_DRAM2 ch6), the CPU address lines and J3's centre reach both sets, and WE is already split by socket pair. Sockets 3-4 then move from DRAM_A0-A11 to DRAM2_A0-A11 (new).

Both sets have the same pinout as V3's '157s, and the same SOIC-16 pattern: pin 1 S = DRAM_MUX (from U_DRAM2 ch6), pin 15 /OE = GND, pin 16 = 3V3 (VCC on V3), pin 8 = GND. U71-U73 take exactly the same inputs as U26-U28, pin for pin. Pin 15 was the '157's strobe and is the '257's output enable, on GND either way. S low selects the A (row) inputs and S high the B (column) inputs, as on V3: the FPGA drives DRAM_MUX high for the column, and U_DRAM2 doesn't invert.

| Mux (second set) | 1A (row) | 1B (col) | 1Y | 2A | 2B | 2Y | 3A | 3B | 3Y | 4A | 4B | 4Y |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| pin | 2 | 3 | 4 | 5 | 6 | 7 | 11 | 10 | 9 | 14 | 13 | 12 |
| U26 (U71) | DRAMMUXSHUFFLE (J3 centre: A25 or A13) | CPU_A2 | bit 0 | CPU_A14 | CPU_A3 | bit 1 | CPU_A15 | CPU_A4 | bit 2 | CPU_A16 | CPU_A5 | bit 3 |
| U27 (U72) | CPU_A17 | CPU_A6 | bit 4 | CPU_A18 | CPU_A7 | bit 5 | CPU_A19 | CPU_A8 | bit 6 | CPU_A20 | CPU_A9 | bit 7 |
| U28 (U73) | CPU_A21 | CPU_A10 | bit 8 | CPU_A22 | CPU_A11 | bit 9 | CPU_A23 | CPU_A12 | bit 10 | CPU_A24 | CPU_A13 | bit 11 |

**The 22 ohm arrays.** Bit n is net DRAM_AMn (new) between a mux and its array, and DRAM2_AMn (new) on the second set. The array pins below are for the usual 8-pin isolated x4 array (for example Bourns CAT16 isolated or Yageo YC164: R1 on pins 1-8, R2 on 2-7, R3 on 3-6, R4 on 4-5); check the pairing against the part you choose. V4j uses Yageo's YC324 (the same pairing, at 1.27 mm pitch) with the order reversed: 1Y on pins 4 and 5, down to 4Y on pins 1 and 8. Either order works, as long as each mux output and its SIMM line share one resistor.

| Mux pin | Array pins (mux side, SIMM side) | RN7 (U26), RN8 (U27), RN9 (U28) | Second set: RN10 (U71), RN11 (U72), RN12 (U73) |
|---|---|---|---|
| 4 (1Y) | 1, 8 | DRAM_A0, DRAM_A4, DRAM_A8 | DRAM2_A0, DRAM2_A4, DRAM2_A8 |
| 7 (2Y) | 2, 7 | DRAM_A1, DRAM_A5, DRAM_A9 | DRAM2_A1, DRAM2_A5, DRAM2_A9 |
| 9 (3Y) | 3, 6 | DRAM_A2, DRAM_A6, DRAM_A10 | DRAM2_A2, DRAM2_A6, DRAM2_A10 |
| 12 (4Y) | 4, 5 | DRAM_A3, DRAM_A7, DRAM_A11 | DRAM2_A3, DRAM2_A7, DRAM2_A11 |

* **Outputs:** with one set, DRAM_A0-A11 reach all four sockets (U18-U21), as on V3. With the second set, DRAM_A0-A11 reach U18 and U19 only, and DRAM2_A0-A11 (new) reach U20 and U21. The SIMM pins: A0 12, A1 13, A2 14, A3 15, A4 16, A5 17, A6 18, A7 28, A8 31, A9 32, A10 19, A11 29.
* **J3 (RAMSIZE)** stays: 1-2 (A25) for 64/128 MB SIMMs with 12-bit rows and columns, 2-3 (A13) for 16/32 MB SIMMs. It must agree with the FPGA's `RANK_64MB` parameter (1 for 1-2, the default).
* **Optional, for a later DRAM page-mode burst:** feed pin 3 (1B) of U26 (and U71) from SRAM_BA2 instead of CPU_A2, and pin 6 (2B) from SRAM_BA3 instead of CPU_A3. Outside a burst they equal A3:A2.

**Data buffers U29-U32: 74LVC245A on 3V3** (pin-compatible; the CPU stays on the B side)
* Pin 1 (DIR): CPU_RW, instead of nDRAM_DATA_EN. The net nDRAM_DATA_EN goes.
* Pin 19 (/OE): nDRAM_BUF_OE (from U_DRAM2 ch8), instead of GND.
* The A side (pins 2-9) reaches the SIMMs' DRAM_D0-D31, through 22 ohm arrays if the layout has room. They're optional (Jeff, 27 Nov 2026), and the ordered board has none. If they're fitted, the nets between the 245s and the arrays need new names, for example DRAM_DB0-DB31.
  * **Timing doesn't need them.** Write data is settled at the SIMM about 25 ns before CAS either way (FPGA doc section 16, tDS), and on reads they sit at the receiving end.
  * **They're overshoot margin for 3.3 V SIMMs.** LVC edges are stiff, and a 3.3 V SIMM's DQ pins allow only -1.3 V and VCC + 1.3 V for up to 15 ns. A rough model puts the ringing at about 1-2 V with one SIMM and no arrays, about 1 V with four SIMMs, and about 0.5 V with the arrays. 5 V SIMMs are inside their limits either way: a 3.3 V edge stays near their supply, and the KM44C16104B allows -2 V for up to 20 ns.
  * **Without them:** put U29-U32 as close to the sockets as they'll go, with the data lines over solid ground and clear of RAS, CAS and WE. On the first board, fit one 3.3 V SIMM in the far socket and scope a data line there during writes (FPGA doc section 15, item 10). If it goes above 4.6 V or below -1.3 V, run 5 V SIMMs.

**WE:** nDRAM_WE splits into nDRAM_WE_A (U18/U19 pin 47) and nDRAM_WE_B (U20/U21 pin 47), from U_DRAM3 ch1 and ch2 (Section 4.3). Two sockets' load (262 pF) damps each line; fit 15-22 ohm on the footprints if the first board shows undershoot with one SIMM.

**Placement:** U_DRAM1-U_DRAM3, the address muxes and U29-U32 close to the SIMM sockets, with any data arrays within about 1 cm of U29-U32.

## 6 Other V3 nets that change

| V3 net | Change |
|---|---|
| nCPU_RD | Driven by IOCTRL pin 21. **U39 and U42 leave it for nIDE_RD** (new, IOCTRL pin 11): pin 5 on the '541s, pin 8 on V3's '244s. U3 pin 24, U6 A32 and U36 pin 24 stay. |
| nBFLASH_WE | Deleted: U3 pin 31 (flash /WE) goes to CPU_RW. Flash writes are CE#-controlled. |
| nBFLASH_CE | Driven by U_MEM2 ch1 (name it nFLASH_CE if you like) |
| CPU_A2, CPU_A3 at the SRAM riser | U6 A18 moves to SRAM_BA2 (new, U_MEM2 ch4) and U6 B18 to SRAM_BA3 (new, U_MEM2 ch2). The burst counter drives the SRAMs' A0/A1; outside a burst they equal A2/A3. Every other A2/A3 load stays on the CPU's lines. |
| nCPU_AS | Adds U_IN5 ch1, IOCTRL pin 33 and a 10K pull-up to +5V. Loses J28. |
| CPU_RW | Adds U_IN4 ch8, IOCTRL pin 38, U_DATA DIR, U29-U32 DIR, U3 pin 31 and a 10K pull-up to +5V |
| CPU_CLK | Adds U_CLK and IOCTRL pin 37 |
| nSYS_RESET | Driven by IOCTRL pin 28; adds U_IN5 ch3 and D15's anode |
| PWR_RESET_SINK | Loses U58 pin 89; adds IOCTRL pin 39 and D15's cathode. U65 pin 10 and J25 stay. || 68030 /CBREQ (PGA K1) | New net nCPU_CBREQ, to U_IN5 ch2 (unconnected on V3) |
| Net_10 (68030 /CBACK, R70) | Driven by U_CPU ch7; name it nCPU_CBACK |
| nCPU_RMC | Deleted (only BUSCTRL took it); U2 pin B1 stays open |
| nCPU_HALT | No FPGA connection: R8 (R2 on V3) keeps it high, and U1 still drives the HALT LED from it |
| nDRAM_DATA_EN | Deleted (Section 5) |
| nDRAM_WE | Split into nDRAM_WE_A and nDRAM_WE_B (Section 5) |
| DRAM_A0-A11 | Through RN7-RN9: U26-U28's outputs move to DRAM_AM0-AM11 (new). It still reaches all four sockets; with the second mux set, sockets 3-4 move to DRAM2_A0-A11 (Section 5). |
| DRAM_MUX | Driven by U_DRAM2 ch6 instead of U58 pin 12. The second mux set, if fitted, adds pin 1 of U71-U73. |
| DRAMMUXSHUFFLE | Unchanged with one mux set; the second adds U71 pin 2. J3 is unchanged. |
| nEXP_DEV_WAIT | Renamed nEXP_ACK (slot pin A26, R10 1K); to U_IN5 ch4 |
| nEXP_INT3A, nEXP_INT3B, nEXP_INT2A | Straight to U_IN6 ch6, ch7, ch8. Rename them nEXP_IRQ1 (B21), nEXP_IRQ2 (A23) and nEXP_IRQ3 (A24). Their 10K pull-ups are R58, R18 and R19 (R58, R20 and R22 on V3). |
| nEXP_INT5A, nEXP_INT5D, nEXP_INT4C, nEXP_INT2B | Unused (slot pins A29, A22, B22, B23). R59 stays on nEXP_INT5A. V3's pull-ups on the other three are reused: R18 and R19 pull up nEXP_IRQ2 and nEXP_IRQ3, and R21 is one of IOCTRL's (4.7). A22, B22 and B23 are left unconnected on every slot (V4i): nothing on the board reads them. |
| vINT1A, vINT4A, vINT4B, vINT5B, vINT5C | To U_IN6 (Section 4.1) |
| vINT2A, vINT2B, vINT3A, vINT3B, vINT4C, vINT5A, vINT5D, vINT6A, vINT6B, vINT7A | Deleted, with the inward buffers, the PTC and the debug button |
| nEXP_8BDEV, nEXP_16BDEV, nEXP_32BDEV | No driver: slot pins B19, A20 and B20 are reserved. Delete the nets or leave them unconnected. |
| nEXP_CACHE_CTRL | Unused: slot pin A28 is left unconnected (V4i), and its pull-up is gone (V4j, which reuses the name R12 for an address array). |
| EXP_BC_CPLD1/2, EXP_DM_CPLD1/2, EXP_INT_CPLD2 | No driver: slot pins B26, B30, A31, B31 and B29 are unused. They still reach the logic headers' clock pins (U69, U23, U24); keep them as spare slot lines or delete them. An analyzer clock from the FPGA comes from U74's CLK1 and CLK2 instead (Section 4.8). |
| CPU_D16-D23 | Lose the PTC only |
| CPU_D16-D31 at the IDE data buffers | **Byte lanes swapped (Jeff, 29 Nov 2026).** DD0-DD7 now reach CPU_D24-D31 through U38's (IDE1) and U41's (IDE2) B pins, and DD8-DD15 reach CPU_D16-D23 through U37's and U40's. The bit order is kept: B1 is on D24 or D16, through B8 on D31 or D23. The A sides, J4, J6 and the DD7 pull-downs (R68, R67) are unchanged. Sector data now arrives in a PC's byte order, and the 8-bit registers are on the even byte, so the BIOS must change (Section 10). |
| Inter-CPLD, JTAG-chain and test nets | Deleted (EXTRA_*, nDEV8/16/32BITCS, nDEV_WAIT, nINT_ACK_CYCLES, nINTCTRL_CS, nPTC_CS, RESET_CONTROL_IN, CPU_CLK_DIV16, JTAG_*, *TESTP*) |

**Logic-analyzer headers.** Keep U4, U5, U23, U24, U25, U69 and U70: their CPU and expansion nets stay. U74, on the FPGA's spare pins, is a new one (Section 4.8). Re-point the pins whose nets go:
* U4 pin 18 (nPTC_CS): nIDE_RD.
* U4 pin 19: IDE_IORDY, added on V4f.
* U5 pin 4 (EXTRA_BC_DM1): nDRAM_BUF_OE.
* U5 pin 17 (nDRAM_WE): nDRAM_WE_B.
* U5 pin 18 (nDRAM_DATA_EN): nDRAM_WE_A.
* U24 pin 3 (EXP_INT_CPLD1) loses its net; the other clock pins keep the spare slot lines above.

## 7 Board fixes carried over

These are V4's fixes from before the FPGA: [TheoryOfOperations.md](TheoryOfOperations.md) sections 4-15, [changes.md](changes.md) CS0-CS3, and the glue-logic review of 2026-11-23. The CPLD-pin items fell away with the CPLDs; the FPGA design covers their jobs.

### 7.1 Pull-ups, pull-downs and other passives

| Net | Where | Part | On the boards (V3) | Reference |
|---|---|---|---|---|
| 68030 `/CDIS` (PGA H12), `/MMUDIS` (PGA F13) | to VCC | 10K pull-ups | R63 and R62 in V3 | CS0 0.1 |
| 68030 `/CBACK` (PGA J1) | to VCC | 10K pull-up | R70 in V3; U_CPU now drives it | CS0 0.1a |
| RTC `/IRQ` (`vINT1A`, U33 pin 19) | to VCC | 10K pull-up | R64 in V3 | CS0 0.2 |
| Reset button (`PWR_RSTBUTTON`: U66, J17 pin 1, U65 pin 12) | next to U65 | 10K pull-up to **`5VALWAYSON`**, U65's supply, not VCC. A filter capacitor, if any, goes to **GND**, not `5VALWAYSON` (corrected 10 Dec 2026; below the table) | C21, 1 uF to `5VALWAYSON`; no pull-up yet | CS0 0.3 |
| Power button (`POWERBTN_BT`: U67, J18 pin 1, U65 pin 13) | next to U65 | 10K pull-up to **`5VALWAYSON`**, as for the reset button | none: only U65's internal pull-up | added 27 Nov 2026: like the reset line, it runs out to a front-panel cable (J18) |
| `nCPU_DSACK0/1` | R51, R52 | **1K** (V2 says 10K) | 1K | TheoryOfOperations 4.5 |
| `nEXP_ACK` (connector A26) | R10 | **1K** | 1K (P2) | changes.md 1.5 |
| `nEXP_DATA_EN` (connector A27) | R48 | **1K** | 1K | TheoryOfOperations 13.2: a 10K release is too slow |
| IDE `INTRQ` (J4 and J6 pin 31) | each to GND | 10K pull-down | R65/R66 in V3 | changes.md 2.3 |
| IDE `DD7` (J4 and J6 pin 3) | each to GND | 10K pull-down | R67/R68 in V3 | changes.md 2.3 |
| IDE `IORDY` (J4/J6 pin 27, joined) | one, to VCC | 1K pull-up | R69 in V3 | changes.md 3.2 |
| IDE `/IOR`, `/IOW`, `/CS0`, `/CS1` | in series at the U39/U42 outputs, both ports | 22-33 ohm | none | ringing on the cable can double-clock a strobe |
| IDE `DA0`-`DA2` | in series at the U39/U42 outputs, both ports | 22-33 ohm (optional; left off for now) | none | a drive reads them only during a strobe, by which time they've settled |
| IDE `DD0`-`DD15` | in series on the IDE side of U37/U38/U40/U41 | 22-33 ohm (optional) | none | same reason, smaller effect |
| IDE `CSEL` (J4 and J6 pin 28) | to GND through a 2-pin jumper | jumper | not connected | lets cable select work |
| IDE `DASP` (J4 and J6 pin 39) | LED and series resistor to VCC | LED + 470 ohm | not connected | drive activity light |
| `CPU_CLK` (U1 pin 8) and `EBUS_CPU_CLK` (U1 pin 4) | in series at U1's outputs | 22-33 ohm | none | The 74AC04 (7.2) has fast edges, and both lines have several loads: the 68030, 68882, U_CLK, IOCTRL and headers on one, the three slots on the other. |
| U1 pins 1 and 5, the inputs of the two spare gates (their outputs `CPU_CLK_3` and `CPU_CLK_2` go nowhere) | to GND instead of `CLK_OUTPUT` | none | on `CLK_OUTPUT` | two AC outputs switching at the clock rate for nothing add noise and load Y1 |
| Spare inputs of every new '541, '244 and U53 | to GND | none | | CMOS inputs must not float |

The DRAM resistors and capacitors are in Section 5, and the FPGA's in Section 4.7.

**Reset-button rail (corrected 2026-11-22, and again 2026-12-10).** U65 runs from `5VALWAYSON` (+5VSB), and VCC is off in standby. A pull-up to VCC would hold the button line low in standby, which reads as a press. A capacitor to VCC drags the line low each time the main supply switches off, and pushes it above U65's supply, through U65's clamp diode, each time it switches on. So the pull-up goes to `5VALWAYSON`, and the power button's pull-up does too.
* **The capacitor goes to GND (2026-12-10).** This section first put it on `5VALWAYSON` as well, and V4 was built that way (C21). With the button up it holds no charge, and each press connects it across U65's supply, which has only C66 (0.1 uF). The supply dips to well under a volt, U65 resets, and main power goes off.
* Found building V4: [HowToBuild.md](HowToBuild.md) leaves C21 out, and [SchematicFixes.md](SchematicFixes.md) 4 has the fix. U65 debounces both buttons itself (150 ms), so 0.1 uF to GND is plenty, and none works too.

Keep the two spare 10K pull-ups R44/R45 on header J23. They made the CS0 rework easy.

### 7.2 Part changes

| Ref | V3 part | V4 part | Why |
|---|---|---|---|
| U37, U38, U40, U41 (IDE data) | SN74AHCT245 | unchanged | TTL input thresholds (changes.md P7); already fitted |
| U54-U57 (expansion data) | SN74AHC245 | **SN74AHCT245** | cards are then free to use TTL-level outputs |
| U35 (RTC data) | SN74AHC245 | **SN74AHCT245** | the DS12887 and the 68030 both promise only 2.4 V for a high |
| U26-U28 (DRAM address muxes) | SN74AHC157D | **74LVC257A, SOIC-16 (same pattern), on 3V3; every output through 22 ohm (RN7-RN9). No second set on the ordered board.** | Section 5 |
| U29-U32 (DRAM data) | 74HCT245D | **74LVC245A on 3V3** | Section 5. The HCT245 takes 28 ns through, 58 to turn on and 50 to turn off at worst case (TI SCLS020); the LVC245A 6.3, 8.5 and 7.5. |
| U49-U52 (expansion address A0-A31) | 74AHC244D | **74AHCT541** | TTL thresholds (below). The flow-through pinout routes the bus straight across: A1-A8 on pins 2-9, Y1-Y8 on pins 18-11. Both enables (pins 1 and 19) to GND, as now. Any channel order works, as long as each signal's input and output share a channel: V4j reorders the bits within each package to suit the layout, and U53's signals too. |
| U53 (expansion control out) | 74AHC244D, mixing directions with U68 | **74AHCT541, outward only:** ch1 CPU_RW to EXP_RW, ch2 nCPU_AS to nEXP_CPU_AS, ch3 nSYS_RESET to nEXP_SYS_RESET, ch4 CPU_SIZ0 to nEXP_CPU_SIZ0, ch5 CPU_SIZ1 to nEXP_CPU_SIZ1; ch6-ch8 inputs to GND | Of the inward lines only three remain, and they go straight to U_IN6, an LVC part with 5 V-tolerant TTL inputs. So U68 goes (Section 2). |
| U34 (RTC address onto the DS12887's AD bus) | 74AHC244D | **74AHCT541**, rewired flow-through | TTL thresholds for `CPU_A0`-`A7`. A0-A7 (pins 2-9) take `CPU_A0`-`A7`, and Y0-Y7 (pins 18-11) drive `RTC_D0`-`D7`. Both enables (pins 1 and 19) stay on `RTC_A_SEL`. |
| U39, U42 (IDE control and DA0-DA2) | 74AHC244D | **74AHCT541**, rewired flow-through | TTL thresholds for `CPU_A5`-`A7`, and for IOCTRL's strobes. A0-A7 (pins 2-9) take nSYS_RESET, the port's CSB and CSA, nIDE_RD, nIDE_WR, `CPU_A7`, `A6` and `A5`. Y0-Y7 (pins 18-11) drive the port's RESET, /CS1, /CS0, /IOR, /IOW, DA2, DA1 and DA0, the four strobes through their 22 ohm (7.1). Both enables (pins 1 and 19) on GND, as now. |
| U7, U9, U10 (POST latches) | 74HC273D | **74HCT273** | Their D inputs come straight off `CPU_D24`-`D31`. Same pinout. |
| U1 (CPU clock fan-out, reset and halt LEDs) | 74HC04D | **74AC04** | **Edge rate.** One HC04 output (4 mA) drives `CPU_CLK` to the 68030, the 68882, U_CLK, IOCTRL, U70 and U8. The 68030 wants each clock edge through 0.8-2.0 V within 5 ns (#4/#5). An HC04's falling edge through that band can take 5-7 ns at worst case (about 3 typical); an AC04 with the 7.1 series resistor about 2-3 ns. Same pinout. |
| Y1 (CPU clock) | 20 MHz on the schematic; 12 or 16 MHz fitted | **16 MHz** | The FPGA's timing is closed at 16 MHz. At 20 MHz the AS, DSACK, BERR and select paths fail by 3-6 ns (FPGA doc section 16). |

**Why AHCT and HCT (glue-logic review, 2026-11-23).**
* An AHC or HC input needs 0.7 x VCC for a high: 3.15 V at 4.5 V, 3.85 V at 5.5 V (Nexperia's 74AHC138 sheet in `datasheets/`).
* The 68030 only promises 2.4 V (VOH at 400 uA, 1991 data sheet), and so do the DS12887 and ATA drives. A card with 3.3 V outputs can't reach it at all.
* V3 works because the 68030's outputs swing nearly to 5 V into CMOS loads, but nothing guarantees that.
* AHCT and HCT inputs switch at TTL levels (VIH 2.0 V), and the parts cost the same. AHCT is a little slower than AHC (the 74AHCT541 is 9.5 ns at 50 pF), which these buses don't notice.

## 8 Expansion connector

Address, data, R/W, SIZ, the clock, reset, power and grounds stay as they are (FPGA doc section 15, item 13). The control pins:

| Pin | V3 | V4 |
|---|---|---|
| B21 | nEXP_INT3A | **nEXP_IRQ1**, bussed to every slot, 10K pull-up (R58), to U_IN6 |
| A23 | nEXP_INT3B | **nEXP_IRQ2**, bussed, 10K pull-up (R18), to U_IN6 |
| A24 | nEXP_INT2A (symbol: EXP_nVIDRFSH_INT) | **nEXP_IRQ3**, bussed, 10K pull-up (R19), to U_IN6 |
| A26 | nEXP_DEV_WAIT | **nEXP_ACK**, 1K pull-up (R10); the card ends its cycle with it |
| A27 | nEXP_DATA_EN | unchanged: the card drives the expansion data buffers' DIR (U54-U57), 1K pull-up (R48) |
| A21 | nEXP_VMEM_CS | **nEXP_VMEM_CS** from the FPGA (U_MEM2 ch3): 0x5000_0000-0x50FF_FFFF, 16 MB, bussed |
| A30 | nEXP_VIO_CS | **nEXP_VIO_CS** from the FPGA (U_MEM2 ch8): 0x3000_0500-0x3000_05FF, bussed |
| A20, B19, B20 | the old 16-, 8- and 32-bit selects | **reserved** |
| A29 | nEXP_INT5A | **unused**: still bussed to every slot, with a 10K pull-up (R59) |
| A22, B22, B23 | nEXP_INT5D, 4C, 2B | **unused**, not connected |
| A28 | nEXP_CACHE_CTRL | **unused**, not connected |
| A31, B31, B29 | EXP_DM_CPLD1/2, EXP_INT_CPLD2 (old CPLD spares) | **unused** |
| B26, B30 | EXP_BC_CPLD1/2 (CS1's VMEM busy/grant) | **unused**: no card uses them |

**Card windows,** all ended by nEXP_ACK: 8-bit in all of 0x3 except the on-board devices in 0x3000_0000-0x3000_08FF; 16-bit in 0x4100_0000-0x4FFF_FFFF; 32-bit in all of 0x5. A card that decodes its own address can use any of it; one that doesn't, like the VGA card, uses the two selects. `changes.md`'s card rules (1.4, 1.6) still describe busy/grant and the old selects: rewrite them before the next card is designed.

## 9 Names, silkscreen and layout

* **Expansion connector:** the names of Section 8.
* **SIMM supply header:** silkscreen its positions "3.3V" and "5V", and "SIMM VCC: check the chips first". All four sockets must hold the same kind of SIMM.
* **The DRAM address nets:** DRAM_AM0-AM11 between the muxes and their arrays; with the second mux set, DRAM2_AM0-AM11 and DRAM2_A0-A11 for sockets 3-4. Or names of your choice (Section 5).
* **FPGA-side nets:** the F_ prefix (introduction).
* **The Au:** silkscreen "Qwiic: leave unplugged" by the module. Load the Roscoe bitstream into the Au's flash before fitting it: any bitstream that drives Roscoe's input pins fights the translators.
* R51/R52: show the fitted 1K value.
* SRAM riser: the fitted parts are Renesas R1RP0416D, 12 ns (`datasheets/R1RP0416D_Series.pdf`), not the IS61C25616AL-10 its schematic names.
* RTC symbol: DS12887, not "DS12877".
* U3: the symbol is SST39SF010A, but the footprint is wired for, and fitted with, an SST39SF040 (A17/A18 on pins 30/1).
* Sheet 2: the "common cathode" note is wrong; the displays' common pins go to +5V.
* **IOCTRL's spare pins** 22 and 31: a 2-pin probe header, IOCTLPROBE (the main board's J14 on V4f, not the Br's J14).
* **J25:** silkscreen "HOLD RESET". Fit it to program IOCTRL, and on a new board before its first power-up (Section 4.6).
* **U74:** silkscreen "FPGA 3.3V ONLY", and the pod names CLK1, CLK2, D0-D6 and GND by its pins.* **Placement:** the input translators at the Br's headers, over solid ground, under the Br if you like; U_DRAM1-U_DRAM3 and the address muxes by the SIMM sockets, with their arrays right at the muxes' outputs (and room for the second set if you can find it); U29-U32 as close to the sockets as they'll go (Section 5); IOCTRL near the IDE buffers and the RTC; U_FPUCS next to the 68882; U_IN6 by the control headers; U74 just outside the Br's outline.

## 10 Programmable parts

* **FPGA:** the HDL is `fpga/hdl` (roscoe_top.v, busctrl.v, dramctrl.v, intctrl.v), with the pins in `fpga/roscoe_busctrl_au.xdc` and the I/O timing in `fpga/roscoe_timing.xdc`.
  * `fpga/hdl/check-hdl.ps1` simulates it and builds it against both files, but doesn't write a bitstream yet.
  * Still to write: the SRAM's synchronous cycles and bursts, and the new PTC (FPGA doc section 15, item 2).
  * `roscoe_timing.xdc` still models two address-mux sets (`socks_addr` = 2). Set for one set, its worst-case column and row checks fail (Section 5), and Vivado then pads RAS's route trying to meet the row's hold check, so it was left at 2 until the layout settled. It has now settled on one set (V4Final), so there's a choice to make, and discuss before the HDL changes. Either keep one wait state, which like V3 should work but misses the data sheets' worst case, and test it on the boards. Or add the second wait state in `dramctrl.v` and set the timing file for one set.
* **IOCTRL:** `fpga/ioctrl/IOCTRL_REV1.PLD`, checked by `fpga/ioctrl/check-ioctrl.ps1`, which also writes the JED. Program it through J11, with J25 fitted (Section 4.6).
* **U65, the ATtiny24A power controller:** `firmware/PowerControlModule/main.c`, the build V3 runs. Its `PWR_OK()` at line 150 shifts by the PINA register instead of bit 7. But as XC8 compiles it, it reads "PWR_OK high and the power button released", so it works unless the button is held for about 2 s at switch-on ([HowToBuild.md](HowToBuild.md) 1.4).
* **The BIOS, for the swapped IDE byte lanes (Section 6).** A V3 BIOS reads the wrong byte lane on V4, so it won't find the drives until this changes.
  * Sector and IDENTIFY data now arrive in a PC's byte order, so the per-word swap goes. TheoryOfOperations 12.3 describes V3's order.
  * The 8-bit task-file registers are now on D31-D24, the even byte. The IDE window (0x4000_0000-0x4000_03FF) is a 16-bit port in `busctrl.v`, so read and write each register at its even byte address, where V3 used the odd one. DA0-DA2 are CPU_A5-A7, so the registers sit 0x20 apart.
  * The fast Data-register window (+0x800) changes only in its byte order.
* **Everything else software sees differently on V4**, from the memory map and interrupt vectors to the PTC, reset and the new bus errors, is in [V3ToV4.md](V3ToV4.md).
* **If an FPGA pin moves during layout:** change the workbook, run `fpga/gen-xdc.ps1` and `fpga/gen-pinlist.ps1`, regenerate the DipTrace files, then rerun `fpga/check-xdc.ps1` and `fpga/hdl/check-hdl.ps1` for timing.
  * Within a group most signals can swap freely.
  * But the half-clock outputs (nDSACK0/1, nDSACK_OE, DEV_CODE0-3, nDEV_EN, nCIIN, nSTERM, nCBACK) and AS must stay together in bank 35, and SRAM_BA2/3 and the card selects with them (FPGA doc section 7).

## 11 Checklist before ordering

1. **Netlist against the pin list:** every Br pin's net matches `fpga/BrWide_pinlist.csv`, through the translator channels of Section 4.
2. **No FPGA pin on 5 V:** no Br signal pin connects to anything but its translator, except DEV_CODE0-3, nDEV_EN and DONE into IOCTRL, and the nine spare pins, which reach only U74.
3. **Supplies:**
   * 3V3_FPGA reaches only U_IN1-U_IN6, U_CLK, U_DATA, U_CPU and RN1-RN5.
   * The board's 3V3 reaches the DRAM side.
   * No 0.1 uF at a 3V3 part (U26-U32, U_DRAM1-U_DRAM3, and U71-U73 if fitted) is still on VCC.
   * VDRAM reaches only the SIMM sockets' VCC pins, its header and its capacitors.
   * No SIMM pin (address, RAS, CAS, WE, DQ) connects to +5 V logic.
4. **IOCTRL:** its pins match `IOCTRL_REV1.PLD`, and `check-ioctrl.ps1` passes after any pin reshuffle. D15 is in, anode on nSYS_RESET, and so are the four required pull-ups and RTC_A_SEL's pull-down (Section 4.7).
5. **Every translator input is driven or tied** (spare channels to GND), with the /OE pins as specified. Wire the '541s by their own pinout: A1-A8 on pins 2-9, Y1-Y8 on pins 18-11.
6. **The deleted nets are gone:** none of Section 6's deleted nets, and no CPLD footprint, remains.
7. **The CS0-CS3 reworks are all on the schematic:** the CPU and RTC pull-ups, the reset filter, R10, R48, the AS and RW pull-ups, the IDE pull-downs and IORDY. None should need a patch wire on V4.
8. **Mechanics:**
   * the mirrored pattern for the upside-down Br: Bank A and Control on the left, Bank B on the right, pin 1 at J7-1;
   * the four mounting holes, and parts under the Br clear of the DF40 receptacles;
   * the socket and spacer heights, and USB-C access with the Au on top;
   * a 3D check in DipTrace, with the model's holes on the pads (Section 3).
9. **Clock:** Y1 at 16 MHz, and U_CLK's 33 ohm and the quiet zone around Br pin 22, with the traces from pins 7-9 to U74 leaving J7 on the far side from it.
10. **DRAM address muxes:** with one set, DRAM_A0-A11 reach all four sockets; with two, sockets 3-4 are on DRAM2_A0-A11 from U71-U73. Either way every mux output goes through its 22 ohm array.

## 12 For a later board

**Supply protection.** Version 1.11 added an LTC4218 hot-swap controller and a MOSFET on each ATX rail, with their power-good outputs on PWR_OK. Jeff will try the circuit on its own first, so V4 went without it. [PowerSupply.md](PowerSupply.md) keeps the design, worked out against V4j.

## Revision history

Bump the version with every change to this document, and add a row.

| Version | Date | Changes |
|---|---|---|
| 1.0 | 25 Nov 2026 | First numbered version. It covers every change through 24 Nov 2026, including the 3.3 V DRAM side (23 Nov), the mirrored pattern for the upside-down Br, the spare-pin header U74, and the SRAM_BA3 and BERR buffer swap (24 Nov). |
| 1.1 | 25 Nov 2026 | **DRAM address muxes (Section 5):** the 22 ohm arrays are named RN7-RN12, one per mux, with a table of their pins. The mux-side nets are DRAM_AM0-AM11 and DRAM2_AM0-AM11. Added notes on the '257's pin 15 and S polarity. Section 6 gains DRAM_MUX and DRAMMUXSHUFFLE. **Decoupling:** U26-U32's capacitors move from VCC to 3V3 (Section 5's supply table), with a check in Section 11. **Correction (Section 2):** V3 draws the 0.1 uF capacitors on the SUPPORT sheet, not the CPLD sheets. |
| 1.2 | 25 Nov 2026 | **One set of address muxes (Jeff, for board space):** U26-U28 with RN7-RN9 drive all four sockets. The second set (U71-U73, RN10-RN12) is added if the layout has room. Section 5 says what one set gives up at worst case and the fallback, a second DRAM wait state; Sections 1, 4.3, 6, 7.2, 9, 10 and 11 follow, with a new checklist item 10. |
| 1.3 | 26 Nov 2026 | **Reset diode D15 (Section 4.6):** J25 holds the system in reset again while IOCTRL is programmed or blank. IOCTRL is nSYS_RESET's only driver and its pins float during programming, so a BAT54 from nSYS_RESET to PWR_RESET_SINK lets J25 and U65 hold reset directly. **IOCTRL's pull-ups (Section 4.7):** 10K pull-ups on nIDE1_BUFFER_EN, nIDE2_BUFFER_EN, RTC_D_SEL and nCPU_RD, and RTC_A_SEL's pull-down, are now required; the other 12 are optional with D15. Sections 1, 4.7, 6, 9, 10 and 11 follow. |
| 1.4 | 27 Nov 2026 | **Power-button pull-up (Section 7.1):** a 10K from POWERBTN_BT to 5VALWAYSON, like the reset button's. U65 pin 13 had only the ATtiny's internal pull-up, and J18 takes a front-panel cable. The V4e schematic has it (R153). |
| 1.5 | 27 Nov 2026 | **Numbers matched to the V4e schematic.** U34 is a **74AHCT244** (Section 7.2): it has V3's pinout, so it drops in, where a '541 needs new routing. The slot IRQ pull-ups are R58, **R18 and R19** (Sections 4.1, 6 and 8). On V3 they were R58, R20 and R22, and V4e uses R20 and R22 for IOCTRL. V4e reuses V3's R21 too, so slot pins A22, B22 and B23 have no pull-up. One on each is optional (Section 6). The HALT pull-up is **R8** (R2 on V3; Section 6). |
| 1.6 | 27 Nov 2026 | **DRAM data arrays optional (Section 5; Jeff, for board space).** The 22 ohm arrays on DRAM_D0-D31 are fitted only if the layout has room. Timing doesn't need them: they're overshoot margin for 3.3 V SIMMs. Without them, U29-U32 go as close to the sockets as they'll go, and the first board gets a scope check, with 5 V SIMMs as the fallback. Section 9's placement follows. |
| 1.7 | 27 Nov 2026 | **Matched to the V4f schematic.** U34, U39 and U42 are **74AHCT541s**, rewired flow-through (Section 7.2). For U34 that replaces 1.5's '244. Sections 4.6 and 6 give U39's and U42's new pins. Section 6's logic headers follow V4f: U5 pins 4, 17 and 18 carry nDRAM_BUF_OE, nDRAM_WE_B and nDRAM_WE_A, and U4 pin 19 takes IDE_IORDY. IOCTRL's spare pins 22 and 31 go to a 2-pin probe header (Sections 4.6 and 9). |
| 1.8 | 27 Nov 2026 | **IDE DA0-DA2 resistors optional (Section 7.1; Jeff, left off for now).** The 22 ohm stays on /IOR, /IOW, /CS0 and /CS1. DA0-DA2 run straight from U39 and U42 to the connectors: a drive reads them only during a strobe, by which time they've settled. |
| 1.9 | 28 Nov 2026 | **Matched to the V4i schematic.** Slot pins A22, B22 and B23 (nEXP_INT5D, 4C, 2B) and A28 (nEXP_CACHE_CTRL) are left unconnected on every slot. The optional pull-ups on A22, B22 and B23 go, and so does R12 (Sections 6 and 8). **Array commons (Section 4.7):** a note on where a bussed array's common comes out. V4h's Yageo L-type arrays shorted FPGA outputs together; V4i uses the T-type. |
| 1.10 | 29 Nov 2026 | **Matched to the V4j schematic.** The DRAM address arrays are Yageo YC324 with the pin order reversed; either order works (Section 5). The expansion address buffers' channel order is free (7.2). Two 0.1 uF at each SIMM socket (Section 5). nEXP_CACHE_CTRL's pull-up is gone, and V4j reuses the name R12 (Section 6). |
| 1.11 | 29 Nov 2026 | **Supply protection (new Section 12; Jeff).** An LTC4218 hot-swap controller and a TO-220 MOSFET on each of +5V and 3V3, at U64, with both power-good outputs on PWROK_ATX. The full design is in the new [PowerSupply.md](PowerSupply.md). Sections 1, 4, 5, 6, 9, 10 and 11 follow, with a new checklist item 11. |
| 1.12 | 29 Nov 2026 | **The board is ordered, without the supply protection (Jeff will try it first).** V4 went to fabrication from RoscoeMainboardV4Final and RoscoeV4PCBFinal, Gerbers in `schematic/RoscoeV4PCBFinal_gerber.zip` (introduction). 1.11's edits to Sections 1, 4, 5, 6, 9 and 11 are undone, and Section 12 now just says the protection isn't on V4; [PowerSupply.md](PowerSupply.md) keeps it. Section 10 keeps the note on U65's firmware. |
| 1.13 | 29 Nov 2026 | **Matched to V4Final, the schematic the board was ordered from.** Its signals are V4j's. It drops eight 0.1 uF, among them C26 (3V3_ATX) and C112 (+3V3_FPGA); see PCBtodo 3. The board has one set of address muxes and none of the optional parts: no second mux set, no DRAM data arrays, no IDE DA0-DA2 resistors, and only the four required IOCTRL pull-ups. Sections 1, 5 and 7.2 say so. **Section 10:** with one set settled, the DRAM timing is a choice to make: keep one wait state and test, or add a second. **Section 12** is now "For a later board", and adds the IDE byte order. |
| 1.14 | 29 Nov 2026 | **IDE byte lanes swapped on V4 (Jeff).** V4Final, re-exported at 7:30 PM, puts DD0-DD7 on CPU_D24-D31 and DD8-DD15 on CPU_D16-D23 (Section 6). The BIOS must change to match (Section 10), and the item leaves Section 12. The board was rerouted and its Gerbers rebuilt (introduction); every pad is where it was. |
| 1.15 | 29 Nov 2026 | Section 10 points to the new [V3ToV4.md](V3ToV4.md), which lists every change software sees between V3 and V4. |
| 1.16 | 10 Dec 2026 | **Section 10, U65's firmware:** `PWR_OK()` at main.c line 150 works as XC8 compiles it, as V3 shows. The note no longer says to fix it before programming V4's ATtiny (HowToBuild 1.4). |
| 1.17 | 10 Dec 2026 | **Section 7.1, the reset button's capacitor:** it goes to GND, not `5VALWAYSON`. On `5VALWAYSON` (V4's C21), each press pulled U65's supply down and turned main power off (found building V4; HowToBuild 1.1, SchematicFixes 4). The pull-ups stay on `5VALWAYSON`. |
