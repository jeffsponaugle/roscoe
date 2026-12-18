# Roscoe network card

**Version 0.1, 18 Dec 2026. A proposed design for a network card for V4's expansion slots.** It's built around two parts Jeff has in stock:
* Microchip's (once SMSC's) **LAN9218**, a 10/100 Mbit/s Ethernet controller with the MAC, the PHY and the packet memory on one chip;
* TE's **5-2301994-8**, an RJ45 jack with the transformers and two LEDs inside.

The 68030 sees the chip as 256 bytes of registers and a 64 KB window onto its packet memory, 32 bits wide, at 0x5100_0000. Every access takes 5 clocks. **V4 needs no change for it,** in hardware, HDL or CPLDs.

**Nothing is agreed yet.** Section 13 lists the decisions for Jeff, each with a recommendation. The design was checked against the data sheets, a trial fit of the card's CPLD, and a simulation of the card in a slot, with V4's own HDL as the mainboard (5.3). The trial's files are kept outside the repository. There is no CPLD source, schematic or PCB yet, and nothing has run on hardware.

**Short answers:**

| Question | Answer | Section |
|---|---|---|
| Does the LAN9218 suit V4? | Yes. It has a 32-bit bus, its pins take 5 V signals, and V4's card cycle is several times longer than it needs. | 3, 5 |
| What goes between it and the slot? | One ATF1504AS-10, the same part as V4's IOCTRL, and three LVTH chips | 4 |
| Where is it in the memory map? | At 0x5100_0000. The old address, 0x5020_0000, is now inside the video card's memory. | 2.2 |
| Which slot? | SLOT2 or SLOT3. The video card needs SLOT1. | 2.1 |
| Which interrupt? | nEXP_IRQ1: level 3, vector 0xB1. A jumper can move it to nEXP_IRQ2. | 8.1 |
| Can the jack in stock be used? | Yes. TE's drawing shows the kind of transformers this chip wants, and the cable's termination parts are inside the jack. | 7 |
| Where does the MAC address come from? | A small EEPROM, sold with a unique address in it. The LAN9218 loads it by itself. | 6.3 |
| How fast is it? | About 50 Mbit/s between the card and DRAM, before TCP/IP's own work. That's an estimate. | 10 |
| What software does it need? | A driver and a TCP/IP stack. I suggest lwIP. WIZnet's library, already in the BIOS source, can't drive this chip. | 11 |

**Clocks and edges.** A clock here is one of the 68030's: 62.5 ns at 16 MHz. R1 is the first rising edge that sees AS low, as in [VideoCard.md](VideoCard.md). F1 is the falling edge half a clock later, and F2, F3 and F4 follow it.

## 1 The design

```mermaid
flowchart LR
    SLOT(["V4 slot, 5 V"])
    subgraph CARD["The card"]
        CPLD["ATF1504AS-10<br/>decode, timing, reset,<br/>interrupt (5 V)"]
        LAT["SN74LVTH162373<br/>address latch, strobes"]
        DAT["2 x SN74LVTH162245<br/>data, bytes reversed"]
        LAN["LAN9218<br/>MAC, PHY, 16 KB of FIFOs"]
        EE["93AA46AE48<br/>MAC address"]
        XT["25 MHz crystal"]
        REG["TLV1117LV33<br/>5 V to 3.3 V"]
    end
    JACK["TE 5-2301994-8<br/>RJ45, transformers, LEDs"]
    SLOT -- "A24-A31, A0, A1, SIZ, AS, R/W, clock, reset" --> CPLD
    CPLD -- "ACK, DATA_EN, IRQ1 or IRQ2" --> SLOT
    SLOT -- "A1-A7, A16" --> LAT
    CPLD -- "strobes, reset, latch" --> LAT
    LAT --> LAN
    SLOT <--> DAT
    DAT <--> LAN
    CPLD -- "direction, enables" --> DAT
    LAN -- "IRQ" --> CPLD
    LAN <--> EE
    XT --> LAN
    LAN <--> JACK
    SLOT -- "+5 V" --> REG
```

1. **It sits at 0x5100_0000,** in the 32-bit space V4 leaves to cards that decode their own address (2.2).
2. **A CPLD runs every cycle.** The LAN9218 has no ready output, so the card has to time its strobes and tell V4 when to finish (Section 4).
3. **The address is latched during a read.** The LAN9218 takes a change of address as another read, and a longword taken from a FIFO can't be put back (5.2).
4. **The byte lanes are reversed,** as the data sheet asks for with a big-endian processor. Packets then land in memory in the right order without any swapping (3.2).
5. **Only aligned longwords are answered.** Anything else ends in V4's bus error, which points straight at the mistake.
6. **Everything that drives the LAN9218 runs from the card's 3.3 V,** because its pins mustn't be driven while it has no supply (data sheet, note 7-4).
7. **The card stretches the reset.** The chip wants 200 us, and V4's software reset lasts 64 (8.2).

**What the numbers decided:**
* **32 bits, not 16.** A 16-bit port would double the bus cycles, and the chip then wants both halves of each register in one uninterrupted pair.
* **A latch, not a plain buffer.** With a buffer, the simulation lost data from the receive FIFO (5.2).
* **5 clocks for every access.** That's the shortest cycle V4 gives a card, and it's easy for the chip: it needs its strobes low for 32 ns, and gets 118 or more (5.3).
* **One more register read in a few places,** because the chip wants a pause there that the bus doesn't give (5.4).

## 2 The slot

[VideoCard.md](VideoCard.md) Section 2 describes the slot: pins, levels, windows, cycles, and the rules for a card (2.4). Here is what the network card takes from it.

### 2.1 Which slot, and which signals

**SLOT2 or SLOT3.** The three are wired alike, but only SLOT1 has room for the video card's 28 mm stack ([VideoCard.md](VideoCard.md) 3.2). This card's tallest part is the jack, at 13.5 mm, and the next card is 18.7 mm away.

| Signals | Where they go |
|---|---|
| EXP_A24-EXP_A31, EXP_A0, EXP_A1, nEXP_CPU_SIZ0, nEXP_CPU_SIZ1, nEXP_CPU_AS, EXP_RW | To the CPLD, for the decode |
| EBUS_CPU_CLK, nEXP_SYS_RESET | To the CPLD |
| EXP_A1-EXP_A7, EXP_A16 | To the address latch |
| EXP_D0-EXP_D31 | To and from the data chips |
| nEXP_ACK, nEXP_DATA_EN | From the CPLD |
| nEXP_IRQ1 or nEXP_IRQ2 | From the CPLD, through a jumper |
| +5 V and GND | All four pins of each |

The card doesn't use EXP_A8-EXP_A15, EXP_A17-EXP_A23, or the two selects, nEXP_VMEM_CS and nEXP_VIO_CS, which are the video card's.

### 2.2 Addresses

| 68030 address | What answers |
|---|---|
| 0x5100_0000-0x5100_00FF | The LAN9218's registers, at the data sheet's offsets |
| 0x5101_0000-0x5101_FFFF | The FIFO window. Every read here takes the next longword from the receive data FIFO, and every write puts one in the transmit data FIFO, whatever the address. |
| The rest of 0x51xx_xxxx | The same again, every 128 KB. Don't use it. |

* **The FIFO window is for copying.** EXP_A16 drives the chip's FIFO_SEL pin, which makes it ignore the address. So a copy loop can count its address up as it would in memory.
* **MOVEM.L is safe there.** The 68030 reads one longword for each register it loads and no more ([User's Manual](../datasheets/MC68030UM.pdf), the MOVEM example in Section 11.5), so nothing extra leaves the FIFO.
* **V4 is ready for it.** Its FPGA treats all of 0x5100_0000-0x5FFF_FFFF as a card's 32-bit port, uncached, ended by nEXP_ACK ([`busctrl.v`](../fpga/hdl/busctrl.v)).
* **The old address has to go.** The BIOS header and the memory-map workbook still have the network card at 0x5020_0000. On V4 that's inside the video card's 16 MB (11.4).

## 3 The LAN9218

### 3.1 What it does, and doesn't

* **10 and 100 Mbit/s,** with auto-negotiation and Auto-MDIX, so straight and crossed cables both work.
* **16 KB of packet memory,** split between transmit and receive by a register. The default gives 10,560 bytes to received data and 4,608 to data waiting to be sent.
* **The 68030 moves all the data.** The chip can't write to memory by itself.
* **It moves Ethernet frames, and nothing above them.** It has no TCP/IP, and no help with checksums ([AN 24.16](http://ww1.microchip.com/downloads/en/AppNotes/AN24.16-Application-Note-DS00003004A.pdf)). That's software's job (Section 11).
* **Its registers are the LAN9118 family's,** so drivers for it exist. Linux's is a good guide for ours (11.3).

### 3.2 Byte order

| 68030 | EXP_D31-D24 | EXP_D23-D16 | EXP_D15-D8 | EXP_D7-D0 |
|---|---|---|---|---|
| **LAN9218** | D7-D0 | D15-D8 | D23-D16 | D31-D24 |

The chip sends D7-D0 first, and the 68030 keeps a longword's first byte on D31-D24. So the card crosses the byte lanes over, as the data sheet tells a big-endian design to (its Section 3.6).

* **Packet data needs no swapping.** A plain MOVE.L copies it in the right order.
* **Registers come out with their bytes reversed,** because they're numbers. BYTE_TEST, which the data sheet gives as 0x8765_4321, reads as 0x2143_6587. READY, bit 0 of PMT_CTRL, is bit 24.
* **The driver swaps registers.** Constants can be swapped as the code is compiled. A value that was read takes three instructions: ROL.W #8, SWAP, ROL.W #8.
* **The transmit commands and the receive status are numbers too,** so they need the swap, though the commands go through the data FIFO.

## 4 The CPLD and the buffers

The CPLD is an ATF1504AS-10 in TQFP-44: the same part, package and JTAG header as V4's IOCTRL (U11 and J11, [NextPCB.md](NextPCB.md) 4.6). The cable and the software are the same too. It runs from the slot's +5 V and connects straight to the slot, so it drives nEXP_ACK, nEXP_DATA_EN and the interrupt line at 5 V by itself.

### 4.1 Pins

These are from the trial fit, which uses 31 of the 64 macrocells and 31 of the 32 I/O pins. They can still move to suit the layout.

| Pin | Signal | What it is |
|---|---|---|
| 37 (GCLK1) | S_CLK | EBUS_CPU_CLK, 16 MHz |
| 39 (GCLR) | nS_RESET | nEXP_SYS_RESET |
| 38, 40 | nS_AS, S_RW | nEXP_CPU_AS, EXP_RW |
| 33, 34, 35, 42, 43, 44, 2, 3 | S_A31-S_A24, in that order | The address it answers to |
| 5, 6, 8, 10 | S_A1, S_A0, S_SIZ1, S_SIZ0 | All 0 for an aligned longword |
| 11 | nL_IRQ | The LAN9218's interrupt |
| 12, 13 | nEXP_ACK, nEXP_DATA_EN | The answers to the slot |
| 14 | nEXP_IRQ | The interrupt, to the jumper |
| 18, 19, 20, 21 | nL_CS, nL_RD, nL_WR, nL_RESET | To the LAN9218, through the '162373 |
| 22 | A_LE | Opens and closes the address latch |
| 23 | D_DIR | The data's direction: 1 is from the slot to the LAN9218 |
| 25, 27, 28, 30 | nD_OE0-nD_OE3 | The data chips' enables, one for each byte |
| 31 | nBUF_EN | The '162373's enables. Always low once the CPLD is programmed. |
| 1, 7, 26, 32 | TDI, TMS, TCK, TDO | JTAG |
| 15 | | Spare |

### 4.2 Logic

The core of the trial sketch, in CUPL. The reset counter isn't shown.

```
HIT    = !S_A31 & S_A30 & !S_A29 & S_A28 & !S_A27 & !S_A26 & !S_A25 & S_A24       /* 0x51xx_xxxx */
       & !S_SIZ1 & !S_SIZ0 & !S_A1 & !S_A0 & nL_RESET;                            /* a longword, after the reset */

Q0.d   = HIT & !nS_AS;          Q0.ck = S_CLK;    Q0.ar = nS_AS;      /* the one rising-edge flip-flop */
Q1.d   = Q0;                                                          /* these and all the others: .ck = !S_CLK */
Q2.d   = Q1;

nEXP_ACK     = nS_AS;           nEXP_ACK.oe     = OWN;
nEXP_DATA_EN = nS_AS # !S_RW;   nEXP_DATA_EN.oe = OWN;
OWN.d  = Q0 # (OWN & !nEXP_ACK.io) # (OWN & !nEXP_DATA_EN.io);
OWN.ar = nS_AS & nEXP_ACK.io & nEXP_DATA_EN.io;

nL_CS.d = !Q0;                                                        /* .ap = nS_AS on all three strobes */
nL_RD.d = !(Q0 & S_RW);
nL_WR.d = !((Q0 & !S_RW & !Q1) # (Q0 & !S_RW & !Q2));
A_LE    = nL_RD;

D_DIR.d  = (Q0 & !S_RW) # (!Q0 & D_DIR);
nD_OE0.d = !(Q0 & Q1);                                                /* .ap = nS_AS on both */
nD_OE2.d = !((Q0 & Q1 & Q2) # (Q0 & Q1 & !S_RW));
nD_OE1   = nD_OE0 # nS_AS;
nD_OE3   = nD_OE2 # nS_AS;

nEXP_IRQ = 'b'0;                nEXP_IRQ.oe = !nL_IRQ & nL_RESET;
```

* **The answers follow the slot's rules** ([VideoCard.md](VideoCard.md) 2.4). AS itself raises nEXP_ACK and nEXP_DATA_EN. The CPLD lets go of them only once both read high, so the 1K pull-ups never have to raise a line alone.
* **With one exception, which the video card has too.** At the end of a read, AS turns the data chips off and raises nEXP_DATA_EN together, instead of one after the other. For up to 10 ns the card and V4's buffers then both drive the slot's data lines, but with the same data (5.3). In return, the 68030's bus is free sooner.
* **In a read, the data comes on a byte at a time.** The slot has only four ground pins. If 32 outputs switched together, the card's ground could move enough to make AS look as if it had gone high.
* **A missed edge costs a clock, and nothing else.** AS can fall just before R1. If Q0 misses it, the whole cycle shifts by one clock (5.3).

### 4.3 The three LVTH chips

| Chip | What it does |
|---|---|
| 2 x SN74LVTH162245 | The data. The A side, which has 22 ohm in its outputs, faces the slot. |
| SN74LVTH162373, first half | Latches EXP_A1-EXP_A7 and EXP_A16 |
| SN74LVTH162373, second half | Always open. It passes nL_CS, nL_RD, nL_WR and nL_RESET on at 3.3 V. Four channels are spare. |

* **All three run from the card's 3.3 V.** They take 5 V signals, and leave their pins alone while they have no power.
* **The data bits can use the '162245s' channels in any order,** as long as both ends match. The card only takes longwords, so the four bytes always work together. That makes the layout easier.

### 4.4 With a blank CPLD

The CPLD's pins float until it's programmed. 10K pull-ups hold off the data chips and the '162373's outputs meanwhile, and three more, at the LAN9218, hold its strobes off. The mainboard's pull-ups hold the answer and interrupt lines. So the card can be programmed in its slot.

## 5 The bus cycle

### 5.1 Step by step

| Edge | Read | Write |
|---|---|---|
| R1 | The CPLD sees AS low and its address | The same |
| F1 | nCS and nRD go low, the address latch closes, nEXP_ACK and nEXP_DATA_EN go low | nCS and nWR go low, the data chips turn towards the LAN9218, nEXP_ACK goes low |
| F2 | The first byte goes onto the slot, and the second a few ns later | The 68030's data goes on to the chip |
| F3 | The third and fourth bytes | nWR goes high, and the chip takes the data |
| F4 | The 68030 takes the data, then negates AS | The 68030 negates AS |
| AS high | nRD goes high, the data chips turn off, nEXP_ACK and nEXP_DATA_EN go high | The data chips turn off, nEXP_ACK goes high |

### 5.2 Why the address is latched

With nCS and nRD held low, the LAN9218 takes every change of address as another read. At the end of a 68030 cycle, the next cycle's address can arrive before nRD is back up. For a register that does no harm, but a FIFO would give up a longword that nobody takes.

I ran the same simulation with a plain buffer in the latch's place. About 2,500 of some 12,800 reads took an extra one, and packet data was lost. With the latch, none of 19,632 did. It closes just after nRD falls and opens just after nRD rises.

### 5.3 The simulation

The bench puts the card's CPLD and buffers, and a model of the LAN9218's bus that checks every limit in the data sheet, into a slot of V4. The mainboard half is the video card's bench ([`tb_slot.sv`](../fpga/video/tb_slot.sv)), and V4's HDL runs unchanged in it. Delays are drawn at random between their limits, then set to the four combinations of slow and fast for the card and the mainboard.

**It passed, with 28,732 card cycles** in the main run, every one 5 clocks, in among accesses to V4's own registers.

| Check | Worst seen | Limit |
|---|---|---|
| nRD low, nWR low | 176 ns, 118 ns | 32 ns at least |
| Strobes high between accesses | 94 ns | 13 ns at least |
| Cycle time | 310 ns | 45 ns at least |
| Address set up before a strobe, held after it | 63 ns, 0.6 ns | 0 ns each |
| Write data set up, held | 50 ns, 53 ns | 7 ns, 0 ns |
| nEXP_ACK low after R1, for 5 clocks | 52.8 ns | 54 ns at most |
| Read data at the 68030, before it's taken | 23 ns | 4 ns at least |
| V4's buffers off the 68030's data bus after AS (its #29A) | 37 ns | 50 ns at most |
| Start of a read: from V4's buffers off the slot to the card's on | 40 ns | 0 ns at least |
| End of a read: both on the slot, with the same data | 10 ns | no limit: the data is the same |
| The answer lines let go before the next AS | 17 ns | 0 ns at least |

**Further runs, all passed:**
* **nEXP_ACK late,** by up to 20 ns, then by up to 140. Cycles took 5 to 8 clocks, and every check still passed. So the 1.2 ns left on nEXP_ACK protects a clock of speed, not the data.
* **AS late at the CPLD's first flip-flop,** so that it missed R1 now and then. Those cycles took 6 clocks.
* **Bytes, words, three bytes and misaligned longwords.** All were refused, without a strobe to the chip.
* **Reset and interrupt** (Section 8).

**What it leaves out:** loads, reflections and ground bounce on the real board, the LAN9218's network side, and any speed above 16 MHz.

### 5.4 Pauses the driver has to add

A register can read stale for a moment after certain accesses, so the chip wants a pause first. How long depends on the register being read (data sheet, 6.1.1 and 6.1.2). The bus always leaves at least 186 ns after a write and 94 ns after a read. That covers everything except these, which need one read of BYTE_TEST in between:

| First | Then | The chip needs |
|---|---|---|
| Any write | A read of PMT_CTRL | 315 ns |
| A read of the RX data FIFO or the RX status FIFO | A read of RX_FIFO_INF | 135 ns |
| A read of the TX status FIFO | A read of TX_FIFO_INF | 135 ns |
| A read of RX_DROP | Another read of RX_DROP | 180 ns |

## 6 The LAN9218's circuit

This follows SMSC's [schematic checklist](https://ww1.microchip.com/downloads/aemDocuments/documents/OTH/ProductDocuments/SupportingCollateral/LAN9218TQFPRevDSchematicChecklist.pdf) for the chip in this package. Its pin numbers agree with the data sheet's.

### 6.1 Supplies

| Pins | Connect to | Capacitors |
|---|---|---|
| VDD_IO 20, 28, 35, 42, 48, 55, 61, 97; VREG 2; VDD_REF 8 | 3.3 V | 0.01 uF at each pin, 0603 or smaller |
| ATEST 9 | 3.3 V, at the same point as VDD_REF | |
| VDD_A 81, 85, 89 | 3.3 V through a ferrite bead (VDDA below) | 0.01 uF at each pin, and 10 uF on each side of the bead |
| VDD_CORE 3 and 65 | Each other, with a wide trace, and nothing else. The chip makes this 1.8 V itself. | 0.01 uF at each pin, and 10 uF ceramic at pin 3 |
| VDD_PLL 7 | Nothing else. This 1.8 V is the chip's own too. Keep it apart from VDD_CORE. | 0.01 uF and 10 uF ceramic, without vias |
| Grounds 1, 4, 11, 19, 27, 34, 41, 47, 54, 60, 66, 77, 80, 86, 88, 96 | One ground plane, not split | |

### 6.2 The other pins

| Pin | Connect to |
|---|---|
| XTAL1 6, XTAL2 5 | The 25 MHz crystal, with 1M across it, 0 ohm in series with XTAL2, and 33 pF from each side to ground |
| RBIAS 10 | 12.0K, 1 %, to ground |
| EXRES1 87 | 12.4K, 1 %, to ground |
| PD 75 | 10K to ground |
| AMDIX_EN 73 | 1K to 3.3 V, which turns Auto-MDIX on |
| SPEED_SEL 74 | Open, for 100 Mbit/s and auto-negotiation |
| EEDIO 67 | 10K to 3.3 V, which sets the 32-bit bus at reset; also the EEPROM (6.3) |
| A1-A7 18-12, FIFO_SEL 76 | The latch: EXP_A1-EXP_A7, and EXP_A16 |
| nCS 94, nRD 92, nWR 93 | The '162373, with 10K to 3.3 V on each |
| nRESET 95 | The '162373 |
| IRQ 72 | The CPLD, with 10K to 3.3 V |
| nLED1 98, nLED2 99 | The jack's LEDs (7.3) |
| nLED3 100, PME 70 | Test pads |
| NC 71, 84, 90, 91 | Open |

With 33 pF, the chip's 3 pF and about 2 pF of trace on each side, the crystal sees about 19 pF. It's made for 20.

### 6.3 The MAC address

**A Microchip [93AA46AE48](https://www.microchip.com/en-us/product/93AA46AE48)** holds it: an EEPROM that's sold with a unique address already written. Its data sheet names the LAN9218 among the controllers that load it by themselves, at power-up and after every reset.

| EEPROM pin (SOIC-8) | LAN9218 |
|---|---|
| 1 CS | EECS 68 |
| 2 CLK | EECLK 69. **No pull-down:** low during reset switches the chip off. |
| 3 DI | EEDIO 67 |
| 4 DO | EEDIO 67, through 1K |
| 5 VSS, 8 VCC | GND, 3.3 V |

* **The card works without it,** so it can be left out. Then the driver has to write an address at every start, and someone has to choose one that no other machine on the network uses.
* **The address can be overwritten.** The driver should never send the EEPROM a write command.

## 7 The jack: TE 5-2301994-8

The pins are from TE's [product drawing](https://www.te.com/commerce/DocumentDelivery/DDEController?Action=srchrtrv&DocNm=5-2301994-8&DocType=Customer%20Drawing&DocLang=English&DocFormat=pdf&PartCntxt=5-2301994-8), C-5-2301994-8 Rev A1. The [PDF in `datasheets`](../datasheets/5-2301994-8.pdf) is TE's application specification for the whole family. It has the hole patterns and the panel openings, but not this jack's pin functions.

### 7.1 Pins

| Jack pin | What it is | Connect to |
|---|---|---|
| P1, P2 | Transmit, + and - | TPO+ 79, TPO- 78 |
| P3 | Transmit centre tap | CT |
| P7, P8 | Receive, + and - | TPI+ 83, TPI- 82 |
| P6 | Receive centre tap | CT |
| P4, P5 | Not connected, and may be missing | Open |
| P9-P12 | The LEDs | 7.3 |
| Two shield tabs | The cable's shield and termination | Chassis ground |

On the chip's side the card adds:
* 49.9 ohm, 1 %, from each of the four lines to VDDA;
* 10.0 ohm, 1 %, from VDDA to CT, the net that joins the two centre taps, and 0.022 uF from CT to ground.

### 7.2 Does it suit the chip?

**By its drawing, yes:**
* **The transformers are 1:1 both ways, with both centre taps brought out.** Auto-MDIX needs that, because the chip may swap the two pairs.
* **The cable's termination is inside:** four 75 ohm resistors and a 1000 pF, 2 kV capacitor, as the checklist wants them. The card needs none of its own.
* **350 uH at least, with 8 mA of bias,** 1.2 dB of loss at most up to 100 MHz, and 2,250 V DC of isolation.

**It isn't on SMSC's list of magnetics** ([AN 8.13](http://ww1.microchip.com/downloads/en/AppNotes/en562793.pdf)), so nobody has vouched for the pair. It's the same kind as the parts that are on it: four cores, for Auto-MDIX.

### 7.3 The LEDs

There are two, and each is green one way round and yellow the other.

| LED | Green | Yellow | Proposed use |
|---|---|---|---|
| P11, P12: left, seen from the cable | P12 positive | P11 positive | **Green for link and traffic:** P12 to 3.3 V through a resistor, P11 to nLED2 |
| P9, P10: right | P10 positive | P9 positive | **Yellow for 100 Mbit/s:** P9 to 3.3 V through a resistor, P10 to nLED1 |

* **nLED2** lights with the link and blinks with traffic. **nLED1** lights at 100 Mbit/s, and also while the chip is still negotiating.
* **Both stay dark until the driver turns them on,** in GPIO_CFG.
* **The resistors:** 332 ohm, as in Microchip's example circuit, gives about 3 mA. Jeff's 1K rule for green and yellow was made for 5 V, and from 3.3 V leaves about 1 mA.
* **Left and right are judged from where the pins are.** The drawing doesn't say it in words.

### 7.4 Holes and bracket

* **The hole pattern has to be drawn,** from Sheet 2 of the drawing. DipTrace's RJ-45 library doesn't have this jack. Holes: eight of 0.90 mm (P1-P8), four of 1.02 (P9-P12), two of 1.60 for the shield, and two of 3.25 for the posts.
* **The jack's face stands 2.03 mm in front of the bracket's rear side,** through a 16.50 x 14.13 mm opening, so that its spring fingers touch the metal. The posts are then 8.77 mm behind the bracket's rear side.
* **The bracket:** Keystone's [9202](https://www.keyelco.com/userAssets/file/K75p132.pdf), a blank ISA bracket with two tabs for the card, 56.5 mm apart. The opening has to be cut. This bracket would suit the video card too.
* **Measure the case first.** I couldn't find how wide an ATX case's opening is behind the bracket. If the 13.5 mm jack doesn't go through, its face has to stay behind the bracket, with an opening only for the plug.

## 8 Interrupt and reset

### 8.1 The interrupt

| Jumper | Slot line | Slot pin | Vector | Mask bit in 0x3000_0201 |
|---|---|---|---|---|
| 1-2 (recommended) | nEXP_IRQ1 | B21 | 0xB1 | 5 |
| 2-3 | nEXP_IRQ2 | A23 | 0xB2 | 4 |

* **Line 1, because it goes first** when two cards ask at once. The video card's refresh interrupt is on line 3. A late refresh costs a frame, and a late network interrupt can cost packets.
* **The line stays low until the handler clears the cause** in INT_STS. The handler should then read a register back before RTE, because the line rises slowly through its 10K.
* **In the simulation,** the interrupt reached the 68030 about 0.2 us after the LAN9218 raised it, with vector 0xB1.

### 8.2 Reset

The chip wants nRESET low for at least 200 us, and V4's resets can be shorter:

| Reset | How long the slot sees it |
|---|---|
| The reset button | 150 ms |
| A software reset | 64 us |
| The 68030's RESET instruction | 32 us |

* **The CPLD holds nRESET low for 8,192 clocks more,** 512 us at 16 MHz.
* **Until then the card doesn't answer,** so a read ends in V4's bus error after 15 us. The driver should try for a few ms before it decides there's no card.
* **A RESET instruction clears the card too.** The driver has to set it up again afterwards.

## 9 Power

| Load | Supply | Current |
|---|---|---|
| LAN9218 | 3.3 V | 153 mA at most |
| The jack's transformers | 3.3 V | 108 mA at most |
| LVTH chips, LEDs, pull-ups, EEPROM | 3.3 V | about 30 mA allowed |
| **3.3 V in all** | | **about 290 mA** |
| ATF1504AS-10 | 5 V | 105 mA typical |
| **From the slot** | 5 V | **about 0.4 A** |

* **A [TLV1117LV33](https://www.ti.com/product/TLV1117LV) makes the 3.3 V** from the slot's +5 V. It turns about 0.5 W into heat, which is about 30 degrees of rise in SOT-223 on TI's test board.
* **It's the only 3.3 V supply on the card,** so the chip, its transformers and the buffers that drive it all come up together, as the data sheet asks (notes 7-4 and 7-5).

## 10 Speed

These are estimates from cycle lengths, not measurements.

* **Copying a packet takes about 10 to 11 clocks a longword,** which is 47 to 51 Mbit/s. By the User's Manual's formulas (11.6.7), a MOVEM.L of eight registers takes 48 clocks to read the card and 34 to write DRAM, at 5 and 4 clocks a cycle, plus a few for the loop.
* **TCP/IP comes on top.** It reads all the data once more for the checksum, so a file transfer will be slower than that.
* **The 68030 can't keep up with a full 100 Mbit/s stream.** At that speed the receive FIFO fills in 0.84 ms. After that the chip drops packets, and TCP sends them again. The chip can also ask the other end to wait, with PAUSE frames (AFC_CFG).

## 11 Software

### 11.1 Starting up

1. Read BYTE_TEST (0x5100_0064), with a bus-error handler of its own in place, until it answers 0x2143_6587. This read is needed in any case: after a reset, writes don't work until the chip has been read once.
2. Wait for READY in PMT_CTRL, for 100 ms at most. Check ID_REV: its low half reads 0x8A11.
3. Do a soft reset (HW_CFG), then set the FIFO split. **Bit 20 of HW_CFG must be written as 1.**
4. Wait for E2P_CMD's busy bit to clear. The MAC address is then in ADDRH and ADDRL, if the EEPROM is fitted.
5. Turn the LEDs on (GPIO_CFG), start auto-negotiation in the PHY, and wait for the link.
6. Set the receive offset to 2, so the IP header falls on a longword, then enable the transmitter, the receiver and the interrupts.

**Two tests need no cable:** SW_INT raises the card's interrupt, and the MAC's loopback returns what was sent.

### 11.2 Packets

* **Receiving:** read the RX status FIFO for the length, then copy (length + 5) / 4 longwords from 0x5101_0000. The 5 is 2 for the offset and 3 to round up. The length includes the 4-byte CRC.
* **Sending:** check the space in TX_FIFO_INF, then write command A, command B and the data to 0x5101_0000. The data can start at any address in memory: the driver copies whole longwords, and gives the address's low two bits in command A as the offset.

### 11.3 The TCP/IP stack

**I suggest [lwIP](https://github.com/lwip-tcpip/lwip).** It's C under a BSD licence, made for systems with tens of kilobytes of free RAM and about 40 KB of code space. It has DHCP, TCP, UDP, DNS and a small web server. It runs without an operating system: [its example](https://raw.githubusercontent.com/lwip-tcpip/lwip/master/doc/NO_SYS_SampleCode.c) has the interrupt queue each packet, and the main loop hand them over.

The driver is three functions in its [template](https://raw.githubusercontent.com/lwip-tcpip/lwip/master/contrib/examples/ethernetif/ethernetif.c): start, send and receive. For the chip itself, Linux's [smsc911x.c](https://raw.githubusercontent.com/torvalds/linux/master/drivers/net/ethernet/smsc/smsc911x.c) shows every step. It's GPL, so use it to learn from, not to copy.

### 11.4 In the BIOS source

* **`ROSCOE_NIC`** ([`Roscoe.h`](../../src/Roscoe/Hardware/Roscoe.h) line 70) is 0x5020_0000. It has to become 0x5100_0000.
* **The interrupt table already fits** ([`Interrupt.c`](../../src/Roscoe/Shared/Interrupt.c)). The entries for 0xB1 and 0xB2 have V4's mask bits, under V3's names: `INTVECT_IRQ3A_USB` and `INTVECT_IRQ3B_EXPANSION_T3`. The old NIC interrupt, 0xD1, isn't V4's.
* **A bus error stops the machine.** `Fault()` prints the registers and loops for ever. So looking for the card needs another handler for that moment.
* **In the monitor, use `rd` and `wd`.** They read and write longwords. `d` dumps byte by byte, which this card refuses, so it ends in that bus error.
* **WIZnet's `ioLibrary`** is for chips with TCP/IP in hardware, like the W5300, so it can't drive this one.

## 12 Parts and layout

### 12.1 Parts

| Ref | Part | Package | Notes |
|---|---|---|---|
| U1 | Microchip LAN9218-MT | TQFP-100, 0.5 mm pitch | **Jeff's stock** |
| U2 | Microchip ATF1504AS-10AU44 | TQFP-44 | As V4's U11 |
| U3, U4 | TI SN74LVTH162245DLR | SSOP-48 | As on the video card |
| U5 | TI [SN74LVTH162373](https://www.ti.com/product/SN74LVTH162373)DLR | SSOP-48 | Active at TI |
| U6 | Microchip 93AA46AE48-I/SN | SOIC-8 | 6.3 |
| U7 | TI TLV1117LV33DCYR | SOT-223 | Active at TI. Pin 1 is GND, 2 and the tab the output, 3 the input. |
| Y1 | Abracon [ABLS-25.000MHZ-20-D2YF-T](https://www.digikey.co.uk/en/products/detail/abracon-llc/ABLS-25-000MHZ-20-D2YF-T/8581978) | HC49/US, surface mount | Active at DigiKey. Keep the F: without it, an ABLS of this frequency runs on its third overtone. |
| FB1 | Murata [BLM21PG221SN1D](https://www.digikey.co.uk/en/products/detail/murata-electronics/BLM21PG221SN1D/574418) | 0805 | Active at DigiKey. 220 ohm at 100 MHz, 2 A. |
| J1 | The card's fingers | `16BIT_ISA_EDGE` | The video card's part, `EXP_BUS_EDGE_CARD` |
| J2 | TE 5-2301994-8 | Through-hole | **Jeff's stock** |
| J3 | 2 x 10 header | `LOGICA-HDR-2x10` | Logic analyser, with V4's pinout (below) |
| J4 | 2 x 5 header | 0.1" | JTAG, as V4's J11 |
| JP1 | 1 x 3 header and shunt | 0.1" | The interrupt line (8.1) |
| | Keystone 9202 bracket | | 7.4 |

| Value | How many | Where |
|---|---|---|
| 49.9 ohm, 1 % | 4 | The line pairs (7.1) |
| 10.0 ohm, 1 % | 1 | CT |
| 12.0K and 12.4K, 1 % | 1 each | RBIAS, EXRES1 |
| 332 ohm | 2 | The LEDs (7.3) |
| 1K | 2 | AMDIX_EN, the EEPROM's DO |
| 10K | 14 | Pull-ups to 3.3 V on nD_OE0-nD_OE3, D_DIR, nBUF_EN, nCS, nRD, nWR, IRQ and EEDIO; to +5 V on TDI and TMS; pull-down on PD |
| 1M, 0 ohm | 1 each | The crystal |
| 33 pF, C0G | 2 | The crystal |
| 0.01 uF, 0603 | 16 | The LAN9218 (6.1) |
| 0.022 uF | 1 | CT |
| 0.1 uF | 17 | The LVTH chips, the CPLD, the EEPROM |
| 10 uF, ceramic | 6 | VDD_CORE, VDD_PLL, both sides of FB1, the regulator's input and output |
| 100 uF | 1 | +5 V, at the fingers |
| 1210 footprint | 1 | Joins chassis ground to ground: 0 ohm, a capacitor or a bead |

**The analyser's 16 signals:** S_CLK, nS_AS, S_RW, nEXP_ACK, nEXP_DATA_EN, nL_CS, nL_RD, nL_WR, nL_RESET, nL_IRQ, A_LE, D_DIR and nD_OE0-nD_OE3. The five that come from the slot go through a resistor at the point where they leave the trace, so the header hangs no stub on the slot.

**In DipTrace:** its libraries have the LAN9218-MT, both LVTH parts in the DL package, and V4's library has the ATF1504. Check each pattern against its data sheet before ordering. The jack's has to be drawn.

### 12.2 Layout

* **Four layers, with an unbroken ground plane.** Several vias to each ground finger, as on the video card.
* **The jack at the bracket end, the LAN9218 beside it,** and the 49.9 ohm resistors close to the LAN9218.
* **The two line pairs:** 100 ohm differential, each matched within 1.3 mm, without vias if possible, and 7.6 mm from other fast signals.
* **No ground or supply plane under the jack.** A separate chassis-ground area there takes the shield tabs, and meets the ground plane at the 1210 footprint only.
* **The crystal and its capacitors right at pins 5 and 6.**
* **The slot's lines short:** the CPLD, the latch and the data chips next to the fingers.

## 13 Decisions for Jeff

All are open. 1 to 10 settle the board, and 11 where its files go. 12 can wait until Phase 7.

| # | Recommendation | The alternative |
|---|---|---|
| 1 | **A 32-bit port at 0x5100_0000** (2.2) | 16 bits at 0x4100_0000: one data chip less, and half the speed |
| 2 | **Buffers and an address latch between the slot and the chip** (4.3) | Straight onto the slot: two chips less, but the LAN9218 would be driven while its 3.3 V is still off. It needs the latch either way (5.2). |
| 3 | **An ATF1504AS-10 for the logic** (Section 4), V4's part, cable and software | Another CPLD, at 3.3 V, with a buffer of its own for the slot's answers |
| 4 | **The byte lanes reversed** (3.2) | Straight: registers read normally, and software swaps every longword of every packet |
| 5 | **Aligned longwords only** (4.1) | Smaller reads as well, so the monitor's `d` works on the registers. Smaller writes can't work in any case, because the chip has no byte enables. |
| 6 | **The FIFO window on EXP_A16** (2.2) | None: copy loops would use one fixed address, so no MOVEM.L |
| 7 | **nEXP_IRQ1, with a jumper for nEXP_IRQ2** (8.1) | One of the two, wired |
| 8 | **The MAC address from a 93AA46AE48** (6.3) | No EEPROM: the BIOS keeps an address and writes it at every start |
| 9 | **The LEDs:** green for link and traffic on the left, yellow for 100 Mbit/s on the right, with 332 ohm (7.3) | 1K, Jeff's usual value, which is dimmer here |
| 10 | **A logic-analyser header** with V4's LOGICA pinout (12.1) | None, which saves some room |
| 11 | **The CPLD's source and bench in a new folder, `plds/NETCARD`,** starting with `NETCARD_REV1.PLD` | Another place |
| 12 | **lwIP as the TCP/IP stack** (11.3) | Another stack, or one of our own |

## 14 Build plan

| # | Phase | Done when |
|---|---|---|
| 1 | Agree the design: Section 13 | Jeff has answered 1 to 11 |
| 2 | The CPLD's source, its JED, and the bench from 5.3 with a check script, in the repository | It fits, and the bench passes |
| 3 | The schematic and the layout, which Jeff draws in DipTrace. A companion document gets the parts, every connection, and a check for the exported netlist, as [VideoCardPCB.md](VideoCardPCB.md) has. | The netlist passes the check |
| 4 | The finished card on the bench, outside a slot: 3.3 V, the LAN9218's two 1.8 V supplies (pins 3 and 7), and programming the CPLD | The voltages are right, and the CPLD verifies |
| 5 | In a slot, from the monitor: BYTE_TEST, ID_REV, the LEDs | `rd` at 0x5100_0064 gives 0x2143_6587 |
| 6 | A test program: the interrupt with SW_INT, the MAC's loopback, then the link and real packets | It answers a ping |
| 7 | lwIP in the BIOS | A file comes in over the network |

Phases 1 to 4 don't need a working V4. Phase 5 needs V4's SRAM, UART and slots running.

## 15 Still to check

* **The jack, on one from stock:** which LED is on P11 and P12, with a meter's diode range, and whether the pins still take solder. TE wants old stock checked after a year in storage. The drawing gives no current for the LEDs.
* **The case's opening** behind the bracket, against the 13.5 mm jack (7.4).
* **EBUS_CPU_CLK at the card.** It's a real clock for this CPLD, on a line that runs past all three slots. Look at it with a scope in SLOT2 and SLOT3 before trusting the card.
* **DipTrace's patterns** against the data sheets (12.1).
* **Errata:** I searched the web for a LAN9218 errata sheet and found none.
* **Three data sheets to add to `datasheets`,** if Jeff wants them: TE's product drawing (7), TI's SN74LVTH162373 and TLV1117LV.

**Noticed on the way,** and not changed:
* the network card's address in the memory-map workbook and in `Roscoe.h` (2.2, 11.4);
* the monitor's `map` command gives the network card the range 0x4000_0400 to 0x501F_FFFF, which wasn't right for V3 either ([`Monitor.c`](../../src/Roscoe/Shared/Monitor.c) line 1276).

## Sources

* **The slot and V4:** [VideoCard.md](VideoCard.md) Section 2, [`RoscoeMainboardV4Final.net`](../schematic/RoscoeMainboardV4Final.net), [`busctrl.v`](../fpga/hdl/busctrl.v), [`intctrl.v`](../fpga/hdl/intctrl.v), [`roscoe_timing.xdc`](../fpga/roscoe_timing.xdc), [NextPCB.md](NextPCB.md).
* **The LAN9218:**
  * [the data sheet](../datasheets/Lan9218Datasheet.pdf), DS00002409A: pins in Section 2, byte order in 3.6, EEPROM in 3.8, registers in Section 5, bus timing in Section 6, electrical limits in Section 7;
  * SMSC's [schematic checklist](https://ww1.microchip.com/downloads/aemDocuments/documents/OTH/ProductDocuments/SupportingCollateral/LAN9218TQFPRevDSchematicChecklist.pdf) for it, Rev D;
  * [AN 8.13](http://ww1.microchip.com/downloads/en/AppNotes/en562793.pdf) on magnetics, [AN 12.5](https://ww1.microchip.com/downloads/aemDocuments/documents/OTH/ApplicationNotes/ApplicationNotes/en562725.pdf) on the bus, and [AN 24.16](http://ww1.microchip.com/downloads/en/AppNotes/AN24.16-Application-Note-DS00003004A.pdf), which has an example circuit and layout rules.
* **The jack:** TE's [product drawing](https://www.te.com/commerce/DocumentDelivery/DDEController?Action=srchrtrv&DocNm=5-2301994-8&DocType=Customer%20Drawing&DocLang=English&DocFormat=pdf&PartCntxt=5-2301994-8) and [product page](https://www.te.com/en/product-5-2301994-8.html), the [application specification](../datasheets/5-2301994-8.pdf) 114-94447, and [DigiKey's page](https://www.digikey.co.uk/en/products/detail/te-connectivity-amp-connectors/5-2301994-8/7516864), which gives its four cores and Auto-MDIX.
* **The other chips:** the [ATF1504AS data sheet](<../datasheets/ATF1504AS(L).pdf>), whose delays the simulation uses, TI's [SN74LVTH162245](../datasheets/sn74lvth162245.pdf), and the vendor pages linked in 6.3, Section 9 and 12.1.
* **The bracket:** Keystone's [catalogue page](https://www.keyelco.com/userAssets/file/K75p132.pdf).
* **The 68030:** its [User's Manual](../datasheets/MC68030UM.pdf), Sections 11.5 and 11.6.7, for MOVEM.L.
* **Software:** lwIP's and Linux's files linked in 11.3, and Roscoe's BIOS source.

## History

| Version | Date | Change |
|---|---|---|
| 0.1 | 18 Dec 2026 | First version: the window, the CPLD and the buffers, the bus cycle with a trial fit and a simulation in a V4 slot, the LAN9218's circuit, TE's jack, parts, software, a build plan, and twelve decisions for Jeff. |
