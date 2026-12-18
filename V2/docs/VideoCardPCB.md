# Roscoe video card: schematic and PCB

**Version 0.3, 18 Dec 2026. Phase 5 of [VideoCard.md](VideoCard.md): what the card's schematic and PCB need, and a script that checks the schematic.** The schematic and the layout are drawn in DipTrace, as for every Roscoe board. This document gives the parts, every connection, the check, and the layout's rules. The design behind them is VideoCard.md's, agreed on 17 Dec 2026. Nothing here changes it.

| Piece | Where | State |
|---|---|---|
| The Br's DipTrace part | [`Card_BrWide.libxml`](../fpga/video/Card_BrWide.libxml) (footprint) and [`Card_BrWide.elixml`](../fpga/video/Card_BrWide.elixml) (symbol, with the footprint), from [`gen-card-diptrace.ps1`](../fpga/video/gen-card-diptrace.ps1) | Made on 17 Dec 2026 and checked against the pin list: 136 pads where the pin list puts them, 136 pins named by their nets, and the clock mark on S_CLK. Not yet imported into DipTrace. |
| Every connection | [`card_net.csv`](../fpga/video/card_net.csv), from [`gen-card-net.ps1`](../fpga/video/gen-card-net.ps1), and Section 3 | Done: 482 pins, 61 of them open, on 165 nets |
| The schematic's check | [`check-card-net.ps1`](../fpga/video/check-card-net.ps1) (Section 4) | Tested on 22 made-up netlists: the 5 good ones pass, and each of the 17 with a planted fault fails |
| The schematic | | Not drawn |
| The layout | Section 5 | Not started. Its height waits for the SIMM measurement (Section 6). The Hd's 3D model is in, and 5.2 and 5.3 use it. TI's data sheets are in too, and the translators' land patterns agree with them (Section 2). |

**The pin list changed in one way for this:** J2 now has V4's logic-analyser pinout, LOGICA (3.6). Only the J2 pin numbers in [`card_pins.csv`](../fpga/video/card_pins.csv) moved. The FPGA's balls are the same, and all 92 still match [`card.xdc`](../fpga/video/card.xdc).

## 1 How to use this

1. **Import the Br's part.** In DipTrace's Component Editor, Library > Import > DipXML, and pick `fpga/video/Card_BrWide.elixml`. It brings the footprint with it. The footprint alone is `Card_BrWide.libxml`, for the Pattern Editor.
2. **Draw the schematic** from Section 3. Name the nets as it does: the check doesn't need the names, but its messages are easier to read with them.
3. **Export the netlist** in KiCad's form, as V4's [`RoscoeMainboardV4Final.net`](../schematic/RoscoeMainboardV4Final.net) was (File > Export > Netlist), and check it, from `V2`:

   ```powershell
   powershell -ExecutionPolicy Bypass -File fpga\video\check-card-net.ps1 -Netlist <the .net file>
   ```

   Put right what it finds until it says PASS.
4. **Lay the card out** by Section 5.
5. **Before ordering the PCB,** run phase 4's pin test on the bench (VideoCard.md 15.4), and settle what Section 6 lists.

If the pins ever change, run the generators again, in this order: `gen-card-pins.ps1`, `gen-card-net.ps1`, `gen-card-diptrace.ps1`. Then change `card.xdc` to match and run `check-video.ps1` (VideoCard.md 13.2).

## 2 Parts

| Ref | Part | DipTrace part | Notes |
|---|---|---|---|
| Edge | Gold fingers, 98 | `EXP_BUS_EDGE_CARD`, pattern `16BIT_ISA_EDGE`: Jeff's, from the VGA card's library ([`DC_VideoAdapterRoscoe.eli`](../schematic/VGA/DC_VideoAdapterRoscoe.eli)) | Its pins are numbered as V4's slots, A1-A31, B1-B31, C1-C18 and D1-D18. Its pin **names** are V3's (A26 is EXP_nCPU_DEV_WAIT there, and D2 is spelled EXP_De3): go by the numbers. |
| BR | Alchitry Br V2 Wide, with the Pt on it and the Hd on the Pt | `Card_BrWide_V2`, from `Card_BrWide.elixml` | A symbol in three parts (Bank A, Bank B, Control). Its pins are named by the card's nets. On the card, its pads take the sockets: four PPPC142LFBN-RC and two PPPC062LFBN-RC, 8.5 mm tall, as on V4 (VideoCard.md 13.1). |
| U_IN1, U_IN2 | SN74LVTH162244DLR | `SN74LVTH162244DL`, DipTrace's library `ic_logic_buffers,drivers,transc,receivers` | SSOP-48, 0.635 mm pitch, the same pattern as the VGA card's '16245s: `SOP48P63_1587X1035X279L76X27N`, 48 pads of 0.42 x 1.67 mm, 9.41 mm apart centre to centre. DipTrace made it from the dimensions of TI's DL drawing. The [data sheet](../datasheets/sn74lvth162244.pdf) gives no land pattern for the DL, only for the DGG. The pads reach past the leads' toes and heels at every tolerance. `card_net.csv`'s pins match the data sheet's pinout (18 Dec 2026). |
| U_DAT1, U_DAT2 | SN74LVTH162245DLR | `SN74LVTH162245DL`, the same library | The same package and pattern. Its [data sheet](../datasheets/sn74lvth162245.pdf) confirms the 22 ohm are on the A side, which faces the slot, and `card_net.csv`'s pins match its pinout (18 Dec 2026). |
| U_OUT | SN74LVTH125DR | `74LVT125D,118`, the same library: Nexperia's part, which has the same pinout and SOIC-14 body. DipTrace has no SN74LVTH125. | Set its value to SN74LVTH125DR. Pattern `SOIC14P127_865X600X175L70X42N`: pads 0.65 x 1.85 mm, 5.08 mm apart centre to centre. They cover the land pattern in TI's [data sheet](../datasheets/sn74lvth125.pdf), 0.6 x 1.55 mm at 5.4 mm, to within 0.01 mm at the outer ends, and reach 0.31 mm further in. `card_net.csv`'s pins match its pinout (18 Dec 2026). |
| RN1 | YC358TJK-0710KL | `YC358TJK-0710KL`, V4's library ([`DC_RoscoeMainboardV4Final.eli`](../schematic/DC_RoscoeMainboardV4Final.eli)) | 10K x 8, bussed: pins 5 and 10 are the commons |
| R1 | 10K, 0805 | `RES_0805`, V4's | Pull-up on D_DIR |
| R2, R3 | LED resistors, 0805 | `RES_0805` | Values by colour, Section 6 |
| D1, D2 | LEDs, 0805 | `LED_0805`, pattern `DIO_0805`, V4's | Pin 1 is K, pin 2 is A |
| J1 | 1 x 2 header and a shunt | `HDR-1x2`, V4's | The slot's +5 V to the Pt (VideoCard.md 3.3) |
| J2 | 2 x 10 header | `LOGICA`, pattern `LOGICA-HDR-2x10`, V4's | As V4's FPGA header, U71 |
| C | 100 nF, X7R, 0805, x 17 | `CAP_0805`, V4's | One at each VCC pin: four on each 16-bit chip, one on U_OUT |
| C | 10 uF, 1206, x 2 | `1206CAP`, V4's | On +3V3, by the translators |
| C | 100 uF, 1206, x 1 | `1206CAP` | On +5V, at the fingers |

The bracket and the HDMI lead aren't parts of the schematic. Neither has a part number yet (Section 6).

**Two supplies, and only two:**
* **+5V** is the slot's. It goes to J1 and the 100 uF, and nowhere else.
* **+3V3** is the Pt's, from the Br's hole marked V+. Every translator, every pull-up and D1 runs from it.

**DipTrace keeps the 16-bit parts' VCC and GND in a part of their own,** a "VCC & GND" section, apart from the logic. Place that section for each of the four, and wire its VCC pins to +3V3. Leave it out and those pins are on no net. On V4 a symbol's VCC pins once joined +5V by name of their own accord, and the VGA card's '16245s had theirs on 5 V, which was right there. Here it would put 5 V on 3.3 V parts. So give the slot's supply the name +5V, the Pt's +3V3, and no net the name VCC. The check looks for all three faults.

## 3 Connections

These tables are made from [`card_net.csv`](../fpga/video/card_net.csv), which has every pin of every part with a fixed pinout. The Br's pins are given as their number and, in brackets, the hole on the Br: J7-2 is hole 2 of J7. The symbol's pin names are the nets in the "Net to the Br" columns.

### 3.1 From the slot to the FPGA

| Slot pin | Net at the slot | Chip | In | Out | Net to the Br | Br pin |
|---|---|---|---|---|---|---|
| A1 | EXP_A0 | U_IN1 | 1A1, pin 47 | 1Y1, pin 2 | S_A0 | 2 (J7-2) |
| B1 | EXP_A1 | U_IN1 | 1A2, pin 46 | 1Y2, pin 3 | S_A1 | 30 (J9-2) |
| A2 | EXP_A2 | U_IN1 | 1A3, pin 44 | 1Y3, pin 5 | S_A2 | 16 (J8-2) |
| B2 | EXP_A3 | U_IN1 | 1A4, pin 43 | 1Y4, pin 6 | S_A3 | 44 (J10-2) |
| A3 | EXP_A4 | U_IN1 | 2A1, pin 41 | 2Y1, pin 8 | S_A4 | 58 (J11-2) |
| B3 | EXP_A5 | U_IN1 | 2A2, pin 40 | 2Y2, pin 9 | S_A5 | 86 (J13-2) |
| A4 | EXP_A6 | U_IN1 | 2A3, pin 38 | 2Y3, pin 11 | S_A6 | 72 (J12-2) |
| B4 | EXP_A7 | U_IN1 | 2A4, pin 37 | 2Y4, pin 12 | S_A7 | 100 (J14-2) |
| A5 | EXP_A8 | U_IN1 | 3A1, pin 36 | 3Y1, pin 13 | S_A8 | 59 (J11-3) |
| B5 | EXP_A9 | U_IN1 | 3A2, pin 35 | 3Y2, pin 14 | S_A9 | 87 (J13-3) |
| A6 | EXP_A10 | U_IN1 | 3A3, pin 33 | 3Y3, pin 16 | S_A10 | 73 (J12-3) |
| B6 | EXP_A11 | U_IN1 | 3A4, pin 32 | 3Y4, pin 17 | S_A11 | 101 (J14-3) |
| A7 | EXP_A12 | U_IN1 | 4A1, pin 30 | 4Y1, pin 19 | S_A12 | 60 (J11-4) |
| B7 | EXP_A13 | U_IN1 | 4A2, pin 29 | 4Y2, pin 20 | S_A13 | 88 (J13-4) |
| A8 | EXP_A14 | U_IN1 | 4A3, pin 27 | 4Y3, pin 22 | S_A14 | 74 (J12-4) |
| B8 | EXP_A15 | U_IN1 | 4A4, pin 26 | 4Y4, pin 23 | S_A15 | 102 (J14-4) |
| A9 | EXP_A16 | U_IN2 | 1A1, pin 47 | 1Y1, pin 2 | S_A16 | 61 (J11-5) |
| B9 | EXP_A17 | U_IN2 | 1A2, pin 46 | 1Y2, pin 3 | S_A17 | 89 (J13-5) |
| A11 | EXP_A18 | U_IN2 | 1A3, pin 44 | 1Y3, pin 5 | S_A18 | 75 (J12-5) |
| B11 | EXP_A19 | U_IN2 | 1A4, pin 43 | 1Y4, pin 6 | S_A19 | 103 (J14-5) |
| A12 | EXP_A20 | U_IN2 | 2A1, pin 41 | 2Y1, pin 8 | S_A20 | 62 (J11-6) |
| B12 | EXP_A21 | U_IN2 | 2A2, pin 40 | 2Y2, pin 9 | S_A21 | 90 (J13-6) |
| A13 | EXP_A22 | U_IN2 | 2A3, pin 38 | 2Y3, pin 11 | S_A22 | 76 (J12-6) |
| B13 | EXP_A23 | U_IN2 | 2A4, pin 37 | 2Y4, pin 12 | S_A23 | 104 (J14-6) |
| A25 | nEXP_CPU_AS | U_IN2 | 3A1, pin 36 | 3Y1, pin 13 | nS_AS | 63 (J11-7) |
| A19 | EXP_RW | U_IN2 | 3A2, pin 35 | 3Y2, pin 14 | S_RW | 91 (J13-7) |
| B24 | nEXP_CPU_SIZ0 | U_IN2 | 3A3, pin 33 | 3Y3, pin 16 | S_SIZ0 | 77 (J12-7) |
| B25 | nEXP_CPU_SIZ1 | U_IN2 | 3A4, pin 32 | 3Y4, pin 17 | S_SIZ1 | 105 (J14-7) |
| A21 | nEXP_VMEM_CS | U_IN2 | 4A1, pin 30 | 4Y1, pin 19 | nS_VMEM | 64 (J11-8) |
| A30 | nEXP_VIO_CS | U_IN2 | 4A2, pin 29 | 4Y2, pin 20 | nS_VIO | 92 (J13-8) |
| B27 | EBUS_CPU_CLK | U_IN2 | 4A3, pin 27 | 4Y3, pin 22 | S_CLK | 78 (J12-8) |
| B28 | nEXP_SYS_RESET | U_IN2 | 4A4, pin 26 | 4Y4, pin 23 | nS_RESET | 106 (J14-8) |

* **All eight OE pins of U_IN1 and U_IN2 are on nBUF_EN** (3.4). They turn on only once the FPGA pulls it low.
* **SIZ0 and SIZ1 aren't inverted,** whatever V4's names say (VideoCard.md 2.1).
* **S_CLK goes to a clock-capable ball,** V4 in bank 34. Keep its Br pin.

### 3.2 Data

| Slot pin | Net at the slot | Chip | A side | B side | Net to the Br | Br pin |
|---|---|---|---|---|---|---|
| C1 | EXP_D0 | U_DAT1 | 1A1, pin 47 | 1B1, pin 2 | S_D0 | 3 (J7-3) |
| D1 | EXP_D1 | U_DAT1 | 1A2, pin 46 | 1B2, pin 3 | S_D1 | 31 (J9-3) |
| C2 | EXP_D2 | U_DAT1 | 1A3, pin 44 | 1B3, pin 5 | S_D2 | 17 (J8-3) |
| D2 | EXP_D3 | U_DAT1 | 1A4, pin 43 | 1B4, pin 6 | S_D3 | 45 (J10-3) |
| C3 | EXP_D4 | U_DAT1 | 1A5, pin 41 | 1B5, pin 8 | S_D4 | 4 (J7-4) |
| D3 | EXP_D5 | U_DAT1 | 1A6, pin 40 | 1B6, pin 9 | S_D5 | 32 (J9-4) |
| C4 | EXP_D6 | U_DAT1 | 1A7, pin 38 | 1B7, pin 11 | S_D6 | 18 (J8-4) |
| D4 | EXP_D7 | U_DAT1 | 1A8, pin 37 | 1B8, pin 12 | S_D7 | 46 (J10-4) |
| C6 | EXP_D8 | U_DAT1 | 2A1, pin 36 | 2B1, pin 13 | S_D8 | 5 (J7-5) |
| D6 | EXP_D9 | U_DAT1 | 2A2, pin 35 | 2B2, pin 14 | S_D9 | 33 (J9-5) |
| C7 | EXP_D10 | U_DAT1 | 2A3, pin 33 | 2B3, pin 16 | S_D10 | 19 (J8-5) |
| D7 | EXP_D11 | U_DAT1 | 2A4, pin 32 | 2B4, pin 17 | S_D11 | 47 (J10-5) |
| C8 | EXP_D12 | U_DAT1 | 2A5, pin 30 | 2B5, pin 19 | S_D12 | 6 (J7-6) |
| D8 | EXP_D13 | U_DAT1 | 2A6, pin 29 | 2B6, pin 20 | S_D13 | 34 (J9-6) |
| C9 | EXP_D14 | U_DAT1 | 2A7, pin 27 | 2B7, pin 22 | S_D14 | 20 (J8-6) |
| D9 | EXP_D15 | U_DAT1 | 2A8, pin 26 | 2B8, pin 23 | S_D15 | 48 (J10-6) |
| C10 | EXP_D16 | U_DAT2 | 1A1, pin 47 | 1B1, pin 2 | S_D16 | 7 (J7-7) |
| D10 | EXP_D17 | U_DAT2 | 1A2, pin 46 | 1B2, pin 3 | S_D17 | 35 (J9-7) |
| C11 | EXP_D18 | U_DAT2 | 1A3, pin 44 | 1B3, pin 5 | S_D18 | 21 (J8-7) |
| D11 | EXP_D19 | U_DAT2 | 1A4, pin 43 | 1B4, pin 6 | S_D19 | 49 (J10-7) |
| C12 | EXP_D20 | U_DAT2 | 1A5, pin 41 | 1B5, pin 8 | S_D20 | 8 (J7-8) |
| D12 | EXP_D21 | U_DAT2 | 1A6, pin 40 | 1B6, pin 9 | S_D21 | 36 (J9-8) |
| C13 | EXP_D22 | U_DAT2 | 1A7, pin 38 | 1B7, pin 11 | S_D22 | 22 (J8-8) |
| D13 | EXP_D23 | U_DAT2 | 1A8, pin 37 | 1B8, pin 12 | S_D23 | 50 (J10-8) |
| C15 | EXP_D24 | U_DAT2 | 2A1, pin 36 | 2B1, pin 13 | S_D24 | 9 (J7-9) |
| D15 | EXP_D25 | U_DAT2 | 2A2, pin 35 | 2B2, pin 14 | S_D25 | 37 (J9-9) |
| C16 | EXP_D26 | U_DAT2 | 2A3, pin 33 | 2B3, pin 16 | S_D26 | 23 (J8-9) |
| D16 | EXP_D27 | U_DAT2 | 2A4, pin 32 | 2B4, pin 17 | S_D27 | 51 (J10-9) |
| C17 | EXP_D28 | U_DAT2 | 2A5, pin 30 | 2B5, pin 19 | S_D28 | 10 (J7-10) |
| D17 | EXP_D29 | U_DAT2 | 2A6, pin 29 | 2B6, pin 20 | S_D29 | 38 (J9-10) |
| C18 | EXP_D30 | U_DAT2 | 2A7, pin 27 | 2B7, pin 22 | S_D30 | 24 (J8-10) |
| D18 | EXP_D31 | U_DAT2 | 2A8, pin 26 | 2B8, pin 23 | S_D31 | 52 (J10-10) |

* **The A side faces the slot,** because the 22 ohm are on it (VideoCard.md 4).
* **Each half of a chip is one byte,** with its own OE (3.4). All four DIR pins are on D_DIR, which is high from the slot to the FPGA.

### 3.3 The answers and the interrupt

| Gate | A (input) | OE (low: on) | Y (output) | Slot pin |
|---|---|---|---|---|
| 1 | pin 2: ACK_O, Br pin 40 (J9-12) | pin 1: nACK_OE, Br pin 26 (J8-12) | pin 3: nEXP_ACK | A26 |
| 2 | pin 5: DEN_O, Br pin 54 (J10-12) | pin 4: nDEN_OE, Br pin 13 (J7-13) | pin 6: nEXP_DATA_EN | A27 |
| 3 | pin 9: GND | pin 10: nIRQ_OE, Br pin 41 (J9-13) | pin 8: nEXP_IRQ3 | A24 |
| 4 | pin 12: GND | pin 13: +3V3 | pin 11: open |  |

* **The interrupt is open-drain in effect:** gate 3's input is on GND, so it pulls A24 low while nIRQ_OE is low, and lets go otherwise. The mainboard has the pull-up.
* **Gate 4 is spare:** input on GND, OE on +3V3, output open.

### 3.4 The enables and the direction

| Net | Br pin | To | Pull-up to +3V3 |
|---|---|---|---|
| nBUF_EN | 65 (J11-9) | U_IN1 1OE (pin 1), U_IN1 2OE (pin 48), U_IN1 3OE (pin 25), U_IN1 4OE (pin 24), U_IN2 1OE (pin 1), U_IN2 2OE (pin 48), U_IN2 3OE (pin 25), U_IN2 4OE (pin 24) | RN1, one of its eight |
| D_DIR | 11 (J7-11) | U_DAT1 1DIR (pin 1), U_DAT1 2DIR (pin 24), U_DAT2 1DIR (pin 1), U_DAT2 2DIR (pin 24) | R1, 10K |
| nD_OE0 | 39 (J9-11) | U_DAT1 1OE (pin 48) | RN1, one of its eight |
| nD_OE1 | 25 (J8-11) | U_DAT1 2OE (pin 25) | RN1, one of its eight |
| nD_OE2 | 53 (J10-11) | U_DAT2 1OE (pin 48) | RN1, one of its eight |
| nD_OE3 | 12 (J7-12) | U_DAT2 2OE (pin 25) | RN1, one of its eight |
| nACK_OE | 26 (J8-12) | U_OUT 1OE (pin 1) | RN1, one of its eight |
| nDEN_OE | 13 (J7-13) | U_OUT 2OE (pin 4) | RN1, one of its eight |
| nIRQ_OE | 41 (J9-13) | U_OUT 3OE (pin 10) | RN1, one of its eight |

* **RN1's eight resistors take the eight enables,** one each, in any order. Its commons, pins 5 and 10, go to +3V3. Eight 10K resistors on their own would do as well: the check takes either.
* **Don't leave a pull-up out.** The Pt ties PUDC_B high, so the FPGA's own pull-ups are off while it loads, and these keep every translator off until it has (VideoCard.md 4).

### 3.5 Power, the jumper and the LEDs

* **J1:** pin 1 on +5V, pin 2 on +5V_PT, which is the Br's pin 119 (J18-1, the hole marked R). Fitted, the slot powers the Pt; taken out, the Pt runs from its USB port with the mainboard off (VideoCard.md 3.3). Either way round will do: the check accepts both.
* **D1, the 3.3 V light:** +3V3, R2, D1's anode; its cathode to GND.
* **D2, the FPGA's light:** LED_D2, the Br's pin 93 (J13-9), then R3, then D2's anode; its cathode to GND.
* **The capacitors:** a 100 nF at each of the four VCC pins of each 16-bit chip (7, 18, 31 and 42) and at U_OUT's pin 14; the two 10 uF on +3V3; the 100 uF on +5V.

Every supply pin of the parts with a fixed pinout, besides the capacitors, RN1, R1-R3 and the LEDs:

* **+5V**: EDGE A10, B10, C14, D14; J1 1
* **+5V_PT**: BR 119; J1 2
* **+3V3**: BR 113; U_IN1 7, 18, 31, 42; U_IN2 7, 18, 31, 42; U_DAT1 7, 18, 31, 42; U_DAT2 7, 18, 31, 42; U_OUT 14, 13
* **GND**: BR 1, 15, 29, 43, 57, 71, 85, 99; U_OUT 9, 7, 12; U_IN1 4, 10, 15, 21, 28, 34, 39, 45; U_IN2 4, 10, 15, 21, 28, 34, 39, 45; U_DAT1 4, 10, 15, 21, 28, 34, 39, 45; U_DAT2 4, 10, 15, 21, 28, 34, 39, 45; EDGE A16, B16, C5, D5; J2 20

### 3.6 J2, the logic analyser's header

| J2 pin | LOGICA name | Net | Br pin |
|---|---|---|---|
| 1 | 5V | open |  |
| 2 | CLK2 | open |  |
| 3 | CLK1 | open |  |
| 4 | D15 | DBG15 | 56 (J10-14) |
| 5 | D14 | DBG14 | 28 (J8-14) |
| 6 | D13 | DBG13 | 42 (J9-14) |
| 7 | D12 | DBG12 | 14 (J7-14) |
| 8 | D11 | DBG11 | 55 (J10-13) |
| 9 | D10 | DBG10 | 27 (J8-13) |
| 10 | D9 | DBG9 | 133 (J20-3) |
| 11 | D8 | DBG8 | 127 (J19-3) |
| 12 | D7 | DBG7 | 132 (J20-2) |
| 13 | D6 | DBG6 | 126 (J19-2) |
| 14 | D5 | DBG5 | 121 (J18-3) |
| 15 | D4 | DBG4 | 115 (J17-3) |
| 16 | D3 | DBG3 | 120 (J18-2) |
| 17 | D2 | DBG2 | 114 (J17-2) |
| 18 | D1 | DBG1 | 107 (J14-9) |
| 19 | D0 | DBG0 | 79 (J12-9) |
| 20 | GND | GND |  |

J2 follows V4's LOGICA part, which all eight of V4's analyser headers use, U71 (FPGADBG) among them. So the same probe cable fits. DBGn is the analyser's Dn. [`card_top.v`](../fpga/video/card_top.v) says which signal each carries: in phase 4's logic, the slot's handshake. The clocks and the 5 V pin are left open.

### 3.7 Open pins

Every pin with nothing on it, with the name the part gives it:

* **BR** (34): 66 NC_B51, 67 NC_B57, 68 NC_B63, 69 NC_B69, 70 NC_B75, 80 NC_B53, 81 NC_B59, 82 NC_B65, 83 NC_B71, 84 NC_B77, 94 NC_B52, 95 NC_B58, 96 NC_B64, 97 NC_B70, 98 NC_B76, 108 NC_B54, 109 NC_B60, 110 NC_B66, 111 NC_B72, 112 NC_B78, 116 RESET, 117 TMS, 118 TDI, 122 PROGRAM_B, 123 TCK, 124 TDO, 125 DONE, 128 VBSEL_A, 129 AVP, 130 AREF, 131 A1V8, 134 VBSEL_B, 135 AVN, 136 AGND
* **U_OUT** (1): 11 4Y
* **EDGE** (23): A14 EXP_A24, A15 EXP_A26, A17 EXP_A28, A18 EXP_A30, A20, A22, A23 nEXP_INT3B, A28, A29 nEXP_INT5A, A31, B14 EXP_A25, B15 EXP_A27, B17 EXP_A29, B18 EXP_A31, B19, B20, B21 nEXP_INT3A, B22, B23, B26, B29, B30, B31
* **J2** (3): 1 5V, 2 CLK2, 3 CLK1

Why they're open:
* **On the Br:** the FPGA's transceiver pins (B51-B78), its JTAG, PROGRAM_B and DONE, the reset button's line, the analog pins, and the two bank-16 voltage selects, VS and 2.5. Leave all of them open: with a Pt, the one marked 2.5 isn't a supply (VideoCard.md 3.1).
* **On the slot:**
  * EXP_A24-EXP_A31, on A14, A15, A17, A18, B14, B15, B17 and B18, which the selects already cover (VideoCard.md 2.2);
  * the two other interrupt lines, A23 and B21, and A29, which is V4's nEXP_INT5A;
  * the twelve pins V4 leaves unconnected.

## 4 Checking the schematic

[`check-card-net.ps1`](../fpga/video/check-card-net.ps1) compares the exported netlist with `card_net.csv`. It finds the parts by what they are and what they connect to, not by their designators or the nets' names. So the schematic can number and name them as it likes, and U_IN1 and U_IN2 can be either way round.

**It checks:**
* **every net:** all its pins on one net, and nothing else there apart from capacitors, the pull-ups, the LEDs and, on GND, +3V3 and +5V only, parts it doesn't know, such as a mounting pad or a test point;
* **every pin that should be open;**
* **the translators' VCC pins:** on +3V3, which is the Br's pin 113 (J17-1, the hole marked V+), and not on +5V, on a net of their own or on none;
* **the pull-ups:** one 10K to +3V3 on each of the eight enables and on D_DIR, and nothing else pulling them;
* **J1** between the slot's +5V and the Br's VCC_RAW;
* **the two LEDs:** each in series with a resistor from its source to GND, the right way round;
* **the capacitors:** 17 of 100 nF and 2 of 10 uF on +3V3, and the 100 uF on +5V.

**It doesn't check** where anything is, the LED resistors' values, or the edge part's pin names.

**How it was tested.** A test script made a netlist in DipTrace's form from `card_net.csv`, with designators and net names of its own, and checked it with no fault and then with one fault at a time. All 22 cases came out as they should:
* **passes:** as made; with J1 turned round; with the two data chips' designators swapped; with a test point on GND; with eight 10K resistors in place of RN1;
* **fails:** EXP_A0 and EXP_A1 crossed at the fingers; one VCC pin on +5V; the 16-bit chips' VCC on a net called VCC; their VCC on no net; nBUF_EN's pull-up gone; D_DIR pulled down; a data chip's A and B pins crossed; the Pt wired straight to +5V; the interrupt on A23; three 100 nF missing; D2 backwards; a test point on S_CLK; S_CLK and S_A22 crossed at the Br; RN1 of 4.7K; the VGA card's SN74AHCT16245s in place of the LVTH parts; slot pin B26 on GND; U_OUT's spare input open.

It also reads V4's and the VGA card's real netlists, which have no Br, and stops with a clear message.

A clean run ends like this:

```
  EDGE    is U1 (EXP_BUS_EDGE_CARD)
  BR      is U2 (Card_BrWide_V2)
  ...
  163 nets compared
  D1, the 3.3 V light: D1 with R2 (1K)
  D2, the FPGA's light: D2 with R3 (2K)
  capacitors: 2 x +3V3 10 uF
  capacitors: 17 x +3V3 100 nF
  capacitors: 1 x +5V 100 uF
PASS: the schematic's netlist is card_net.csv's, 163 nets, with the pull-ups, LEDs and capacitors in place
```

## 5 Layout

### 5.1 Which way round the card is

**From V4's Gerbers and drill file:**
* **SLOT1 is the slot nearest the SIMMs.** Its component side faces them, and U18's centre line is 33 mm from SLOT1's.
* **V4 is ATX-sized,** 305 x 244 mm.
* **Each slot's A1 end is about 25 mm from one of the 305 mm edges.** That's the edge where an ATX case has its slot brackets.

So, seen from the card's component side with the fingers at the bottom:
* **the bracket is on the right,** at the A1 end;
* **the address fingers** (A1-A18, B1-B18) are next to it;
* **the control fingers** (A19-A30, B24-B28) are in the middle;
* **the data fingers** (C1-C18, D1-D18) are on the left, past the gap.

The pattern `16BIT_ISA_EDGE` puts its fingers that way: A1 at its right end, C18 at its left. Rows A and C are on the component side. The board's outline at the fingers, with the gap between the two groups, can come from the VGA card's PCB in [`schematic/VGA`](../schematic/VGA).

### 5.2 How tall the card is

**The Hd must be above the SIMM's top edge** (VideoCard.md 3.2). The stack is 28 mm above the card, and in SLOT1 the SIMM's chips are about 28 mm from the card's component side, so they don't fit side by side. The Br and the Pt stand lower, at about 15 and 22 mm with their parts, so they may come down past the SIMM's top. Only the Hd may not. It's 22.6 to 28.1 mm above the card, and its tallest parts, three empty DF40 sockets 3.9 mm tall, run along both of its long edges, so no part of it can come lower. (Those heights come from VideoCard.md 3.2's stack and Alchitry's 3D models of the Pt and the Hd.)

How much card that takes, with the Br turned as 5.3 has it:

| From the card's bottom edge | mm |
|---|---|
| The SIMM's top edge | S: still to measure (Section 6) |
| A margin | 2 |
| The Hd, as wide as the Pt, from its model | 45 |
| The Br beyond the Pt's edge, with its row of holes | 12.5 |
| A margin to the top edge | 2 |
| **Height** | **S + 61.5** |

A 1-inch SIMM would make S about 30 mm, and the card about 92 mm tall. That's a guess until the SIMM and the slot are measured. Turning the Br so its HDMI edge faces up instead saves only 2.5 mm, and moves the sockets away from the bracket.

### 5.3 The Br

* **Turn it so its HDMI and USB edge faces the bracket.** The footprint's assembly layer marks that edge "Pt USB-C (Hd HDMI on this edge)". Then the Br's data columns, J7-J10, are along its bottom edge, facing the fingers, and its address columns, J11-J14, are along its top edge.
* **Leave about 30 mm between that edge and the bracket** for the micro HDMI plug and its lead, and for a USB-C plug in the Pt.
* **Where the sockets are,** with the Br turned that way, from the Hd's and the Pt's 3D models:
  * the Hd's two micro HDMI sockets have their mouths 27.2 mm to the bracket side of the footprint's origin. One is level with the origin and the other 12.5 mm above it. Each is 6.5 mm wide, and 23.7 to 27.2 mm above the card.
  * The Pt's USB-C is 12.0 mm below the origin, at the same edge, and 17.7 to 21.9 mm above the card.
  * Which HDMI socket is port 1, the one for the lead, isn't in the model (VideoCard.md 17).
* **Don't mirror it.** On this card the Br lies right side up, unlike V4's (VideoCard.md 3.1). The footprint is already drawn that way.
* **Underneath it** there's 11 mm to the Br, less its three DF40 plugs, which the footprint outlines. Small parts can go there, but they can't be reached while the Br is on.
* **Its four M2 holes** are in the footprint, with 4 mm kept clear around each.
* **Its 3D model** is the Br alone, from V4's file. Check in DipTrace's 3D view that the model's holes sit on the pads. That pose for a Br right side up hasn't been seen yet.

Where its signals come out, on the footprint as drawn, before turning it:

| Br columns | Signals |
|---|---|
| J7-J10, holes 3-10 | S_D0-S_D31 |
| J7-J10, holes 11-13 | D_DIR, nD_OE0-nD_OE3, and U_OUT's five |
| J7-J10, hole 2 | S_A0-S_A3 |
| J11-J14, holes 2-6 | S_A4-S_A23 |
| J11-J14, holes 7-8 | The control lines, S_CLK among them |
| J11 and J13, hole 9 | nBUF_EN and LED_D2 |
| J17 and J18, hole 1 | +3V3 (V+) and +5V_PT (R) |
| Hole 1 of J7-J14 | GND |
| J17-J20, holes 2-3, and a few holes 9-14 | DBG0-DBG15, to J2 |

### 5.4 The translators

* **Next to their fingers,** to keep the slot's stubs short:
  * U_IN1 above A1-B8;
  * U_IN2 between U_IN1 and U_OUT, so it can reach A9-B13 on one side and the control fingers on the other;
  * U_OUT above A24-A27;
  * U_DAT1 above C1-D9;
  * U_DAT2 above C10-D18.
* **Turn each 16-bit chip so its pins 25-48 face the fingers.** Those are the A side of the '162245s and the inputs of the '162244s. With pin 48 at the right, the bits run in the same order as their fingers, so no traces cross.
* **Short paths matter most here:**
  * nEXP_CPU_AS to U_IN2;
  * nS_AS from U_IN2 to the Br;
  * DEN_O and nDEN_OE from the Br to U_OUT;
  * nEXP_DATA_EN back to its finger.
  
  At the end of a read these set how fast the mainboard's buffers let go of the 68030's bus. With TI's delays for the LVTH parts that has 3.3 ns to spare, and 1.4 at the simulation's own, wider ranges. Neither counts the card's traces (VideoCard.md 2.4 and 4). Fifteen centimetres of trace is about 1 ns.
* **S_CLK** runs from U_IN2's pin 22 to the Br's pin 78 (J12-8): short, away from the other lines, with ground beside it. Its finger, B27, is under U_OUT: keep the run from there to U_IN2's pin 27 short too.
* **The S_ lines from the Br** to the chips are point to point. A few centimetres more there costs nothing that matters.

### 5.5 Power and ground

* **Four layers:** signals, a ground plane with no gaps, power, signals.
* **The slot has only four grounds,** A16, B16, C5 and D5. Give each several vias to the plane, right at the finger, and give every GND pin of the translators its own via. When all 32 data lines switch together, the return current comes through these (VideoCard.md 4).
* **A 100 nF at each VCC pin,** as close as it will go, with its ground via beside it.
* **+3V3 as a pour** on the power layer: from the Br's V+ hole (J17-1) under all five translators, with the two 10 uF near them.
* **+5V** from the four 5 V fingers (A10, B10, C14, D14) to J1, and from J1 to the Br's R hole (J18-1). Plan for 1 A (VideoCard.md 3.3). The 100 uF sits at the fingers.

### 5.6 The rest

* **J1** where it can be reached with the stack in place, and its silkscreen saying what it does: fitted, the slot powers the Pt.
* **J2** on the card's top edge, where nothing faces it in SLOT1 and the analyser's cable has room. Mark pin 1.
* **D1 and D2** on the top edge, where they can be seen. Label them 3V3 and FPGA.
* **RN1 and R1** near the chips whose enables they hold.
* **Gold fingers,** bevelled, as on any ISA card. The card is 1.6 mm thick.

### 5.7 Moving pins

**Any two of the Br's I/O pins in the same bank can trade nets** to ease the routing:
* **bank 34:** J11-J14, hole 2 of J7-J10, and the DBG holes of J17-J20;
* **bank 16:** the rest of J7-J10.

The exceptions:
* **S_CLK** stays on its clock-capable pin.
* **The holes marked 51 to 78** on J11-J14 aren't I/O at all.

After a change, edit the lists in [`gen-card-pins.ps1`](../fpga/video/gen-card-pins.ps1) and run the generators as in Section 1. Change `card.xdc`, then run `check-video.ps1`. The translators' channels stay as they are.

## 6 Still open

| What | Why it matters | Waits on |
|---|---|---|
| **The SIMM's top edge** in U18, and where a card's bottom edge sits in SLOT1 | The card's height (5.2) | A measurement on the mainboard (VideoCard.md 17) |
| **Which of the Hd's HDMI sockets is port 1** | Where the lead to the bracket starts (5.3) | A look at the Hd (VideoCard.md 17) |
| **The bracket and the HDMI lead** | Neither has a part number yet. The lead runs from the Hd's port 1 to a panel-mount socket in the bracket (VideoCard.md 13.1). | A choice of parts |
| **The LEDs' colours** | By Jeff's rule, red and blue get 2K, green and yellow 1K. On 3.3 V a blue or a bright green, about 3 V across, would barely light. Red or yellow suits better. | A choice of parts |
| **The Br's 3D pose** | Seen in DipTrace's 3D view (5.3) | Importing the part |
| **Phase 4's pin test on the bench** | Proves the pin list before the PCB is ordered (VideoCard.md 15.4) | Nothing: the Pt and the spare Br Wide are in hand |

## History

| Version | Date | Change |
|---|---|---|
| 0.1 | 17 Dec 2026 | First version, for phase 5, as Jeff asked. It covers the parts, with their DipTrace sources, and every connection, made from `card_net.csv`. Also: a netlist check tested on 22 cases, the layout's rules, and what's still open. J2 now has V4's LOGICA pinout. The Br's DipTrace part is made, and checked against the pin list. |
| 0.2 | 18 Dec 2026 | **The Hd's 3D model is in** (VideoCard.md decision 2): the Hd's height and width in 5.2 now come from it, and 5.3 says where its HDMI sockets and the Pt's USB-C are with the Br turned. Section 6 drops the model, names the three data sheets, and adds which socket is port 1. Nothing else changed. |
| 0.3 | 18 Dec 2026 | **TI's three data sheets are in** (VideoCard.md decision 2, now closed). Section 2 gives the translators' land patterns: DipTrace's agree with TI's, and `card_net.csv`'s pins match all three pinouts. 5.4's margin is 3.3 ns with TI's delays, and Section 6 drops the data sheets. Nothing else changed. |
