# Roscoe V3 to V4: what changes for software

**Version 1.1, 11 Dec 2026.** This compares the two boards as software sees them.
* **V3** is the V2 PCB with the CS0-CS3 changes ([changes.md](changes.md)), running BUSCTRL rev 31, DEVMAP rev 24, INTCTRL rev 17 and the original PTC.
* **V4** is the FPGA board ordered on 29 Nov 2026 (`schematic/RoscoeMainboardV4Final`). It runs `busctrl.v` revision 2, `intctrl.v` revision 1 and `dramctrl.v` revision 2 in the FPGA, and IOCTRL rev 1. The FPGA logic has only run in simulation so far.

In the V4 tables, **bold** marks what's different from V3.

## At a glance

**Software has to change for:**
1. **IDE registers and byte order.** The data lanes are swapped, so the 8-bit registers move to the even byte, and sector data arrives in a PC's byte order (Section 3).
2. **The timer.** The PTC leaves 0x4000_0400. A new one, which Jeff is redesigning, goes at 0x3000_0400. Until it exists, V4 has no timer interrupts. The boot loader's IDE wait times out on the PTC's interrupt counter (Section 4.2).

**Software may notice:**

3. **New bus errors.** The VMEM window with no card fitted, and 0x3000_0900-0x30FF_FFFF, now end in a bus error. V3 answered both at once (Section 4.3).
4. **The interrupt controller.**
   * The masks can be read, and there's a request register.
   * The three expansion lines all run at level 3, with writable masks.
   * The level-7 debug button is gone, and the power-controller interrupt can be enabled.
   * Clearing a mask bit drops a latched edge (Section 2).
5. **Reset.** The 68030's RESET instruction is safe to use now. The software reset lasts 1024 clocks, and its register can be read (Section 4.1).
6. **New registers:** design version, control and scratch at 0x3000_0203, 0x206 and 0x207 (Section 1.4).
7. **Timing only:** boot-flash reads, RTC cycles, UART and latch writes, IDE fast-window writes and card cycles each take one to three wait states more (Section 4.4).

## 1 Memory map

### 1.1 V3

| Range | Port | Wait states | Contents |
|---|---|---|---|
| 0x0000_0000-0x07FF_FFFF | 8 | 0 | Boot flash, 512 KB, repeated every 512 KB. The reset vectors are at 0. |
| 0x0800_0000-0x0FFF_FFFF | 16 | 0 | Nothing fitted: answered at once, and reads float. |
| 0x1000_0000-0x1FFF_FFFF | 32 | 0 | SRAM: banks 1-4 at 0x1000_0000 + n MB (to 0x103F_FFFF). The rest of the region is answered but selects nothing. |
| 0x2000_0000-0x2FFF_FFFF | - | - | Bus error at once. |
| 0x3000_0000-0x30FF_FFFF | 8 | 0-2 | On-board devices (1.3). Empty space is answered at once. |
| 0x3100_0000-0x3FFF_FFFF | 8 | card | 8-bit card space: ends when a card asserts nEXP_ACK, or in a bus error after 224-240 clocks. |
| 0x4000_0000-0x40FF_FFFF | 16 | 0-7 | IDE and the PTC (1.3). Empty space is answered at once. |
| 0x4100_0000-0x4FFF_FFFF | 16 | card | 16-bit card space. |
| 0x5000_0000-0x501F_FFFF | 32 | 0 | VMEM window, 2 MB (nEXP_VMEM_CS). BUSCTRL grants it itself, card or no card, and the bus timeout skips it. |
| 0x5020_0000-0x5FFF_FFFF | 32 | card | 32-bit card space. |
| 0x6000_0000-0x7FFF_FFFF | - | - | Nothing answers: bus error after 224-240 clocks. |
| 0x8000_0000-0xFFFF_FFFF | 32 | 1, plus refresh | DRAM: eight ranks of 64 MB from 0x8000_0000 ([DRAM.md](DRAM.md)). Above the ranks, cycles are answered with no RAS, and reads float. |
| CPU space | | | Interrupt acknowledge, with the vector from INTCTRL. 68882 coprocessor cycles. Anything else, or an FPU cycle with no FPU fitted, ends in the bus timeout (the F-line exception for the FPU). |

### 1.2 V4

| Range | Port | Wait states | Contents | Change from V3 |
|---|---|---|---|---|
| 0x0000_0000-0x07FF_FFFF | 8 | **1** | Boot flash, as on V3 | **Reads and writes take 1 wait state (V3: 0).** |
| 0x0800_0000-0x0FFF_FFFF | 16 | 0 | Nothing fitted: answered at once | - |
| 0x1000_0000-0x1FFF_FFFF | 32 | 0 | SRAM, banks as on V3 | **Synchronous cycles and bursts are coming, switched on by the control register (1.4).** |
| 0x2000_0000-0x2FFF_FFFF | - | - | Bus error at once | - |
| 0x3000_0000-0x3000_08FF | 8 | 0-4 | On-board devices and the FPGA registers (1.3, 1.4) | **The register block can be read and has new registers. The PTC moves in at 0x400.** |
| 0x3000_0900-0x3FFF_FFFF | 8 | card | 8-bit card space | **It now starts at 0x3000_0900. V3 answered 0x3000_0900-0x30FF_FFFF at once; on V4 it bus-errors with no card.** |
| 0x4000_0000-0x40FF_FFFF | 16 | 0-7 | IDE (1.3). The rest is answered at once. | **The PTC has left 0x4000_0400. The IDE byte lanes are swapped (Section 3).** |
| 0x4100_0000-0x4FFF_FFFF | 16 | card | 16-bit card space | - |
| 0x5000_0000-0x50FF_FFFF | 32 | **card** | VMEM window, **16 MB** (nEXP_VMEM_CS) | **16 MB, not 2. A card must answer it, so with no card it bus-errors. V3 granted it at once.** |
| 0x5100_0000-0x5FFF_FFFF | 32 | card | 32-bit card space | **Starts above the larger VMEM window.** |
| 0x6000_0000-0x7FFF_FFFF | - | - | Bus error after **240** clocks | **240 clocks exactly (15 us at 16 MHz).** |
| 0x8000_0000-0xFFFF_FFFF | 32 | 1, plus refresh | DRAM, ranks as on V3 | **It may need a second wait state (NextPCB Section 10).** |
| CPU space | | | Interrupt acknowledge, with the vector from the FPGA. 68882 cycles, through a '138 as before. Anything else ends in the bus timeout. | - |

### 1.3 On-board device windows

**8-bit, at 0x3000_0000** (on D31-D24):

| Offset | V3 | V4 |
|---|---|---|
| 0x000 | UART channel A: eight registers on A2-A0, repeated through the window | same |
| 0x100 | UART channel B | same |
| 0x200 | INTCTRL: the masks and the power/reset register, write-only | **The FPGA register block, readable (1.4)** |
| 0x300 | RTC: register n at 0x3000_0300 + n | same |
| 0x400 | Empty, answered at once | **The new PTC. It's answered at once until it exists.** |
| 0x500 | VIO window for a card (nEXP_VIO_CS): the card answers | same |
| 0x600 | 7-segment digit A latch (write) | same |
| 0x700 | 7-segment digit B latch (write) | same |
| 0x800 | Status-LED latch (write) | same |
| 0x900-0xFF_FFFF | Empty, answered at once | **8-bit card space: a bus error with no card** |

**16-bit, at 0x4000_0000** (on D31-D16):

| Offset | V3 | V4 |
|---|---|---|
| 0x000, 0x100 | IDE1 /CS0 and /CS1, base timing (PIO mode 0) | same addresses, **byte lanes swapped** |
| 0x200, 0x300 | IDE2 /CS0 and /CS1 | same, **lanes swapped** |
| 0x400 | PTC: two 12-bit timers (Section 4.2) | **Empty, answered at once** |
| 0x800-0xBFF | IDE fast window, for the Data register (PIO mode 2) | same |
| The rest, to 0x40FF_FFFF | Answered at once | same |

### 1.4 The register block at 0x3000_0200

On both boards the block repeats every 16 bytes up to 0x3000_02FF, and reset clears every bit that can be written.

| Address | V3 (INTCTRL rev 17) | V4 (FPGA) |
|---|---|---|
| 0x200 | Mask bits 15-8, write-only | Mask bits 15-8, **read and write** |
| 0x201 | Mask bits 7-0, write-only | Mask bits 7-0, **read and write** |
| 0x202 | Bit 0: power-off request. Bit 1: software reset. Write-only. | The same bits. **A read returns bit 0. A write takes 1 wait state, and with both bits set it only resets.** |
| 0x203 | Reads float | **Design version, read-only: 0x02 since 11 Dec 2026 (the first bitstream read 0x01)** |
| 0x204 | Reads float | **Interrupt requests 15-8, read-only (2.3)** |
| 0x205 | Reads float | **Interrupt requests 7-0, read-only** |
| 0x206 | Reads float | **Control. Bit 0: SRAM synchronous cycles (STERM). Bit 1: SRAM burst fills (CBACK). Both are 0 at reset, and neither does anything yet.** |
| 0x207 | Reads float | **Scratch: read and write, no effect. It's there for bus tests.** |
| 0x208-0x20F | Reads float | **Read 0; writes are ignored.** |

## 2 Interrupts

On both boards the vector is 1, then the level (3 bits), then the source's one-hot letter: A = 0001, B = 0010, C = 0100, D = 1000. Within a level A wins, then B, C and D. An acknowledge at a level with nothing requesting returns 1LLL0000; send every unexpected 1xxxxxxx vector to a spurious-interrupt handler. Reset clears every mask bit.

### 2.1 V3 (INTCTRL rev 17)

| Mask bit (register, bit) | Source | Line | Level | Vector | Request | Mask on V3 |
|---|---|---|---|---|---|---|
| 15 (0x200, 7) | Debug button | vINT7A | 7 (NMI) | 0xF0 | falling edge, latched | writable |
| 14 (0x200, 6) | PTC timer A | vINT6A | 6 | 0xE1 | falling edge, latched | writable |
| 13 (0x200, 5) | PTC timer B | vINT6B | 6 | 0xE2 | falling edge, latched | writable |
| 12 (0x200, 4) | Expansion A29 | vINT5A | 5 | 0xD1 | level, active low | forced to 0 |
| 11 (0x200, 3) | IDE1 INTRQ | vINT5B | 5 | 0xD2 | level, active high | writable |
| 10 (0x200, 2) | IDE2 INTRQ | vINT5C | 5 | 0xD4 | level, active high | writable |
| 9 (0x200, 1) | Expansion A22 | vINT5D | 5 | 0xD8 | level, active low | forced to 0 |
| 8 (0x200, 0) | UART A | vINT4A | 4 | 0xC1 | level, active high | writable |
| 7 (0x201, 7) | UART B | vINT4B | 4 | 0xC2 | level, active high | writable |
| 6 (0x201, 6) | Expansion B22 | vINT4C | 4 | 0xC4 | level, active low | forced to 0 |
| 5 (0x201, 5) | Expansion B21 | vINT3A | 3 | 0xB1 | level, active low | forced to 0 |
| 4 (0x201, 4) | Expansion A23 | vINT3B | 3 | 0xB2 | level, active low | forced to 0 |
| 3 (0x201, 3) | Expansion A24 | vINT2A | 2 | 0xA1 | level, active low | forced to 0; its priority term reads INT3A's request |
| 2 (0x201, 2) | Expansion B23 | vINT2B | 2 | 0xA2 | level, active low | forced to 0 |
| 1 (0x201, 1) | RTC | vINT1A | 1 | 0x91 | level, active low | writable |
| 0 (0x201, 0) | Power controller (U65) | vINT1B | 1 | 0x92 | edge, latched | forced to 0 |

So on V3 only the debug button, the two timers, both IDE ports, both UARTs and the RTC can actually interrupt.

### 2.2 V4 (intctrl.v)

| Mask bit (register, bit) | Source | Line | Level | Vector | Request | Change from V3 |
|---|---|---|---|---|---|---|
| 15 (0x200, 7) | **unused** | - | - | - | - | **The debug button is gone; nothing uses level 7.** |
| 14 (0x200, 6) | PTC timer 1 | inside the FPGA | 6 | 0xE1 | rising edge, latched | **No source until the new PTC exists.** |
| 13 (0x200, 5) | PTC timer 2 | inside the FPGA | 6 | 0xE2 | rising edge, latched | **The same.** |
| 12 (0x200, 4) | **unused** | - | - | - | - | **A29 isn't connected.** |
| 11 (0x200, 3) | IDE1 INTRQ | J4 pin 31 | 5 | 0xD2 | level, active high | - |
| 10 (0x200, 2) | IDE2 INTRQ | J6 pin 31 | 5 | 0xD4 | level, active high | - |
| 9 (0x200, 1) | **unused** | - | - | - | - | **A22 isn't connected.** |
| 8 (0x200, 0) | UART A | | 4 | 0xC1 | level, active high | - |
| 7 (0x201, 7) | UART B | | 4 | 0xC2 | level, active high | - |
| 6 (0x201, 6) | **unused** | - | - | - | - | **B22 isn't connected.** |
| 5 (0x201, 5) | Expansion line 1 | B21 | 3 | 0xB1 | level, active low | **The mask can be set.** |
| 4 (0x201, 4) | Expansion line 2 | A23 | 3 | 0xB2 | level, active low | **The mask can be set.** |
| 3 (0x201, 3) | Expansion line 3 | A24 | **3** | **0xB4** | level, active low | **Level 3, not 2 (V3: 0xA1). The mask can be set.** |
| 2 (0x201, 2) | **unused** | - | - | - | - | **B23 isn't connected.** |
| 1 (0x201, 1) | RTC | | 1 | 0x91 | level, active low | - |
| 0 (0x201, 0) | Power controller (U65) | PWR_REQGR | 1 | 0x92 | **a high pulse, filtered**, latched | **The mask can be set. The line must be low for 1 ms and then high for 1 ms, and pulses the CPU makes itself are ignored.** |

Each expansion line is bussed to every slot, so one card can use more than one, and cards sharing a line drive it open-drain. Nothing uses level 2 or level 7.

### 2.3 What else changed in the controller

* **Readable masks, and a request register.** 0x3000_0204/0205 show each source's request in the masks' bit layout:
  * a level source's line while it's asserted, whatever its mask bit;
  * an edge source's latch.

  The controller presents the requests ANDed with the masks.
* **Clearing a mask bit drops a latched edge** (the timers, the power controller). On V3 a latched edge still interrupted after its mask bit was cleared. Either way, an edge is latched only while its mask bit is set.
* **The vector is captured as the acknowledge starts**, and held to the end of the cycle; V3 decoded it during the cycle. Rev 17's INT2A slip isn't carried over.

## 3 IDE: the byte lanes are flipped

| | V3 | V4 |
|---|---|---|
| DD7-DD0 (the 8-bit registers) | CPU D23-D16, through U38 and U41: the odd byte | **CPU D31-D24, through U38 and U41: the even byte** |
| DD15-DD8 | CPU D31-D24, through U37 and U40: the even byte | **CPU D23-D16: the odd byte** |
| 8-bit register, as a byte | at base + 0x20 x n **+ 1** | **at base + 0x20 x n** |
| 8-bit register, as a word | the value in the low byte | **the value in the high byte** |
| Sector data | swap each word to get a PC's byte order | **already in a PC's byte order: no swap** |
| IDENTIFY: numbers (word fields) | read as 16-bit numbers | **byte-swapped: swap them** |
| IDENTIFY: strings | read in order | **pairs swapped, as on a PC** |

The windows' addresses don't change:
* base timing at 0x4000_0000-0x4000_03FF;
* the fast window at +0x800, for the Data register only;
* A7-A5 as the register number (DA2-DA0). Byte addresses of the 8-bit registers:

| Register | V3 IDE1 | V3 IDE2 | V4 IDE1 | V4 IDE2 |
|---|---|---|---|---|
| Data (16-bit) | 0x4000_0000 | 0x4000_0200 | 0x4000_0000 | 0x4000_0200 |
| Data, fast window | 0x4000_0800 | 0x4000_0A00 | 0x4000_0800 | 0x4000_0A00 |
| Error / Features | 0x4000_0021 | 0x4000_0221 | **0x4000_0020** | **0x4000_0220** |
| Sector count | 0x4000_0041 | 0x4000_0241 | **0x4000_0040** | **0x4000_0240** |
| LBA low / mid / high | 0x4000_0061 / 81 / A1 | 0x4000_0261 / 81 / A1 | **0x4000_0060 / 80 / A0** | **0x4000_0260 / 80 / A0** |
| Device/Head | 0x4000_00C1 | 0x4000_02C1 | **0x4000_00C0** | **0x4000_02C0** |
| Status / Command | 0x4000_00E1 | 0x4000_02E1 | **0x4000_00E0** | **0x4000_02E0** |
| Alt status / Device control | 0x4000_01C1 | 0x4000_03C1 | **0x4000_01C0** | **0x4000_03C0** |

**Check which style the V3 BIOS uses before porting it.** The two pieces of evidence disagree:
* **The captures in TheoryOfOperations 12.2:** the software there used word accesses with the value in the low byte, which suits V3.
* **The boot-loader listing beside this repository** (`roscoe/firmware/BootLoader8612.asm`, June 2025): it reads and writes the 8-bit registers as bytes at the even addresses, such as Status at 0x4000_00E0 and Error at 0x4000_0020. That's the V4 layout; on V3 those reads return DD15-DD8.

## 4 Other changes that reach software

### 4.1 Reset and power

* **The software reset (0x3000_0202 bit 1)** is written the same way.
  * **V3:** BUSCTRL holds reset for 480-497 clocks after the request: 30-31 us at 16 MHz.
  * **V4:** IOCTRL holds it for **1024** clocks: 64 us at 16 MHz.

  On both, a reset clears the interrupt masks and the power-off bit.
* **The 68030's RESET instruction.**
  * **V3:** don't use it. BUSCTRL drives nSYS_RESET push-pull, so the CPU's open-drain pulse fights it.
  * **V4: it's safe.** IOCTRL drives nSYS_RESET only while it holds the board in reset, and high for a clock or two as it lets go; otherwise it leaves the line open.
  * **What the pulse does on V4:** the instruction's 512-clock pulse resets the IDE drives, UART, RTC, display latches (all lit, as in any reset) and cards. It also clears the FPGA's registers: the masks, the power-off bit and the control register. The CPU itself isn't reset, and IOCTRL doesn't stretch the pulse.
* **The power-off request (0x3000_0202 bit 0)** works as before. While it's set, POWER_CONTROL_OUT is driven high to U65's PWR_REQGR pin. On V4 the bit can be read back.
* **The power controller's interrupt** (0x92, mask bit 0) can be enabled on V4; V3 forced its mask to 0. The FPGA filters the line and ignores pulses the CPU makes itself.

### 4.2 The programmable timer (PTC)

* **V3:** a 16-bit device at 0x4000_0400 (TheoryOfOperations Section 10).
  * **Writes:** one control byte, as the low byte of a word at 0x4000_0400 or a byte at 0x4000_0401. Bits 2-0 are timer A's rate and bit 3 runs it; bits 6-4 and 7 do the same for timer B.
  * **Reads:** a word at 0x4000_0400 returns timer A's 12-bit count, and one at 0x4000_0402 timer B's.
  * **Clocks:** timer A runs from 32.768 kHz, and timer B from CPU_CLK / 16.
* **V4:** an 8-bit device in the FPGA at **0x3000_0400**, since the FPGA only sees D31-D24. Its register layout is Jeff's redesign and isn't written yet.
  * **Until it exists:** the window is answered at once, so reads float and writes do nothing, and there are **no timer interrupts**. Nothing answers at 0x4000_0400 either.
  * **Unchanged:** the vectors and mask bits, 0xE1/0xE2 on bits 14 and 13.
* **What this breaks:** code that counts timer interrupts for its timeouts. The boot loader's `IDEWait`, for example, reads `PTCGetInterruptCounter`. That code needs another time source (the RTC, or a calibrated loop) until the new PTC is in.

### 4.3 Bus errors and card space

* **The VMEM window, 0x5000_0000-0x50FF_FFFF, is now ordinary card space.**
  * **With no card:** every access bus-errors after 240 clocks (15 us). V3 granted its 2 MB window at once, card or no card. So code that clears or tests video memory with no card fitted now takes bus errors.
  * **With a card:** the card must answer with nEXP_ACK.
* **0x3000_0900-0x30FF_FFFF is now 8-bit card space.** V3 answered it at once as empty on-board space; V4 bus-errors there with no card.
* **The bus timeout** is 240 clocks on V4, against 224-240 on V3. It now covers the VMEM window too.

### 4.4 Wait states (no code change, only speed)

| Access | V3 | V4 |
|---|---|---|
| Boot flash, read and write | 0 | **1** |
| SRAM | 0 | 0 |
| DRAM | 1, plus refresh | 1, plus refresh (**maybe 2 later**) |
| UART read | 0 | 0 |
| UART write | 0 | **1** |
| RTC read | 2 | **4** |
| RTC write | 2 | **5** |
| 7-segment and LED latch writes | 0 | **1** |
| Interrupt registers at 0x3000_0200 | 0 | 0 (writes to 0x202: **1**) |
| IDE base window, PIO mode 0 | 7 | 7 |
| IDE fast window, read | 2 | 2 |
| IDE fast window, write | 2 | **3** |
| Cards | as soon as the card answers | **at least 1** |
| VMEM window with no card | 0 | **bus error** |

### 4.5 Unchanged

* **Device addresses:** the UARTs, RTC, display latches, IDE windows and the fast window. Only the IDE byte lanes change.
* **Memory:**
  * the SRAM banks;
  * the DRAM ranks and the J3 RAMSIZE jumper;
  * the boot flash and its programming commands (V4 makes the flash's writes chip-enable-controlled, which the SST39SF040 supports).
* **Cache and FPU:**
  * cache inhibit (CIIN) on 0x3-0x5;
  * the 68882 in coprocessor space, with its ID not decoded. A missing FPU gives the F-line exception.
* **Bus errors:** the immediate one on 0x2000_0000-0x2FFF_FFFF, and the timeout's on 0x6000_0000-0x7FFF_FFFF.
* **Interrupts:** the levels, vectors and mask bits of the IDE ports, UARTs, RTC and timers.

## Sources

* **V4:**
  * [`fpga/hdl/busctrl.v`](../fpga/hdl/busctrl.v): its header has the memory map, the register block and the device schedule.
  * [`fpga/hdl/intctrl.v`](../fpga/hdl/intctrl.v): its header has the interrupt table and the changes from rev 17.
  * [`fpga/hdl/dramctrl.v`](../fpga/hdl/dramctrl.v): the ranks.
  * [`fpga/ioctrl/IOCTRL_REV1.PLD`](../fpga/ioctrl/IOCTRL_REV1.PLD): reset, the power-off bit and the device codes.
  * [`fpga/Roscoe_FPGA_Redesign.md`](../fpga/Roscoe_FPGA_Redesign.md) Sections 2, 11 and 16.
* **V3:**
  * [`plds/BUSCTRLV2/BUSCTRL2_REV31.PLD`](../plds/BUSCTRLV2/BUSCTRL2_REV31.PLD): regions, reset stretch, bus timeout and VMEM grant.
  * [`plds/DEVMAPV2/DEVMAP2_REV24.PLD`](../plds/DEVMAPV2/DEVMAP2_REV24.PLD): device windows and wait states.
  * [`plds/INTCTRLV2/INTCTRL2_REV17.PLD`](../plds/INTCTRLV2/INTCTRL2_REV17.PLD): interrupt table and masks.
  * [TheoryOfOperations.md](TheoryOfOperations.md) Sections 5, 9, 10 and 12. These were written for V2; CS1-CS3 are in [changes.md](changes.md).
* **The IDE lanes:** the V3 and V4Final netlists, checked bit by bit on 29 Nov 2026 ([NextPCB.md](NextPCB.md) Sections 6 and 10).

## History

| Version | Date | Change |
|---|---|---|
| 1.0 | 29 Nov 2026 | First version. |
| 1.1 | 11 Dec 2026 | `busctrl.v` revision 2: RTC reads take 4 wait states and writes 5, one more each, for the DS12887's 385 ns cycle time (4.4). The version register reads 0x02 (1.4). |
