# pin_test.xdc - pins, clock and configuration for phase 4's bench test of the Br (pin_test_top.v)
#
# Revision 1, 17 Dec 2026. Alchitry Pt V2 (XC7A100T, FGG484) on a Br V2 Wide, and nothing else. The Pt's own pins are
# phase 1's (hdmi_test.xdc); the 92 underneath are card_pins.csv's, in pin_test_top.v's order. check-video.ps1 checks
# both. Every one of the 92 has a pull-down, so that with nothing driven it reads low.

# ---- The Pt itself ---------------------------------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN W19  IOSTANDARD LVCMOS33} [get_ports {clk100}]
set_property -dict {PACKAGE_PIN N15  IOSTANDARD LVCMOS33} [get_ports {btn_n}]
set_property -dict {PACKAGE_PIN AA20 IOSTANDARD LVCMOS33} [get_ports {usb_rx}]
set_property -dict {PACKAGE_PIN AA21 IOSTANDARD LVCMOS33} [get_ports {usb_tx}]
set_property -dict {PACKAGE_PIN P19  IOSTANDARD LVCMOS33} [get_ports {led[0]}]
set_property -dict {PACKAGE_PIN P20  IOSTANDARD LVCMOS33} [get_ports {led[1]}]
set_property -dict {PACKAGE_PIN T21  IOSTANDARD LVCMOS33} [get_ports {led[2]}]
set_property -dict {PACKAGE_PIN R19  IOSTANDARD LVCMOS33} [get_ports {led[3]}]
set_property -dict {PACKAGE_PIN V22  IOSTANDARD LVCMOS33} [get_ports {led[4]}]
set_property -dict {PACKAGE_PIN U21  IOSTANDARD LVCMOS33} [get_ports {led[5]}]
set_property -dict {PACKAGE_PIN T20  IOSTANDARD LVCMOS33} [get_ports {led[6]}]
set_property -dict {PACKAGE_PIN W20  IOSTANDARD LVCMOS33} [get_ports {led[7]}]

# ---- The 92 pins under the Pt, at the Br's holes -------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN AB1  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[0]}]   ;# A3
set_property -dict {PACKAGE_PIN AA3  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[1]}]   ;# A4
set_property -dict {PACKAGE_PIN AA1  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[2]}]   ;# A5
set_property -dict {PACKAGE_PIN Y3   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[3]}]   ;# A6
set_property -dict {PACKAGE_PIN D16  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[4]}]   ;# A9
set_property -dict {PACKAGE_PIN A16  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[5]}]   ;# A10
set_property -dict {PACKAGE_PIN E16  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[6]}]   ;# A11
set_property -dict {PACKAGE_PIN A15  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[7]}]   ;# A12
set_property -dict {PACKAGE_PIN A19  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[8]}]   ;# A15
set_property -dict {PACKAGE_PIN A21  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[9]}]   ;# A16
set_property -dict {PACKAGE_PIN A18  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[10]}]   ;# A17
set_property -dict {PACKAGE_PIN B21  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[11]}]   ;# A18
set_property -dict {PACKAGE_PIN C20  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[12]}]   ;# A21
set_property -dict {PACKAGE_PIN D21  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[13]}]   ;# A22
set_property -dict {PACKAGE_PIN D20  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[14]}]   ;# A23
set_property -dict {PACKAGE_PIN E21  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[15]}]   ;# A24
set_property -dict {PACKAGE_PIN B22  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[16]}]   ;# A27
set_property -dict {PACKAGE_PIN D22  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[17]}]   ;# A28
set_property -dict {PACKAGE_PIN C22  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[18]}]   ;# A29
set_property -dict {PACKAGE_PIN E22  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[19]}]   ;# A30
set_property -dict {PACKAGE_PIN B13  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[20]}]   ;# A33
set_property -dict {PACKAGE_PIN A14  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[21]}]   ;# A34
set_property -dict {PACKAGE_PIN C13  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[22]}]   ;# A35
set_property -dict {PACKAGE_PIN A13  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[23]}]   ;# A36
set_property -dict {PACKAGE_PIN C17  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[24]}]   ;# A39
set_property -dict {PACKAGE_PIN B18  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[25]}]   ;# A40
set_property -dict {PACKAGE_PIN D17  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[26]}]   ;# A41
set_property -dict {PACKAGE_PIN B17  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[27]}]   ;# A42
set_property -dict {PACKAGE_PIN C19  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[28]}]   ;# A45
set_property -dict {PACKAGE_PIN D19  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[29]}]   ;# A46
set_property -dict {PACKAGE_PIN C18  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[30]}]   ;# A47
set_property -dict {PACKAGE_PIN E19  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[31]}]   ;# A48
set_property -dict {PACKAGE_PIN F14  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[32]}]   ;# A51
set_property -dict {PACKAGE_PIN B16  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[33]}]   ;# A52
set_property -dict {PACKAGE_PIN F13  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[34]}]   ;# A53
set_property -dict {PACKAGE_PIN B15  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[35]}]   ;# A54
set_property -dict {PACKAGE_PIN E17  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[36]}]   ;# A57
set_property -dict {PACKAGE_PIN F20  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[37]}]   ;# A58
set_property -dict {PACKAGE_PIN F16  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[38]}]   ;# A59
set_property -dict {PACKAGE_PIN F19  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[39]}]   ;# A60
set_property -dict {PACKAGE_PIN E18  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[40]}]   ;# A63
set_property -dict {PACKAGE_PIN A20  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[41]}]   ;# A64
set_property -dict {PACKAGE_PIN F18  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[42]}]   ;# A65
set_property -dict {PACKAGE_PIN B20  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[43]}]   ;# A66
set_property -dict {PACKAGE_PIN G22  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[44]}]   ;# A69
set_property -dict {PACKAGE_PIN C15  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[45]}]   ;# A70
set_property -dict {PACKAGE_PIN G21  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[46]}]   ;# A71
set_property -dict {PACKAGE_PIN C14  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[47]}]   ;# A72
set_property -dict {PACKAGE_PIN D15  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[48]}]   ;# A75
set_property -dict {PACKAGE_PIN E14  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[49]}]   ;# A76
set_property -dict {PACKAGE_PIN D14  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[50]}]   ;# A77
set_property -dict {PACKAGE_PIN E13  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[51]}]   ;# A78
set_property -dict {PACKAGE_PIN Y2   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[52]}]   ;# B3
set_property -dict {PACKAGE_PIN AB6  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[53]}]   ;# B4
set_property -dict {PACKAGE_PIN W2   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[54]}]   ;# B5
set_property -dict {PACKAGE_PIN AB7  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[55]}]   ;# B6
set_property -dict {PACKAGE_PIN Y7   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[56]}]   ;# B9
set_property -dict {PACKAGE_PIN AB8  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[57]}]   ;# B10
set_property -dict {PACKAGE_PIN Y8   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[58]}]   ;# B11
set_property -dict {PACKAGE_PIN AA8  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[59]}]   ;# B12
set_property -dict {PACKAGE_PIN AA6  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[60]}]   ;# B15
set_property -dict {PACKAGE_PIN AB5  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[61]}]   ;# B16
set_property -dict {PACKAGE_PIN Y6   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[62]}]   ;# B17
set_property -dict {PACKAGE_PIN AA5  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[63]}]   ;# B18
set_property -dict {PACKAGE_PIN AB2  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[64]}]   ;# B21
set_property -dict {PACKAGE_PIN Y9   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[65]}]   ;# B22
set_property -dict {PACKAGE_PIN AB3  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[66]}]   ;# B23
set_property -dict {PACKAGE_PIN W9   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[67]}]   ;# B24
set_property -dict {PACKAGE_PIN T6   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[68]}]   ;# B27
set_property -dict {PACKAGE_PIN W7   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[69]}]   ;# B28
set_property -dict {PACKAGE_PIN R6   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[70]}]   ;# B29
set_property -dict {PACKAGE_PIN V7   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[71]}]   ;# B30
set_property -dict {PACKAGE_PIN V5   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[72]}]   ;# B33
set_property -dict {PACKAGE_PIN V8   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[73]}]   ;# B34
set_property -dict {PACKAGE_PIN U6   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[74]}]   ;# B35
set_property -dict {PACKAGE_PIN V9   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[75]}]   ;# B36
set_property -dict {PACKAGE_PIN W4   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[76]}]   ;# B39
set_property -dict {PACKAGE_PIN AA4  IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[77]}]   ;# B40
set_property -dict {PACKAGE_PIN V4   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[78]}]   ;# B41
set_property -dict {PACKAGE_PIN Y4   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[79]}]   ;# B42
set_property -dict {PACKAGE_PIN T4   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[80]}]   ;# B45
set_property -dict {PACKAGE_PIN U5   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[81]}]   ;# B46
set_property -dict {PACKAGE_PIN R4   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[82]}]   ;# B47
set_property -dict {PACKAGE_PIN T5   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[83]}]   ;# B48
set_property -dict {PACKAGE_PIN U1   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[84]}]   ;# L0, the Pt's C29
set_property -dict {PACKAGE_PIN T1   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[85]}]   ;# L1, the Pt's C31
set_property -dict {PACKAGE_PIN R2   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[86]}]   ;# L2, the Pt's C33
set_property -dict {PACKAGE_PIN R3   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[87]}]   ;# L3, the Pt's C35
set_property -dict {PACKAGE_PIN W5   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[88]}]   ;# L4, the Pt's C30
set_property -dict {PACKAGE_PIN W6   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[89]}]   ;# L5, the Pt's C32
set_property -dict {PACKAGE_PIN V3   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[90]}]   ;# L6, the Pt's C34
set_property -dict {PACKAGE_PIN U3   IOSTANDARD LVCMOS33 PULLDOWN TRUE DRIVE 4 SLEW SLOW} [get_ports {pin[91]}]   ;# L7, the Pt's C36

# ---- Clock -----------------------------------------------------------------------------------------------------------------
create_clock -name clk100 -period 10.000 [get_ports {clk100}]
# Nothing on the pins is timed: the walk waits 2 us for them, and the frequencies are slow.
set_false_path -from [get_ports {btn_n usb_rx pin[*]}]
set_false_path -to   [get_ports {led[*] usb_tx pin[*]}]

# ---- Configuration: as docs/VideoCard.md 3.3 ---------------------------------------------------------------------------------
set_property CFGBVS VCCO                        [current_design]
set_property CONFIG_VOLTAGE 3.3                 [current_design]
set_property CONFIG_MODE SPIx4                  [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE    [current_design]
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 4    [current_design]
set_property BITSTREAM.CONFIG.CONFIGRATE 33     [current_design]