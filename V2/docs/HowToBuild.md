# Roscoe V4: how to build

**Version 0.13, 11 Dec 2026.** This guide grows one phase at a time as the first board is built. Each phase has:
* its parts, with the values in `schematic/RoscoeMainboardV4Final.net`;
* how to fit them;
* how to test the result before going on.

Tick the boxes as you go, and note anything that differs from the guide.

**Board:** RoscoeV4PCBFinal: four layers, Gerbers rebuilt 29 Nov 2026 at 7:30 PM. [NextPCB.md](NextPCB.md) describes the design.

## Rules for every phase

**LED colours.** Each LED's series resistor follows its colour, not the schematic. **Every 7-segment display's segment resistors are 1k** (Jeff, 10 Dec 2026). The schematic's LED resistors are older values: R42 and R43 are 240 ohm, for example. Each phase says which colour every LED is, and [SchematicFixes.md](SchematicFixes.md) collects the changes for the next schematic.

| LED colour | Series resistor |
|---|---|
| Red | 2k |
| Blue | 2k |
| Green | 1k |
| Yellow | 1k |

**LED polarity.** On the LED_0805 parts pin 1 is the cathode (K). Check each LED with the meter's diode test before soldering it: it glows faintly with the black lead on the cathode.

**Soldering order.** Within a phase, fit the surface-mount parts first, lowest first, then the through-hole parts. Clean off the flux before testing.

**Before every power-up,** repeat Phase 0's resistance checks for the rails. Anything that was open and now reads under about 1k needs explaining before power goes on.

## Phase 0: bare-board checks

Do this before soldering anything.

- [ ] **Look the board over** under a light and a magnifier. Look for:
  * copper slivers or bridges between pads;
  * scratches through the solder mask;
  * holes that aren't drilled or plated through;
  * damage at the edges.
- [ ] **Resistance between the supply inputs.** Measure on U64's pads (the 24-pin ATX connector isn't fitted yet). Pin 3 is GND. On the bare board every pair should read open: OL, or well over 1 megohm.

| Check | Meter on U64 pins | Expect |
|---|---|---|
| +5V to GND | 4 and 3 | open |
| +3.3V to GND | 1 and 3 | open |
| +5VSB to GND | 9 and 3 | open |
| PWR_OK to GND | 8 and 3 | open |
| PS_ON to GND | 16 and 3 | open |
| +5V to +3.3V | 4 and 1 | open |
| +5V to +5VSB | 4 and 9 | open |
| +3.3V to +5VSB | 1 and 9 | open |
| +12V (10, 11), -12V (14) and pin 20 | each to 3, 4 and 1 | open: nothing on V4 uses them |

- [ ] **The other supply rails** (not on the ATX connector) should also read open, to GND and to each other:
  * +3V3_FPGA, at the Br footprint's J13 pin 113;
  * DRAMPOWER, at J9 pin 2. J9's three pins are +5V (1), DRAMPOWER (2) and +3.3V (3), so its jumper must not be fitted yet.
- [ ] **Continuity within each rail,** to show the planes and vias connect. Each group should read under 1 ohm:
  * the +5V pins 4, 6, 21, 22 and 23;
  * the +3.3V pins 1, 2, 12 and 13;
  * the GND pins 3, 5, 7, 15, 17, 18, 19 and 24.

A reading of a few ohms between rails is a short. Tens of kilohms usually means contamination or a bad via. Find either before going on.

## Phase 1: ATX power and the power controller

This phase gives the board standby power, and lets U65 switch main power on and off with the power button. It uses only the standby supply (+5VSB) and the switched +5V and +3.3V.

### 1.1 Parts

| RefDes | Part | Schematic value | Fit | Footprint | Notes |
|---|---|---|---|---|---|
| U64 | 24-pin ATX power connector | - | as on V3 | ATXPOWER | +3.3V on pins 1, 2, 12, 13; +5V on 4, 6, 21, 22, 23; GND on 3, 5, 7, 15, 17, 18, 19, 24; PWR_OK on 8; +5VSB on 9; PS_ON on 16. Pins 10, 11, 14 and 20 are unused. |
| U65 | ATtiny24A, the power controller | - | ATtiny24A | SOIC-14 | Runs from +5VSB. Firmware: `firmware/PowerControlModule`. Pin 1 is VCC. |
| U66 | Tactile switch | RESET | 6 mm | TE 1825910 series | Reset button |
| U67 | Tactile switch | POWER | 6 mm | TE 1825910 series | Power button |
| J17 | 1x2 header | RESET | | HDR-1x2 | Front-panel reset button: pin 1 the button line, pin 2 GND |
| J18 | 1x2 header | POWER | | HDR-1x2 | Front-panel power button: pin 1 the button line, pin 2 GND |
| J19 | 2x3 header | | | HDR-2x3 | U65's ISP programming header (standard AVR 6-pin): 1 MISO, 2 +5VSB, 3 SCK, 4 MOSI, 5 RESET, 6 GND |
| J25 | 1x2 header and shunt | RSTOUT | | HDR-1x2 | HOLD RESET: pin 1 GND, pin 2 PWR_RESET_SINK |
| R41 | Resistor | 10k | 10k | 0805 | U65's reset pull-up, to +5VSB |
| R42 | Resistor | 240 | **1k** | 0805 | D4's resistor (yellow) |
| R43 | Resistor | 240 | **1k** | 0805 | D5's resistor (green) |
| R46 | Resistor | 10k | 10k | 0805 | Pull-down on POWER_CONTROL_OUT (U65 pin 5) |
| R152 | Resistor | 10k | 10k | 0805 | Reset-button pull-up, to +5VSB |
| R153 | Resistor | 10k | 10k | 0805 | Power-button pull-up, to +5VSB |
| D4 | LED | ATX_PWR | **yellow** | 0805 | Lit whenever the ATX supply's +5VSB is on: anode on +5VSB, through R42 to GND |
| D5 | LED | MAIN_PWR | **green** | 0805 | Lit while main +5V is on: from +5V through R43 |
| C21 | Capacitor | 1 uF | **leave out** | 1206 | **Don't fit it.** It sits between +5VSB, U65's supply, and the reset button's line. Each press connects it, uncharged, across U65's supply, which drops far enough to reset U65, and main power goes off (found in Phase 3). R152 and U65's own 150 ms debounce are enough without it. [SchematicFixes.md](SchematicFixes.md) 4 has the fix for the next board. |
| C66 | Capacitor | 0.1 uF | 0.1 uF | 0805 | U65's decoupling, on +5VSB |
| C68 | Capacitor | 100 uF | 100 uF, 10 V or more | 1206 | +5V bulk. Ceramic, so no polarity; see the voltage-rating note in [PCBtodo.md](PCBtodo.md). |
| C86, C88 | Capacitor | 0.1 uF | 0.1 uF | 0805 | +5V decoupling (SUPPORT sheet) |

### 1.2 Fitting

- [ ] **U65:** line its pin 1 up with the silkscreen's pin-1 mark. Solder two opposite corners, check the alignment, then the rest. Look for bridges between pins.
- [ ] **The 0805 resistors:** R41, R46, R152 and R153 at 10k. **R42 and R43 at 1k**, not the schematic's 240.
- [ ] **The 0805 capacitors:** C66, C86 and C88.
- [ ] **The 1206 capacitor:** C68 (100 uF). **Leave C21 out** (1.1): fitted, it makes the reset button turn main power off.
- [ ] **The LEDs:** D4 **yellow** and D5 **green**. Check each one's cathode with the diode test first.
- [ ] **The headers:** J17, J18 and J25 (1x2), and J19 (2x3).
- [ ] **The switches:** U66 (RESET) and U67 (POWER).
- [ ] **U64, the ATX connector, last.** It carries most of the board's current, so use a hot iron and fill every hole.
- [ ] **Clean off the flux and look the work over,** above all U65's pins.
- [ ] **Fit J25's shunt.** It holds the system in reset. That makes no difference yet, but leave it on until IOCTRL is programmed in a later phase (NextPCB 4.6). U65 never drives that pin high, so the shunt can't fight it.
- [ ] **Repeat Phase 0's rail checks.** +5V, +3.3V and +5VSB should still read high to GND: more than a few kilohms, rising as the capacitors charge. +3.3V has nothing on it yet and should read open.

### 1.3 Test with a blank ATtiny

- [ ] Plug the ATX supply's 24-pin lead into U64, and switch the supply on.
- [ ] **D4 (yellow) lights.** That's +5VSB.
- [ ] **+5VSB measures about 5.0 V** at J19 pin 2, with pin 6 as GND.
- [ ] **Main power is off:** +5V and +3.3V read 0 V, at U64 pins 4 and 1 or at J9 pins 1 and 3. D5 is off.
- [ ] **Pressing the power button does nothing.** U65 is blank, so its pins float, and the supply's own pull-up keeps PS_ON off.

### 1.4 Program the ATtiny (U65)

- [ ] **The firmware is the one V3 runs.** One quirk to know about: line 150 of `firmware/PowerControlModule/main.c` reads

  ```c
  #define PWR_OK()			((PWR_OK_PIN & (1 << PWR_OK_PIN)) ? true : false)
  ```

  It shifts by `PWR_OK_PIN`, the whole PINA register, where `PWR_OK_BIT` (bit 7) was meant. It still works, by luck. XC8 compiles the test as `(PINA >> PINA) & 1`, with a shift loop (`dec`, `brpl`) that treats the count as a signed byte:
  * **With PWR_OK high,** PINA is 0x81 or more, so the loop never runs. The test then reads bit 0 of PINA: PA0, the power button's input, which sits high until the button is pressed.
  * **With PWR_OK low,** the shift clears the value, so it reads false, which is correct.

  So it reads "PWR_OK high and the power button released". The one effect: hold the power button for more than about 2 s when switching on, and U65 gives up waiting for PWR_OK and turns main power off again. Changing `PWR_OK_PIN` to `PWR_OK_BIT` in the shift makes it test bit 7 properly; it's optional.
- [ ] **Build** `Power Control Module.cproj` (ATtiny24A, XC8) in Microchip Studio.
- [ ] **Power the board** from the ATX supply with main power off. U65 runs from +5VSB, so the programmer must not supply power to the target.
- [ ] **Connect the ISP cable to J19,** its pin 1 (MISO) to J19 pin 1.
- [ ] **Set the ISP clock to 125 kHz or less.** A new ATtiny runs at 1 MHz (8 MHz divided by 8) until the firmware sets its own clock, and the ISP clock must stay under a quarter of that.
- [ ] **Read the device signature:** 0x1E910B for the ATtiny24A. Leave the fuses at their factory settings.
- [ ] **Program and verify the flash,** then unplug the ISP cable.

### 1.5 Test the power button

- [ ] **Press the power button** (U67, or a button on J18). Main power comes on:
  * **D5 (green) lights and stays lit;**
  * +5V reads about 5.0 V, and +3.3V about 3.3 V, at J9 pins 1 and 3;
  * PWR_OK reads about 5 V at U64 pin 8.
- [ ] **Press it again.** Main power goes off, and so does D5.
- [ ] **Hold the button for 4 s with main power on.** It turns off as well; this is the forced power-off.
- [ ] **Press the reset button** (U66, or a button on J17) with main power on. **Main power stays on,** and D5 stays lit. If it goes off, C21 is fitted (1.1).
- [ ] **Optional, the reset line.** Take J25's shunt off and watch J25 pin 2 with main power on:
  * it reads about 5 V (U65's own pull-up);
  * 0 V while U66 is held, from about 0.15 s after the press (U65 debounces the button for 150 ms);
  * 5 V again about 0.3 s after it's released: 150 ms of debounce, then a 150 ms reset pulse.

  Put the shunt back afterwards.
- [ ] **Optional, power-state memory.** U65 stores the power state in its EEPROM.
  * Switch the supply off at its own switch while main power is on, then back on: the board turns itself back on. That's expected.
  * Turn it off with the button, and it stays off the next time too.

### 1.6 If something's wrong

| Symptom | Likely cause | Check |
|---|---|---|
| D4 stays off with the supply on | D4 the wrong way round; R42 missing; no +5VSB from the supply or at U64 pin 9 | +5VSB at J19 pin 2; diode-test D4 |
| D4 or D5 too bright or too dim | the wrong resistor for the LED's colour | the rules at the top |
| The programmer can't read the signature (0x000000 or 0xFFFFFF) | no +5VSB; the ISP cable on backwards; the ISP clock too fast; U65 turned round or badly soldered; R41 missing | +5VSB at J19 pin 2; J19 pin 5 at about 5 V; slow the ISP clock |
| The power button does nothing after programming | U67, J18 or R153; U65 not running | U65 pin 13: about 5 V released, 0 V pressed |
| Main power comes on for about 2 s, then goes off | U65 never saw PWR_OK. Either the power button was held down too long (1.4), or the supply needs a load on +5V before it raises PWR_OK (some older ones do), or PWR_OK isn't reaching U65 pin 6. | U64 pin 8 and U65 pin 6 during those 2 s |
| Main power is on, but D5 stays off | D5 the wrong way round, or R43 missing | +5V at J9 pin 1; diode-test D5 |
| The board turns on by itself when the supply is switched on | Expected, if it was on when the supply was switched off (1.5) | turn it off with the button |
| Pressing reset turns main power off | C21 fitted: each press pulls U65's supply down far enough to reset it (1.1) | take C21 off |

U65's power-LED output (pin 11) isn't connected on V4. So its power-up and fault blink patterns can't be seen; the table above is the way in.

## Phase 2: the 7-segment displays and status LEDs

The POST display: two yellow 7-segment digits and eight status LEDs, each driven by a 74HCT273 latch.

| Display | Latch | Address | Clock (from IOCTRL) |
|---|---|---|---|
| DS1, digit A | U9 | 0x3000_0600 | nSEVENSEGA_WR |
| DS2, digit B | U10 | 0x3000_0700 | nSEVENSEGB_WR |
| D3, D6-D12, the status LEDs | U7 | 0x3000_0800 | nSTATUSLED_WR |

How the latches work:
* **Data:** each latch takes its byte from CPU_D24-D31, and **a 0 bit lights** its LED or segment.
* **Reset:** reset (nSYS_RESET on each latch's /MR) clears all three, which lights everything: a free lamp test.
* **Until later phases:** the clocks come from IOCTRL and the data from the CPU, so both float until then.

### 2.1 Parts

| RefDes | Part | Schematic value | Fit | Footprint | Notes |
|---|---|---|---|---|---|
| U7 | 74HCT273D | | 74HCT273D | SOIC-20 | Status-LED latch |
| U9 | 74HCT273D | | 74HCT273D | SOIC-20 | Digit A latch |
| U10 | 74HCT273D | | 74HCT273D | SOIC-20 | Digit B latch |
| DS1, DS2 | Lite-On LTS-4801, yellow, common anode | Yellow7Seg | | LITEON_LSHD-A1010 | Pins 3 and 8 (the anodes) on +5V |
| R13, R14, R15, R23-R27 | Resistor | 240 | **1k** | 0805 | DS1's segments (yellow), from U9 |
| R28-R35 | Resistor | 240 | **1k** | 0805 | DS2's segments (yellow), from U10 |
| R36, R37 | Resistor | 240 | **2k** | 0805 | D3 and D6 (blue) |
| R38, R39 | Resistor | 240 | **1k** | 0805 | D7 and D8 (green) |
| R40, R53 | Resistor | 240 | **1k** | 0805 | D9 and D10 (yellow) |
| R54, R55 | Resistor | 240 | **2k** | 0805 | D11 and D12 (red) |
| D3, D6 | LED | | **blue** | 0805 | Status bits 0 and 1 |
| D7, D8 | LED | | **green** | 0805 | Status bits 2 and 3 |
| D9, D10 | LED | | **yellow** | 0805 | Status bits 4 and 5 |
| D11, D12 | LED | | **red** | 0805 | Status bits 6 and 7 |
| C18, C19 | Capacitor | 1 uF | 1 uF | 0805 | +5V decoupling (POST sheet) |
| C85 | Capacitor | 0.1 uF | 0.1 uF | 0805 | +5V decoupling (SUPPORT sheet) |
| R47 | Resistor | 10K | 10k | 0805 | **Optional now, for the lamp test:** nSYS_RESET's pull-up to +5V. Phase 3 needs it anyway. |
| D15 | BAT54,215 | | BAT54 | SOT-23 | **Optional now, for the lamp test:** the reset diode. Pin 1 (anode) on nSYS_RESET, pin 3 (cathode) on PWR_RESET_SINK (NextPCB 4.6). Needed later anyway. |

**Which bit drives what.** Bit n of each latch's byte is its Qn output (bit 0 is CPU_D24):

| Bit | Status LED (U7) | Digit segment (U9, U10) | Segment resistor (DS1, DS2) | Display pin |
|---|---|---|---|---|
| 0 | D3 (R36) | A | R13, R28 | 10 |
| 1 | D6 (R37) | B | R14, R29 | 9 |
| 2 | D7 (R38) | C | R15, R30 | 7 |
| 3 | D8 (R39) | D | R23, R31 | 5 |
| 4 | D9 (R40) | E | R24, R32 | 4 |
| 5 | D10 (R53) | F | R25, R33 | 2 |
| 6 | D11 (R54) | G | R26, R34 | 1 |
| 7 | D12 (R55) | DP | R27, R35 | 6 |

**Why 1k and 2k, not the schematic's 240.** The 74HCT273 allows at most 50 mA through its VCC or GND pin (TI SN74HCT273 data sheet, absolute maximum ratings). Every reset lights every output:
* **At 240 ohm:** a yellow digit draws about 10 mA a segment, so about 85 mA through its latch for "8.".
* **At 1k:** about 3 mA a segment, so about 23 mA.

### 2.2 Fitting

- [ ] **U7, U9 and U10:** pin 1 to the silkscreen mark. Look for bridges between pins.
- [ ] **The segment resistors, all 1k:** R13, R14, R15, R23-R27 for DS1, and R28-R35 for DS2.
- [ ] **The status-LED resistors, by colour:**
  * **2k:** R36 and R37 (blue), and R54 and R55 (red).
  * **1k:** R38 and R39 (green), and R40 and R53 (yellow).
- [ ] **The capacitors:** C18 and C19 (1 uF), and C85 (0.1 uF).
- [ ] **The LEDs,** after a diode test of each:
  * D3 and D6 **blue**;
  * D7 and D8 **green**;
  * D9 and D10 **yellow**;
  * D11 and D12 **red**.
- [ ] **Optional, for the lamp test:** R47 (10k), and D15 (BAT54) with pin 1 on nSYS_RESET.
- [ ] **Leave the parts around D15 for later.** D15 is on the back, beside J11, IOCTRL's JTAG header. Apart from R47, its two nets carry no resistor or capacitor. Its neighbours:
  * **With IOCTRL (U11):**
    * its four 0.1 uF, C28, C29, C30 and C44, under it on the back;
    * the required pull-ups R1, R20, R21 and R22 (10k to +5V) and pull-down R146 (10k) (NextPCB 4.7). Fit them with U11, or earlier if a buffer on their nets goes in first;
    * J11 with R56 and R57 on the front, and J14 (optional).
  * **R9 (optional):** a second 10k pull-down on POWER_CONTROL_OUT. R46, from Phase 1, already holds that line low. U65's firmware enables no pull-up on that pin.
  * **With IDE2:** C7 (beside U42), R161 (22 ohm, IDE2_CS1), and D16 with R162 (IDE2's activity LED).
- [ ] **DS1 and DS2 last.** Orient them by the silkscreen's decimal point, as on V3.
- [ ] **Clean off the flux, look the work over, and repeat Phase 0's rail checks.**

### 2.3 Lamp test

The latches' clock and data inputs float until IOCTRL and the CPU side are fitted. So the only test now is the clear: with /MR low, every output is low and everything lights. Writing the latches comes with a later phase.

- [ ] **With R47 and D15 fitted, and J25's shunt on,** turn main power on. Then:
  * all eight status LEDs light;
  * every segment of both digits lights, decimal points included.

  Without R47 and D15, clip U7, U9 and U10 pin 1 to GND with main power on instead.
- [ ] **Check the colours:**
  * D3 and D6 blue; D7 and D8 green; D9 and D10 yellow; D11 and D12 red;
  * both digits yellow.

  The brightness should look roughly even across the colours.
- [ ] **Optional, with R47 and D15 fitted.** Take J25's shunt off.
  * **Press the reset button:** everything lights while it's held. U65 pulls PWR_RESET_SINK low, and D15 pulls the latches' /MR with it.
  * **Released:** the display shows whatever the floating inputs give, which is normal at this stage.

  Put the shunt back.
- [ ] **Leave J25's shunt on between tests.** It holds the latches cleared while their inputs float.

### 2.4 If something's wrong

| Symptom | Likely cause | Check |
|---|---|---|
| One segment or LED stays dark | It's the wrong way round or not soldered; its resistor; the latch's output pin | diode-test it; check both ends of its resistor |
| A whole digit stays dark | the display's anode pins (3, 8) not soldered, or the display turned round | +5V on pins 3 and 8 |
| All of one latch's outputs stay dark | that latch's /MR isn't low, or its supply | pin 1 at about 0.3 V with J25 on; pin 20 at 5 V, pin 10 at 0 V |
| Nothing lights | /MR isn't low: J25's shunt off, or D15 missing or the wrong way round. (R47 isn't needed while J25 holds reset.) | U7 pin 1 |
| One colour much brighter or dimmer | the wrong resistor for its colour | the table in 2.1 |
| Random patterns with J25's shunt off | expected: the latch inputs float until later phases | - |

## Phase 3: the FPGA module and its translators

This phase fits the Alchitry Br Wide with the Au on it, and every part between the FPGA and the rest of the board:
* **the input translators,** which bring the 5 V CPU signals down to 3.3 V for the FPGA;
* **the output drivers,** which take the FPGA's 3.3 V strobes to the CPU, the memory selects and the DRAM;
* **the data transceiver** for D24-D31;
* **the series resistors and pull-up arrays;**
* **the 16 MHz clock** that the CPU and the FPGA run on, the reset and halt LEDs, and R47 and D15, reset's pull-up and diode. The LEDs are driven by U1, the clock's inverter.

NextPCB 4 describes them pin by pin (NextPCB calls them U_IN1-U_IN6, U_CLK, U_DATA, U_CPU, U_DRAM1-U_DRAM3 and U_MEM1-U_MEM2; [PCBnetmap.md](PCBnetmap.md) maps the names).

**Supplies.**
* **+5V:** the Au takes its power from +5V, on Br pin 119 (VCC_RAW).
* **+3V3_FPGA:** the Au's own regulator makes it, on Br pin 113. It powers the FPGA-side translators and the pull-up arrays, so they're off whenever the FPGA is.
* **3V3_ATX:** U59-U61.
* **+5V:** U62, U63, U1 and Y1.

### 3.1 Parts

| RefDes | Part | Schematic value | Fit | Footprint | Notes |
|---|---|---|---|---|---|
| J13 | Female 0.1" sockets for the Br: four 2x14, two 2x6 | | 8.5 mm tall | Roscoe_BrWide_V2 | NextPCB 3 |
| J13 | Alchitry Br Wide V2, with the Au V2 on it | | the header kit's pins on the Br | | Mounted upside-down (3.4) |
| U12, U14, U15 | 74LVC541AD | | 74LVC541AD | SOIC-20 | CPU_A8-A31 into the FPGA |
| U16 | 74LVC541AD | | 74LVC541AD | SOIC-20 | A0, A1, SIZ0, SIZ1, FC0-FC2 and R/W into the FPGA |
| U17 | 74LVC541AD | | 74LVC541AD | SOIC-20 | AS, CBREQ, nSYS_RESET, nEXP_ACK, A2, A3, IORDY and POWER_CONTROL_OUT into the FPGA |
| U43 | 74LVC541AD | | 74LVC541AD | SOIC-20 | The eight interrupt lines into the FPGA |
| U58 | 74LVC244AD | | 74LVC244AD | SOIC-20 | To the CPU: DSACK0/1 (driven while nDSACK_OE is low), BERR, CBACK, CIIN and STERM |
| U59 | 74LVC541AD | | 74LVC541AD | SOIC-20 | RAS0-RAS7, on 3V3_ATX |
| U60 | 74LVC541AD | | 74LVC541AD | SOIC-20 | CAS0-CAS3, DRAM_MUX and nDRAM_BUF_OE, on 3V3_ATX |
| U61 | 74LVC541AD | | 74LVC541AD | SOIC-20 | WE_A and WE_B, on 3V3_ATX |
| U62 | 74AHCT541D | | 74AHCT541D | SOIC-20 | The SRAM bank and byte selects, on +5V |
| U63 | 74AHCT541D | | 74AHCT541D | SOIC-20 | The flash select, SRAM_BA2/BA3, IPL0-IPL2 and the two card selects, on +5V |
| U45 (bottom) | 74LVC245AD | | 74LVC245AD | SOIC-20 | D24-D31 both ways: DIR is R/W, /OE comes from the FPGA |
| R3, R7, R16, R17, R71-R105 | Resistor | 33 | 33 | 0805 | Between U12, U14-U17 and the FPGA |
| R106 | Resistor | 1K | 1k | 0805 | POWER_CONTROL_OUT, from U17 to the FPGA |
| R107-R114 | Resistor | 100 | 100, or **120** | 0805 | The interrupts, from U43 to the FPGA. These Br pins also drive the Au's LEDs, through 330 ohm to GND. The resistor limits the current if a bitstream drives those pins against U43 (NextPCB 4.1). Without 100, fit 120 rather than 75: a high still reaches the FPGA at about 2.8 V, against the 2.0 V it needs. |
| R115-R122 (bottom) | Resistor | 33 | 33 | 0805 | D24-D31, between U45 and the FPGA |
| R137-R141 (bottom) | YC358TJK-0710KL, 10K x8 bussed | 10K | 10K array | 10-pin array | Pull-ups to +3V3_FPGA on the FPGA's active-low outputs. They hold every strobe off while the FPGA is blank. |
| R142 (bottom) | YC358TJK-0710KL | 10K | 10K array | 10-pin array | Pull-downs on DEV_CODE0-3 |
| R143 (bottom) | Resistor | 100K | 100k | 0805 | FPGA_DONE to GND |
| C77-C80, C113-C115 (bottom) | Capacitor | 0.1 uF | 0.1 uF | 0805 | +3V3_FPGA |
| C82 (bottom) | Capacitor | 10 uF | 10 uF | 1206 | +3V3_FPGA bulk |
| C11, C36, C40 (bottom) | Capacitor | 0.1 uF | 0.1 uF | 0805 | +5V |
| C111 (bottom) | Capacitor | 0.1 uF | 0.1 uF | 0805 | +3V3_FPGA, under U58 |
| C58, C73, C74 (bottom) | Capacitor | 0.1 uF | 0.1 uF | 0805 | 3V3_ATX: C58 under U60, C73 under U59, C74 under U61 |
| J8 | 1x2 header and shunt | FPGA_PGB | | HDR-1x2 | PROGRAM_B: pin 1 GND, pin 2 Br pin 122. With the shunt on, the FPGA stays blank. |
| **The clock** | | | | | |
| Y1 | 16 MHz oscillator, 5 V, half-size can | 16MHz | | 4 pins of a DIP-8 | Pin 4 GND, pin 5 out, pin 8 +5V; pin 1 unconnected |
| U1 | SN74AC04D | | SN74AC04D | SOIC-14 | Gate 4 buffers Y1 into CPU_CLK, and gate 2 into the slots' clock. Gates 5 and 6 drive D1 and D2. |
| C4, C5 (bottom) | Capacitor | 0.1 uF | 0.1 uF | 0805 | +5V: C4 beside U1, C5 under Y1 |
| R150 | Resistor | 22 | 22 | 0805 | CPU_CLK's series resistor |
| R151 (bottom) | Resistor | 22 | 22 | 0805 | EBUS_CPU_CLK's series resistor: the slots' clock, to pin B27 of U46-U48 |
| U44 | 74LVC1G34GV | | 74LVC1G34GV | SOT-23-5 | CPU_CLK into the FPGA, on +3V3_FPGA. The design's only clock. It has no 0.1 uF of its own (3.2). |
| R2 | Resistor | 33 | 33 | 0805 | From U44 to the FPGA's clock pin (Br pin 22) |
| **Reset and halt** | | | | | |
| D1 | LED | RESET | **red** | 0805 | Lights while reset is held (nSYS_RESET low) |
| R5 | Resistor | 240 | **2k** | 0805 | D1's resistor (red) |
| D2 | LED | HALT | **yellow** | 0805 | Lights while the CPU is halted (nCPU_HALT low) |
| R6 | Resistor | 240 | **1k** | 0805 | D2's resistor (yellow) |
| R8 (bottom) | Resistor | 10K | 10k | 0805 | nCPU_HALT's pull-up to +5V, by the CPU socket. Without it, U1 pin 13 floats: D2 can glow or flicker, and a floating gate can put noise on U1's clock outputs. |
| R47 | Resistor | 10K | 10k | 0805 | nSYS_RESET's pull-up to +5V (CPU sheet). Until IOCTRL is fitted, nothing else pulls reset high: without R47, reset never releases and D1 stays lit, even with J25's shunt off. Phase 2 lists it as optional; fit it now if it isn't in. |
| D15 (bottom) | BAT54,215 | | BAT54 | SOT-23 | The reset diode, beside J11: pin 1 (anode) on nSYS_RESET, pin 3 (cathode) on PWR_RESET_SINK. J25 and the reset button hold reset through it (3.3). Phase 2 lists it as optional; fit it now if it isn't in. |

### 3.2 Fitting

- [ ] **Check each SOIC-20's marking before soldering it.** Four kinds share the footprint, and each has its own places:
  * 74LVC541A: U12, U14, U15, U16, U17, U43, U59, U60 and U61;
  * 74AHCT541: U62 and U63, the two on +5V;
  * 74LVC244A: U58;
  * 74LVC245A: U45, on the bottom.
- [ ] **The ICs:** pin 1 to the silkscreen mark, two opposite corners first, then the rest. Look for bridges now: the translators under the Br are hard to reach once it's on.
- [ ] **The resistors:**
  * 33 ohm: R2, R3, R7, R16, R17 and R71-R105, and R115-R122 on the bottom;
  * 100 ohm, or 120 (rather than 75): R107-R114;
  * 22 ohm: R150, and R151 on the bottom;
  * 1k: R106, and R6 for D2 (yellow);
  * 2k: R5 for D1 (red);
  * 10k: R8, on the bottom, and R47, reset's pull-up, if it isn't in from Phase 2;
  * 100k: R143.
- [ ] **The arrays R137-R142** (bottom), pin 1 to the mark. They're all the same part: R137-R141 are wired as pull-ups and R142 as pull-downs.
- [ ] **The capacitors:**
  * +3V3_FPGA: C77-C80, C111 and C113-C115 (0.1 uF), and C82 (10 uF);
  * +5V: C11, C36 and C40, and C4 and C5 (U1 and Y1);
  * 3V3_ATX: C58, C73 and C74 (U60, U59 and U61).
- [ ] **U44 has no 0.1 uF of its own.** Every other IC in this phase has one. +3V3_FPGA has eight for its nine ICs, and U44 is the one left out (C111 is U58's). U44 feeds the FPGA's only clock, so tack a 0.1 uF from its pin 5 (+3V3_FPGA) to pin 3 (GND). Pin 3 is at the diagonally opposite corner, so lay the capacitor across the top of the package, or use a short wire.
- [ ] **The LEDs,** after a diode test of each: D1 **red** (reset) and D2 **yellow** (halt).
  * **Go by D1 and D2, not the words beside them.** The silkscreen prints RESET beside D2 and HALT beside D1, the wrong way round.
  * **The copper:** U1 pin 10 (reset) drives R5 and D1, and pin 12 (halt) drives R6 and D2.
  * **Polarity:** each LED's cathode (pin 1) is the pad nearest the words, by the bar.
- [ ] **D15** (bottom, beside J11), if it isn't in from Phase 2: pin 1 (anode) on nSYS_RESET.
- [ ] **Y1:** pin 1, the can's sharp corner or dot, to the mark. Turned round, it gets +5V on its ground pin.
- [ ] **J8.**
- [ ] **The Br's pins:** push the header kit's pins into the Br from its silkscreen side, and solder them on the other side. They then stand out of the silkscreen side, which faces Roscoe (NextPCB 3).
- [ ] **Clean off the flux, look the work over, and repeat Phase 0's rail checks.** Also check +3V3_FPGA, at C82:
  * to GND: high, kilohms or more, rising as C82 charges;
  * to +5V and to 3V3_ATX: open.

### 3.3 Power-up without the FPGA

The Br and Au stay off the board for this step. +3V3_FPGA is then unpowered, so the pull-up arrays have no supply. U59-U63 see 0 V on their inputs and drive every memory select, RAS, CAS and WE low. That's harmless with no memory fitted (NextPCB 4.7).

- [ ] **J25's shunt on.** Turn main power on.
- [ ] **Nothing gets warm.** +5V and 3V3_ATX still read 5.0 V and 3.3 V; +3V3_FPGA reads near 0 V.
- [ ] **The Au's supply, before the Au goes in.** With the meter's black lead on J13 pin 1 (GND), J13 pin 119, the hole beside pin 113, reads the same as +5V at J9 pin 1: about 5.0 V, and between 4.75 and 5.25 V. That's VCC_RAW, which everything on the Au runs from.
- [ ] **Optional: no supply on any other J13 hole.** With the black lead still on GND, every other hole reads near 0 V. The FPGA's pins aren't 5 V tolerant, so a steady 5 V on one (or 3.3 V, from a bridge to 3V3_ATX) is a fault to find before the Au goes in.
- [ ] **The clock:** a 16 MHz, 0-5 V square wave at U8, the CPU_CLK test point, and at R151, the slots' clock. The FPGA's copy, through U44 and R2, needs +3V3_FPGA, so 3.4 checks it.
- [ ] **The memory drivers are powered:** U62 pins 11-18 and U59 pins 11-18 read near 0 V.
- [ ] **D1 (red) lights,** because J25 holds reset. **D2 (yellow) stays dark,** because R8 holds HALT high.

  If the yellow one lights instead, the LEDs went in by the swapped printed words (3.2). Swap D1 and D2, and R5 and R6 with them.
- [ ] **Release reset: take J25's shunt off.** D1 goes out. U65 let go of reset when the supply's PWR_OK came up, so R47 now pulls nSYS_RESET up: about 5 V at U1 pin 11.
- [ ] **The reset button lights D1.** Press and hold it (U66, or a button on J17):
  * D1 lights about 0.15 s after the press (U65 debounces the button), and stays lit while it's held;
  * all eight status LEDs and every segment light too, because reset clears their latches;
  * D1 goes out about 0.3 s after release: 150 ms of debounce, then a 150 ms reset pulse. The displays then show whatever their floating inputs give (Phase 2);
  * **main power stays on,** and D5 stays lit. If it goes off, C21 is fitted (Phase 1).
- [ ] **Power-up reset, with J25 still off.** Turn main power off, then on: D1 lights while the supply starts, then goes out once the supply's PWR_OK is up.
- [ ] **J25's shunt back on.** Main power off.

### 3.4 Fit the FPGA module, held blank

J8's shunt holds PROGRAM_B low, so the FPGA stays blank whatever its flash holds. Its pins then float (the Au ties PUDC_B high), and the pull-ups hold every strobe off (NextPCB 4.7).

- [ ] **With the ATX supply switched off,** plug the Au onto the Br's DF40 connectors, then the Br into Roscoe's sockets, silkscreen side down.
  * Seen from above Roscoe, Bank A and the small control field are on the left, with the control field at the top.
  * Put standoffs in the four mounting holes (NextPCB 3).
- [ ] **Leave the Au's Qwiic connector unplugged.** It shares two Br pins, one of them A15 (NextPCB 3).
- [ ] **No USB cable on the Au** (3.7).
- [ ] **J8's and J25's shunts on.** Switch the supply on, and turn main power on.
- [ ] **The Au's two-colour LED lights red.** It follows DONE: red until the FPGA has loaded, then green (Au schematic, sheet 6).
- [ ] **+3V3_FPGA reads 3.3 V** at C82, and at pin 20 of U12, U14-U17, U43, U45 and U58, and pin 5 of U44.
  * +5V and 3V3_ATX are unchanged.
  * Nothing gets warm, the Au included.
- [ ] **+5V at the Au, under its load:** J13 pin 119 reads within about 0.1 V of +5V at J9 pin 1. Measure it on the Br's solder joint at that hole, from above, or on the socket's pin under Roscoe. A bigger drop is a poor contact between the socket and the Br's pin.
- [ ] **FPGA_DONE reads near 0 V** at R143.
- [ ] **Every strobe is held off:**
  * 5 V on U62 pins 11-18, and on U63 pins 11-14, 16 and 18;
  * 3.3 V on U59 pins 11-18, U60 pins 11 and 15-18, U61 pins 17 and 18, and U58 pins 3, 5, 7 and 9;
  * near 0 V on R142 pins 6-9 (DEV_CODE0-3).

  Three lines have no pull-up and float until the FPGA loads: U60 pin 13 (DRAM_MUX), and U63 pins 15 and 17 (SRAM_BA2 and SRAM_BA3). U58 pins 16 and 18 (DSACK) are switched off.
- [ ] **The clock reaches the FPGA,** at R2 pin 1, its FPGA end, or at U44 pin 4:
  * a 16 MHz square wave from 0 to about 3.3 V; a scope or counter reads 16.00 MHz;
  * high and low about equal, near 31 ns each (the timing allows 45 to 55 %);
  * clean edges, without big overshoot or ringing.
- [ ] **Main power off.**

### 3.5 Load the Roscoe bitstream

- [ ] **The bitstream is `fpga/bitstream/roscoe_top_2026-12-11.bin`,** built on 11 Dec 2026 from `fpga/hdl`. The .txt beside it lists the files it was built from and the checks it passed. Its version register (0x3000_0203) reads 0x02.
  * It replaces the build of 10 Dec (version 0x01), whose RTC cycles were a clock too short for the DS12887. If the Au already holds that one, write this one over it.
  * It's built for 64 and 128 MB SIMMs (`RANK_64MB` = 1), so J3 goes on 1-2 once DRAM is fitted. A 16 or 32 MB SIMM needs J3 on 2-3 and a build with `RANK_64MB` = 0 (NextPCB 5).
  * Not in it yet: the SRAM's synchronous cycles and bursts, and the new PTC (NextPCB 10). This phase doesn't need them.
  * **To rebuild it after an HDL change,** run `fpga/hdl/check-hdl.ps1` until it prints PASS. It leaves the routed design in `%TEMP%\roscoe-check-hdl\impl\routed.dcp`. In Vivado's Tcl console, `open_checkpoint` that file and run `write_bitstream -force -bin_file roscoe_top.bit`, which writes the .bin too.
  * `roscoe_busctrl_au.xdc` sets the Au's configuration: Master SPI x4 from its flash, CFGBVS, 3.3 V, compressed.
- [ ] **Write it into the Au's flash on the bench:** the Au alone, off the Br, on its USB cable. Use Alchitry's loader, and write the flash, not just the FPGA, which forgets at power-off.

  Do this off the board the first time (NextPCB 9). The flash's present contents load as soon as J8's shunt comes off, and they may drive pins that the translators drive.
- [ ] **Check that it loads from the flash:** unplug the USB cable and plug it back in. The Au's LED turns green within a second or two. If the flash didn't take, it stays red.
- [ ] **Put the Au back on the Br,** with the ATX supply off.

### 3.6 Let the FPGA run

- [ ] **J8's shunt off, J25's on.** Turn main power on.
- [ ] **The Au's LED turns green** within a second or two, and FPGA_DONE reads about 3.2 V at R143.
- [ ] **The DRAM refresh runs,** even while reset is held: `dramctrl.v` keeps refreshing through resets. On a scope, triggered on a CAS line:
  * every 15.6 us (249 clocks), all four CAS lines (U60 pins 15-18) go low for two clocks, 125 ns;
  * a clock after CAS falls, all eight RAS lines (U59 pins 11-18) go low for two clocks;
  * WE (U61 pins 17 and 18) and nDRAM_BUF_OE (U60 pin 11) stay high, and DRAM_MUX (U60 pin 13) stays low.

  That shows the FPGA has loaded and has its clock, and that U59 and U60 drive.
- [ ] **Everything else holds still** while reset is held. The memory selects (U62 pins 11-18, U63 pin 18) and IPL0-IPL2 (U63 pins 12-14) stay high.
- [ ] **Keep J25's shunt on** for the rest of this phase. With no CPU yet, AS and the address lines float. Released from reset, the FPGA would answer bus cycles that aren't there.
- [ ] **Main power off** before taking the Au off or plugging anything into it.

The input translators (U12, U14-U17, U43) and U45 can't be tested until the CPU is in. Their 5 V inputs float until then, so the FPGA's inputs wander; it ignores them while reset is held.

### 3.7 The Au's USB cable

The Au's USB-C feeds the Au's VCC through an ideal diode: IC1, a TI LM73100, on its power sheet (Au schematic, sheet 5). Br pin 119 joins that VCC to Roscoe's +5V. So, with the Au on Roscoe:
* **Main power off:** a USB cable powers Roscoe's whole +5V rail from the PC. D5 and the lamp test light, and as later phases add parts, the PC port's current limit will trip.
* **Main power on:** the PC's port shares the +5V load whenever its voltage is higher than the ATX supply's.
* **Never the other way:** the LM73100 blocks reverse current, so Roscoe's +5V can't reach the PC (TI data sheet SNOSDC0A).

So load the flash on the bench the first time (3.5). To reprogram the Au on the board later:
* turn main power on before plugging the cable in, and unplug it before turning main power off;
* while the cable is in, the power button can't take +5V down: D5 stays lit;
* a powered USB hub between the PC and the Au keeps the load off the PC's own port.

### 3.8 If something's wrong

| Symptom | Likely cause | Check |
|---|---|---|
| No clock at U8 (3.3) | Y1 turned round or not soldered; U1; R150 | +5V at Y1 pin 8; 16 MHz at Y1 pin 5, then at U1 pin 8 |
| D1 dark with J25 on | D15 missing or turned round; D1 the wrong way round; R5; U1 | D15 pin 1 about 0.3 V; U1 pin 11 near 0 V and pin 10 near 5 V |
| D2 glows or flickers | R8 missing or not soldered: HALT floats | U1 pin 13 at 5 V |
| The yellow LED lights with J25 on, not the red | D1 and D2 fitted by the silkscreen's swapped RESET and HALT words | the red LED should sit beside R5 |
| D1 stays lit with J25's shunt off | R47 missing or not soldered: until IOCTRL is in, nothing else pulls reset high | U1 pin 11: about 5 V with J25 off |
| D1 stays dark while the reset button is held | D15 missing or turned round; the button, J17 or R152 | U65 pin 12 near 0 V while it's held; then U65 pin 10 near 0 V, and D15 pin 1 about 0.3 V |
| Pressing reset turns main power off | C21 fitted (Phase 1) | take C21 off |
| J13 pin 119 reads 0 V (3.3) | the socket's pin 119 not soldered | power off: pin 119 to J9 pin 1, under 1 ohm |
| Another J13 hole reads a steady 3.3 or 5 V (3.3) | a bridge from a supply onto an FPGA line | power off; find the hole's net in NextPCB 4, and check its neighbours for bridges |
| The Au's LED stays off, and +3V3_FPGA at 0 V | no +5V reaching the Au: the Br's pins or the sockets at pin 119, or the Au not seated on the Br | +5V at Br pin 119 |
| +3V3_FPGA low, or the Au hot | a short on +3V3_FPGA: a translator turned round or bridged, or C82 | power off; +3V3_FPGA to GND |
| The Au's LED stays red with J8's shunt off | no usable bitstream in the flash, or PROGRAM_B still held low | J8 pin 2 at 3.3 V; reload the flash (3.5) |
| A strobe reads low with the FPGA blank (3.4) | its pull-up array not soldered, or that translator's pins | that channel's input at 3.3 V |
| DONE high, but no refresh | no clock: Y1, U1, R150, U44 or R2 | 16 MHz at U8, then at R2 |
| Refresh missing on one RAS or CAS line | that channel of U59 or U60 | its input pin, then its output pin |
| +5V and D5 stay up with main power off | the Au's USB cable is powering +5V (3.7) | unplug the cable |

## Phase 4: IOCTRL (U11)

This phase fits IOCTRL, the ATF1504 CPLD in U11's place (NextPCB 4.6). It turns the FPGA's device code into the slow devices' selects and strobes, holds reset while the FPGA is blank, and keeps the power-off request bit. U11 is programmed twice:
* **first with a test program,** `fpga/ioctrl/IOCTRL_TEST_REV1.jed`. It needs no FPGA. It blinks D1, and toggles each of its other outputs at a frequency of its own, so a meter can check every output pin and its trace (4.4);
* **then with IOCTRL itself,** `IOCTRL_REV1.jed`, which holds reset until the FPGA has loaded (4.5).

Both JEDs are built from the .PLD files beside them, simulated and fitted with WinCUPL's tools. This phase doesn't need the Roscoe bitstream, so it can follow 3.4.

**Run the test before the memories, the UART, the RTC and the IDE parts go in.** It toggles their selects and strobes, and nCPU_RD, the memories' /OE.

### 4.1 Parts

| RefDes | Part | Schematic value | Fit | Footprint | Notes |
|---|---|---|---|---|---|
| U11 | ATF1504AS-10 | | ATF1504AS-10 | TQFP-44 | IOCTRL, the 5 V part (NextPCB 4.6). V3's PTC was an ATF1504 too, in the same place. |
| C28, C29, C30, C44 (bottom) | Capacitor | 0.1 uF | 0.1 uF | 0805 | U11's +5V, under it |
| R1, R20, R21, R22 | Resistor | 10K | 10k | 0805 | **Required** pull-ups to +5V on nCPU_RD, nIDE1_BUFFER_EN, nIDE2_BUFFER_EN and RTC_D_SEL. U11's pins float while it's blank or being programmed, and these hold the buffers and the memories off (NextPCB 4.7). |
| R146 | Resistor | 10K | 10k | 0805 | **Required** pull-down on RTC_A_SEL, for the same reason |
| R144, R145 | Resistor | 10K | 10k | 0805 | Pull-ups to +5V on CPU_RW and nCPU_AS. The 68030 lets both float in reset, and IOCTRL needs AS high then (NextPCB 4.7). |
| R56, R57 | Resistor | 10K | 10k | 0805 | TDI's and TMS's pull-ups (J11 pins 9 and 5) |
| J11 | 2x5 header, 0.1" | JTAG | | HDR-2x5 | U11's JTAG: pin 1 TCK, 3 TDO, 4 +5V, 5 TMS, 9 TDI, 2 and 10 GND |
| J14 | 1x2 header | IOCTLPROBE | optional | HDR-1x2 | U11's spare pins 22 and 31 |
| R9 | Resistor | 10K | optional | 0805 | A second pull-down on POWER_CONTROL_OUT. R46 (Phase 1) is enough (2.2). |

D15 and R47 are in from Phase 3.

### 4.2 Fitting

- [ ] **U11:** pin 1, the package's dot, to the silkscreen mark. Tack two opposite corners, check that every pin sits on its pad, then solder the rest. The pins are 0.8 mm apart: look along each side for bridges.
- [ ] **On the back, under U11:** C28, C29, C30 and C44 (0.1 uF).
- [ ] **The resistors, all 10k:**
  * R1, R20, R21 and R22, and R146;
  * R144 and R145;
  * R56 and R57;
  * R9, if you want it.
- [ ] **J11, and J14** if you want the spare pins on a header.
- [ ] **U11's supply joints,** with power off. On continuity, the meter beeps from each leg (the leg, not its pad):
  * pins 9, 17, 29 and 41 to +5V at J9 pin 1;
  * pins 4, 16, 24 and 36 to GND.
- [ ] **Clean off the flux, look the work over, and repeat Phase 0's rail checks.**

### 4.3 Program the test

U11's pins float until it's programmed (NextPCB 4.6). J25 holds reset meanwhile, and R1, R20-R22 and R146 hold the buffers and the memories off.

- [ ] **J25's shunt on,** and J8's if the Au is on the board. The test doesn't need the Au: it can stay on, held blank, or be off.
- [ ] **Main power on.** D1 lights, and nothing gets warm, U11 included.
- [ ] **The JTAG cable on J11,** pin 1 to pin 1, as for V3's PTC. It takes its supply from J11 pin 4, so main power must be on.
- [ ] **Program and verify `IOCTRL_TEST_REV1.jed` with ATMISP.**
  * Open `fpga/ioctrl/IOCTRL_TEST_REV1.chn`: a one-device chain (ATF1504AS), copied from V3's `plds/PTC/PTCProgram.chn` with the new JED's path.
  * ATMISP reads U11's ID before it programs. That proves the cable, J11, the JTAG pins and U11's supply.

### 4.4 Run the test

- [ ] **Take J25's shunt off.** D1 blinks about once a second: lit for half a second, dark for half a second.
  * **While D1 is lit,** all eight status LEDs and every segment light too: reset clears their latches.
  * **While it's dark,** the displays change: the test's strobes load the floating data bus into the latches.
  * **Main power stays on.** The test never drives POWER_CONTROL_OUT.
  * **About four blinks a second** means one of the inputs below reads wrong (4.6).

The inputs the test checks:

| U11 pin | Input | Reads | Held there by |
|---|---|---|---|
| 34, 35, 42, 43 | DEV_CODE0-3 | 0 | R142 pins 9, 8, 7 and 6 |
| 40 | FPGA_DONE | 0 | R143, and the blank FPGA if the Au is on |
| 33 | nCPU_AS | 1 | R145 |
| 38 | CPU_RW | 1 | R144 |
| 30 | POWER_CONTROL_OUT | 0 | R46, and R9 if fitted |

- [ ] **Each output, at the far end of its trace.**
  * Use the meter's Hz range, black lead on GND, or a scope.
  * Each output toggles at its own frequency, so an unsoldered pin, a broken trace and two bridged traces all show up. The frequencies divide the 16 MHz clock exactly: each should read within about 1 %.
  * Where a net lists several places, check each: that proves every branch.
  * Most places are pads of parts that later phases fit. U4 is the logic-analyser header CPUDBB.

| U11 pin | Signal | Frequency | Measure at |
|---|---|---|---|
| 2 | nIDE1_CSA | 488 Hz | U39 pin 4; U4 pin 15 |
| 3 | nIDE1_CSB | 244 Hz | U39 pin 3 |
| 5 | nIDE1_BUFFER_EN | 122 Hz | R20 pin 2; U37 and U38 pin 19; U4 pin 16 |
| 6 | nIDE2_CSA | 61.0 Hz | U42 pin 4 |
| 8 | nIDE2_CSB | 977 Hz | U42 pin 3 |
| 10 | nIDE2_BUFFER_EN | 1.95 kHz | R21 pin 2; U40 and U41 pin 19 |
| 11 | nIDE_RD | 3.91 kHz | U39 and U42 pin 5; U4 pin 18 |
| 12 | nIDE_WR | 7.81 kHz | U39 and U42 pin 6; U4 pin 17 |
| 13 | nRTC_CS | 15.6 kHz | U33 pins 13 and 14 |
| 14 | RTC_A_SEL | 31.3 kHz | R146 pin 1; U33 pin 17; U34 pins 1 and 19 |
| 15 | RTC_D_SEL | 41.7 kHz | R22 pin 2; U35 pin 19 |
| 18 | nUART_CSA | 20.8 kHz | U36 pin 16 |
| 19 | nUART_CSB | 10.4 kHz | U36 pin 17 |
| 20 | SYS_RESET_POS | 5.21 kHz | U36 pin 39 |
| 21 | nCPU_RD | 2.60 kHz | R1 pin 2; U3 pin 24; U36 pin 24; U6 pin A32 |
| 22 | spare | 1.30 kHz | J14 pin 1, or U11 pin 22 |
| 23 | nSEVENSEGA_WR | 651 Hz | U9 pin 11 |
| 25 | nSEVENSEGB_WR | 326 Hz | U10 pin 11 |
| 27 | nSTATUSLED_WR | 163 Hz | U7 pin 11; U4 pin 13 |
| 28 | nSYS_RESET | D1's blink | U1 pin 11 |
| 31 | spare | 81.4 Hz | J14 pin 2, or U11 pin 31 |

- [ ] **Optional: each input, the other way.** An input pin that isn't soldered can float to the level the test expects. So, with the test running, pull one input at a time the other way through a 1k resistor. D1 goes to four blinks a second while it's held, and back to one when it's let go.
  * **DEV_CODE0-3:** R142 pins 9, 8, 7 and 6, each to 3V3_ATX at J9 pin 3. Not +5V: these lines run to the FPGA, which isn't 5 V tolerant.
  * **nCPU_AS and CPU_RW:** R145 pin 2 and R144 pin 2, each to GND.
  * **FPGA_DONE:** R143 pin 1 to 3V3_ATX, with the Au off the board. While it's on, the blank FPGA holds DONE low itself.
  * **Not POWER_CONTROL_OUT.** U65 watches that line, and a bouncing contact could look to it like a power-off request.

### 4.5 Program IOCTRL

- [ ] **J25's shunt back on.** Program and verify `fpga/ioctrl/IOCTRL_REV1.jed`, from `IOCTRL_REV1.chn`.
- [ ] **Take J25's shunt off. D1 stays lit:** IOCTRL holds reset while FPGA_DONE is low, and the FPGA is blank. The displays and status LEDs stay fully lit.
- [ ] **Every select and strobe stays off** while the FPGA is blank. At the places in 4.4's table:
  * about 5 V on every line except four. SYS_RESET_POS (U36 pin 39) is one of the high ones: the UART's reset follows the system's;
  * near 0 V on those four: RTC_A_SEL (R146 pin 1), nSYS_RESET (U1 pin 11), and the two spares, which IOCTRL drives low;
  * near 0 V on POWER_CONTROL_OUT (R46 pin 2), and main power stays on.
- [ ] **J25's shunt back on.** Main power off.

The rest of IOCTRL needs the FPGA: releasing reset 64 us after DONE rises, the device codes and the power-off request.

### 4.6 If something's wrong

| Symptom | Likely cause | Check |
|---|---|---|
| ATMISP can't read U11's ID | the cable turned round, or main power off; a supply or JTAG pin not soldered; R56 or R57 | 5 V at J11 pin 4; U11's supply joints (4.2); continuity from U11 pins 26, 32, 7 and 1 (on the legs) to J11 pins 1, 3, 5 and 9 |
| Programming or verify fails | a marginal JTAG joint, or noise on +5V | the same joints; C28-C30 and C44 |
| D1 stays dark with J25 off (test) | U11 not programmed; no clock at U11 pin 37, so the counters stopped; pin 28 not soldered | verify U11 again; 16 MHz on U11's pin 37 leg; continuity from pin 28 to U1 pin 11 |
| D1 stays lit with J25 off (test) | J25's shunt still on; no clock (the counters can stop with D1 lit); nSYS_RESET shorted to GND | 16 MHz on U11's pin 37 leg; U1 pin 11 |
| D1 blinks about four times a second | an input in 4.4's table reads wrong: the FPGA loaded (J8's shunt off), a DEV_CODE line high, R144 or R145 missing, or POWER_CONTROL_OUT high | each input on U11's leg, against the table |
| An output reads nothing, or a steady level | its pin not soldered, or its trace broken | the frequency on U11's leg. There but not at the far end: the trace or a via |
| An output reads a neighbour's frequency, or a jumble | bridged to a neighbouring pin or trace | the pins either side on U11, and along the trace |
| A display or the LED row stays fully lit between blinks | its strobe doesn't arrive | 651, 326 and 163 Hz at U9, U10 and U7 pin 11 |
| D1 doesn't speed up when an input is pulled the other way | that input's pin not soldered | the input on U11's leg while it's pulled |
| Main power goes off during the test | something pulls POWER_CONTROL_OUT high | R46 pin 2 near 0 V |
| With IOCTRL_REV1, D1 goes out with J25 off and the FPGA blank | U11 reads DONE high: R143 not soldered, or the FPGA loaded (J8's shunt off) | R143 pin 1 and U11 pin 40 near 0 V |

## History

| Version | Date | Change |
|---|---|---|
| 0.1 | 10 Dec 2026 | The rules, Phase 0 (bare-board checks) and Phase 1 (ATX power and the power controller). |
| 0.2 | 10 Dec 2026 | 1.4: main.c line 150 works as XC8 compiles it, so no fix is needed before programming. Only a held power button trips it. The debugging table follows. |
| 0.3 | 10 Dec 2026 | **Phase 2:** the 7-segment displays and status LEDs. Colours: D3 and D6 blue, D7 and D8 green, D9 and D10 yellow, D11 and D12 red. The yellow displays' segment resistors are 1k. Adds an optional R47 and D15 for a lamp test through J25. The rules link to the new SchematicFixes.md. |
| 0.4 | 10 Dec 2026 | Rules: every 7-segment display's segment resistors are 1k, whatever its colour (Jeff). |
| 0.5 | 10 Dec 2026 | **Phase 3:** the FPGA module, its translators, pull-ups and series resistors. Added to Jeff's list: the clock (Y1, U1, R150, R8) and the FPGA's clock buffer (U44, R2, C111), which Jeff confirmed for this phase; J8 (holds the FPGA blank); and the 3V3_ATX 0.1 uF at U59-U61. Tests: a blank FPGA under J8, then the Roscoe bitstream, with DRAM refresh as the proof. 3.7: the Au's USB cable powers Roscoe's +5V. Phase 2's table: R47 isn't needed for the lamp test. |
| 0.6 | 10 Dec 2026 | **Phase 2, 2.2:** the parts around D15 and when each goes in: IOCTRL's caps, pull-ups and JTAG parts with U11; R9 optional, since R46 already pulls POWER_CONTROL_OUT down; IDE2's parts with the IDE. |
| 0.7 | 10 Dec 2026 | **Phase 3, as fitted.**<br>**Jeff's parts:** the clock (Y1, U1, C4, C5, and R150 and R151, both 22 ohm), U44 and R2, and the reset and halt LEDs: D1 red with R5 at 2k, and D2 yellow with R6 at 1k. The table no longer has "added" or "optional" rows.<br>**Capacitors, named from the board:** C111 is U58's; C58, C73 and C74 are U60's, U59's and U61's. U44 has none of its own, so 3.2 says to tack one on.<br>**3.3:** now tests D1, D2 and the slots' clock. |
| 0.8 | 10 Dec 2026 | **Phase 3:** R107-R114 can be 120 ohm when 100 isn't to hand (Jeff had 75 and 120). 120 keeps the protection against a bitstream that drives the Au's LED pins, and the FPGA still sees about 2.8 V for a high. |
| 0.9 | 10 Dec 2026 | **Phase 3:** the silkscreen's RESET and HALT words are swapped (Jeff, confirmed in the copper). U1 pin 10, reset, drives R5 and D1; pin 12, halt, drives R6 and D2. 3.2 says to go by the RefDes; 3.3 and 3.8 say what a swap looks like. |
| 0.10 | 10 Dec 2026 | **Phase 1: leave C21 out.** Fitted, it turned main power off at each press of the reset button; taking it off cured it (Jeff). 1.5 now checks that reset leaves main power on, with the reset line's timing (0.15 s in, 0.3 s out), and 1.6 has the symptom.<br>**Phase 3:** R47, reset's pull-up, is now a Phase 3 part. 3.3 tests it: J25 off releases reset, the button lights D1 while held, main power stays on, and power-up reset works. Jeff's checks: +5V at J13 pin 119 before the Au goes in (3.3) and under its load (3.4), an optional sweep of J13 for stray supply, and the FPGA's 16 MHz clock at R2 (3.4). 3.8 has the new symptoms. |
| 0.11 | 10 Dec 2026 | **Phase 4: IOCTRL (U11).** U11 is programmed first with a test program, `fpga/ioctrl/IOCTRL_TEST_REV1` (new). D1 blinks once a second while every checked input reads right, and four times a second if one doesn't. Each output toggles at its own frequency, 61 Hz to 41.7 kHz, for a meter at the far end of its trace. Then IOCTRL_REV1 goes in: it holds reset while the FPGA is blank. Both JEDs, and ATMISP chain files copied from V3's PTC one, are in `fpga/ioctrl`. R144 and R145, the pull-ups on CPU_RW and nCPU_AS, weren't in the guide before.<br>**Phase 3:** D15 is now a Phase 3 part: J25 and the reset button hold reset through it. |
| 0.12 | 10 Dec 2026 | **3.5:** the first Roscoe bitstream, `fpga/bitstream/roscoe_top_2026-12-10.bin` (new), built for J3 on 1-2. How to rebuild it after an HDL change, and a check that the Au loads it from its flash. |
| 0.13 | 11 Dec 2026 | **3.5:** the bitstream is now `fpga/bitstream/roscoe_top_2026-12-11.bin` (version 0x02). RTC reads and writes each take a clock more, for the DS12887's 385 ns cycle time. It replaces the 10 Dec build. |
