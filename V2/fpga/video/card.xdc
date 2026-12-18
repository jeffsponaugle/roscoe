# card.xdc - pins, clocks and configuration for phase 4 of the video card (card_top.v)
#
# Revision 1, 17 Dec 2026. Alchitry Pt V2 (XC7A100T, FGG484) with an Hd V2 on top and a Br V2 Wide under it, on the
# card. The Pt's own pins and the Hd's are phase 1's (hdmi_test.xdc). The slot's are the trial build's, and
# card_pins.csv says which hole of the Br each one comes out on, and where it goes on the card (gen-card-pins.ps1).
# The DDR3 controller brings its own constraints for its 48 pins, made from ddr3_pt.prj. Read this file last.

# ---- The Pt itself ---------------------------------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN W19  IOSTANDARD LVCMOS33} [get_ports {clk100}]
set_property -dict {PACKAGE_PIN P19  IOSTANDARD LVCMOS33} [get_ports {led[0]}]
set_property -dict {PACKAGE_PIN P20  IOSTANDARD LVCMOS33} [get_ports {led[1]}]
set_property -dict {PACKAGE_PIN T21  IOSTANDARD LVCMOS33} [get_ports {led[2]}]
set_property -dict {PACKAGE_PIN R19  IOSTANDARD LVCMOS33} [get_ports {led[3]}]
set_property -dict {PACKAGE_PIN V22  IOSTANDARD LVCMOS33} [get_ports {led[4]}]
set_property -dict {PACKAGE_PIN U21  IOSTANDARD LVCMOS33} [get_ports {led[5]}]
set_property -dict {PACKAGE_PIN T20  IOSTANDARD LVCMOS33} [get_ports {led[6]}]
set_property -dict {PACKAGE_PIN W20  IOSTANDARD LVCMOS33} [get_ports {led[7]}]

# ---- The Hd's port 1 ------------------------------------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN L3   IOSTANDARD TMDS_33}  [get_ports {hdmi1_clk_p}]
set_property -dict {PACKAGE_PIN K3   IOSTANDARD TMDS_33}  [get_ports {hdmi1_clk_n}]
set_property -dict {PACKAGE_PIN N4   IOSTANDARD TMDS_33}  [get_ports {hdmi1_d_p[0]}]
set_property -dict {PACKAGE_PIN N3   IOSTANDARD TMDS_33}  [get_ports {hdmi1_d_n[0]}]
set_property -dict {PACKAGE_PIN B1   IOSTANDARD TMDS_33}  [get_ports {hdmi1_d_p[1]}]
set_property -dict {PACKAGE_PIN A1   IOSTANDARD TMDS_33}  [get_ports {hdmi1_d_n[1]}]
set_property -dict {PACKAGE_PIN E1   IOSTANDARD TMDS_33}  [get_ports {hdmi1_d_p[2]}]
set_property -dict {PACKAGE_PIN D1   IOSTANDARD TMDS_33}  [get_ports {hdmi1_d_n[2]}]
set_property -dict {PACKAGE_PIN K2   IOSTANDARD LVCMOS33 PULLDOWN TRUE} [get_ports {hdmi1_hpd}]
# DDC goes through the Hd's level shifter, whose pull-ups to 3.3 V are on this side. The card only pulls low.
set_property -dict {PACKAGE_PIN G2   IOSTANDARD LVCMOS33} [get_ports {hdmi1_sda}]
set_property -dict {PACKAGE_PIN H2   IOSTANDARD LVCMOS33} [get_ports {hdmi1_scl}]

# ---- The slot, through U_IN1 and U_IN2 (SN74LVTH162244): bank 34 -------------------------------------------------------
# The pull-ups keep the card idle while BUF_EN* holds the translators off, and on the bench without a Br.
set_property -dict {PACKAGE_PIN AB1  IOSTANDARD LVCMOS33} [get_ports {s_a[0]}]
set_property -dict {PACKAGE_PIN AA3  IOSTANDARD LVCMOS33} [get_ports {s_a[1]}]
set_property -dict {PACKAGE_PIN AA1  IOSTANDARD LVCMOS33} [get_ports {s_a[2]}]
set_property -dict {PACKAGE_PIN Y3   IOSTANDARD LVCMOS33} [get_ports {s_a[3]}]
set_property -dict {PACKAGE_PIN Y2   IOSTANDARD LVCMOS33} [get_ports {s_a[4]}]
set_property -dict {PACKAGE_PIN AB6  IOSTANDARD LVCMOS33} [get_ports {s_a[5]}]
set_property -dict {PACKAGE_PIN W2   IOSTANDARD LVCMOS33} [get_ports {s_a[6]}]
set_property -dict {PACKAGE_PIN AB7  IOSTANDARD LVCMOS33} [get_ports {s_a[7]}]
set_property -dict {PACKAGE_PIN Y7   IOSTANDARD LVCMOS33} [get_ports {s_a[8]}]
set_property -dict {PACKAGE_PIN AB8  IOSTANDARD LVCMOS33} [get_ports {s_a[9]}]
set_property -dict {PACKAGE_PIN Y8   IOSTANDARD LVCMOS33} [get_ports {s_a[10]}]
set_property -dict {PACKAGE_PIN AA8  IOSTANDARD LVCMOS33} [get_ports {s_a[11]}]
set_property -dict {PACKAGE_PIN AA6  IOSTANDARD LVCMOS33} [get_ports {s_a[12]}]
set_property -dict {PACKAGE_PIN AB5  IOSTANDARD LVCMOS33} [get_ports {s_a[13]}]
set_property -dict {PACKAGE_PIN Y6   IOSTANDARD LVCMOS33} [get_ports {s_a[14]}]
set_property -dict {PACKAGE_PIN AA5  IOSTANDARD LVCMOS33} [get_ports {s_a[15]}]
set_property -dict {PACKAGE_PIN AB2  IOSTANDARD LVCMOS33} [get_ports {s_a[16]}]
set_property -dict {PACKAGE_PIN Y9   IOSTANDARD LVCMOS33} [get_ports {s_a[17]}]
set_property -dict {PACKAGE_PIN AB3  IOSTANDARD LVCMOS33} [get_ports {s_a[18]}]
set_property -dict {PACKAGE_PIN W9   IOSTANDARD LVCMOS33} [get_ports {s_a[19]}]
set_property -dict {PACKAGE_PIN T6   IOSTANDARD LVCMOS33} [get_ports {s_a[20]}]
set_property -dict {PACKAGE_PIN W7   IOSTANDARD LVCMOS33} [get_ports {s_a[21]}]
set_property -dict {PACKAGE_PIN R6   IOSTANDARD LVCMOS33} [get_ports {s_a[22]}]
set_property -dict {PACKAGE_PIN V7   IOSTANDARD LVCMOS33} [get_ports {s_a[23]}]
set_property -dict {PACKAGE_PIN V5   IOSTANDARD LVCMOS33 PULLUP TRUE} [get_ports {s_as_n}]
set_property -dict {PACKAGE_PIN V8   IOSTANDARD LVCMOS33} [get_ports {s_rw}]
set_property -dict {PACKAGE_PIN U6   IOSTANDARD LVCMOS33} [get_ports {s_siz[0]}]
set_property -dict {PACKAGE_PIN V9   IOSTANDARD LVCMOS33} [get_ports {s_siz[1]}]
set_property -dict {PACKAGE_PIN W4   IOSTANDARD LVCMOS33 PULLUP TRUE} [get_ports {s_vmem_n}]
set_property -dict {PACKAGE_PIN AA4  IOSTANDARD LVCMOS33 PULLUP TRUE} [get_ports {s_vio_n}]
set_property -dict {PACKAGE_PIN V4   IOSTANDARD LVCMOS33} [get_ports {s_clk}]
set_property -dict {PACKAGE_PIN Y4   IOSTANDARD LVCMOS33 PULLUP TRUE} [get_ports {s_rst_n}]
# BUF_EN* (10K pull-up on the card) and D2
set_property -dict {PACKAGE_PIN T4   IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {buf_en_n}]
set_property -dict {PACKAGE_PIN U5   IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {led_d2}]

# ---- The data, through U_DAT1 and U_DAT2 (SN74LVTH162245), and U_OUT (SN74LVTH125): bank 16 ------------------------------
# Their bus hold keeps the data lines from floating. The enables and DIR have 10K pull-ups on the card.
set_property -dict {PACKAGE_PIN D16  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[0]}]
set_property -dict {PACKAGE_PIN A16  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[1]}]
set_property -dict {PACKAGE_PIN E16  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[2]}]
set_property -dict {PACKAGE_PIN A15  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[3]}]
set_property -dict {PACKAGE_PIN A19  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[4]}]
set_property -dict {PACKAGE_PIN A21  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[5]}]
set_property -dict {PACKAGE_PIN A18  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[6]}]
set_property -dict {PACKAGE_PIN B21  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[7]}]
set_property -dict {PACKAGE_PIN C20  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[8]}]
set_property -dict {PACKAGE_PIN D21  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[9]}]
set_property -dict {PACKAGE_PIN D20  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[10]}]
set_property -dict {PACKAGE_PIN E21  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[11]}]
set_property -dict {PACKAGE_PIN B22  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[12]}]
set_property -dict {PACKAGE_PIN D22  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[13]}]
set_property -dict {PACKAGE_PIN C22  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[14]}]
set_property -dict {PACKAGE_PIN E22  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[15]}]
set_property -dict {PACKAGE_PIN B13  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[16]}]
set_property -dict {PACKAGE_PIN A14  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[17]}]
set_property -dict {PACKAGE_PIN C13  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[18]}]
set_property -dict {PACKAGE_PIN A13  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[19]}]
set_property -dict {PACKAGE_PIN C17  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[20]}]
set_property -dict {PACKAGE_PIN B18  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[21]}]
set_property -dict {PACKAGE_PIN D17  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[22]}]
set_property -dict {PACKAGE_PIN B17  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[23]}]
set_property -dict {PACKAGE_PIN C19  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[24]}]
set_property -dict {PACKAGE_PIN D19  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[25]}]
set_property -dict {PACKAGE_PIN C18  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[26]}]
set_property -dict {PACKAGE_PIN E19  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[27]}]
set_property -dict {PACKAGE_PIN F14  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[28]}]
set_property -dict {PACKAGE_PIN B16  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[29]}]
set_property -dict {PACKAGE_PIN F13  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[30]}]
set_property -dict {PACKAGE_PIN B15  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {s_d[31]}]
set_property -dict {PACKAGE_PIN E17  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {d_dir}]
set_property -dict {PACKAGE_PIN F20  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {d_oe_n[0]}]
set_property -dict {PACKAGE_PIN F16  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {d_oe_n[1]}]
set_property -dict {PACKAGE_PIN F19  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {d_oe_n[2]}]
set_property -dict {PACKAGE_PIN E18  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {d_oe_n[3]}]
set_property -dict {PACKAGE_PIN A20  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {ack_o}]
set_property -dict {PACKAGE_PIN F18  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {ack_oe_n}]
set_property -dict {PACKAGE_PIN B20  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {den_o}]
set_property -dict {PACKAGE_PIN G22  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {den_oe_n}]
set_property -dict {PACKAGE_PIN C15  IOSTANDARD LVCMOS33 DRIVE 8 SLEW FAST} [get_ports {irq_oe_n}]

# ---- J2, the logic analyser's header: the 16 spare pins --------------------------------------------------------------------
set_property -dict {PACKAGE_PIN R4   IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {dbg[0]}]
set_property -dict {PACKAGE_PIN T5   IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {dbg[1]}]
set_property -dict {PACKAGE_PIN U1   IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {dbg[2]}]
set_property -dict {PACKAGE_PIN T1   IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {dbg[3]}]
set_property -dict {PACKAGE_PIN R2   IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {dbg[4]}]
set_property -dict {PACKAGE_PIN R3   IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {dbg[5]}]
set_property -dict {PACKAGE_PIN W5   IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {dbg[6]}]
set_property -dict {PACKAGE_PIN W6   IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {dbg[7]}]
set_property -dict {PACKAGE_PIN V3   IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {dbg[8]}]
set_property -dict {PACKAGE_PIN U3   IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {dbg[9]}]
set_property -dict {PACKAGE_PIN G21  IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {dbg[10]}]
set_property -dict {PACKAGE_PIN C14  IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {dbg[11]}]
set_property -dict {PACKAGE_PIN D15  IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {dbg[12]}]
set_property -dict {PACKAGE_PIN E14  IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {dbg[13]}]
set_property -dict {PACKAGE_PIN D14  IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {dbg[14]}]
set_property -dict {PACKAGE_PIN E13  IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {dbg[15]}]

# ---- Clocks ---------------------------------------------------------------------------------------------------------------
create_clock -name clk100 -period 10.000 [get_ports {clk100}]
set osc_clock   [get_clocks clk100]
set card_clock  [get_clocks -of_objects [get_nets clk]]
set pixel_clock [get_clocks -of_objects [get_pins {u_pixclk/u_mmcm/CLKOUT0 u_pixclk/u_mmcm/CLKOUT1}]]
# As in phases 1 and 3: the three clocks are unrelated, and what passes between them goes through synchronisers, or
# stands still until a synchroniser has said that it's there (cardregs.v, gfxmode.v, slotregs.v).
set_clock_groups -asynchronous -group $osc_clock -group $pixel_clock
set_max_delay -datapath_only -from $card_clock  -to $pixel_clock 10.000
set_max_delay -datapath_only -from $pixel_clock -to $card_clock  10.000
set_max_delay -datapath_only -from $card_clock  -to $osc_clock   10.000
set_max_delay -datapath_only -from $osc_clock   -to $card_clock  10.000

# ---- The slot's timing (docs/VideoCard.md 2.3 and 6.4) ---------------------------------------------------------------------
# It has no clock of its own here. What comes in goes through two flip-flops (the select, the reset, the clock), or
# is taken while it stands still (the address, R/W and SIZ for 50 ns and more, the write data for 20). So these
# paths only need to be short; their hold doesn't matter.
set slot_in [get_ports {s_a[*] s_as_n s_rw s_siz[*] s_vmem_n s_vio_n s_rst_n s_clk s_d[*]}]
set_max_delay -datapath_only -from $slot_in -to $card_clock 10.000
set_min_delay 0.000          -from $slot_in -to $card_clock
set_false_path -hold         -from $slot_in -to $card_clock
# What the card drives on the slot comes out of flip-flops on clk ...
set slot_out [get_ports {s_d[*] d_dir d_oe_n[*] ack_o ack_oe_n den_o den_oe_n irq_oe_n buf_en_n}]
set_max_delay -datapath_only -from $card_clock -to $slot_out 12.000
# ... but AS itself, from its pin, releases nEXP_ACK and nEXP_DATA_EN and turns the data drivers off. That's what
# lets V4's data buffers give the 68030 its bus back in time (68030 #29A), so the FPGA's share is kept short.
set_max_delay -datapath_only -from [get_ports {s_as_n}] -to [get_ports {ack_o den_o d_oe_n[*]}] 12.000
set_min_delay 0.000          -from [get_ports {s_as_n}] -to [get_ports {ack_o den_o d_oe_n[*]}]

# No timing matters on the slow pins. The HDMI pairs all leave from the same kind of serialiser, on the same clocks.
set_false_path -from [get_ports {hdmi1_hpd hdmi1_sda hdmi1_scl}]
set_false_path -to   [get_ports {led[*] led_d2 dbg[*] hdmi1_sda hdmi1_scl hdmi1_clk_p hdmi1_clk_n hdmi1_d_p[*] hdmi1_d_n[*]}]

# ---- Configuration: as docs/VideoCard.md 3.3 ---------------------------------------------------------------------------------
set_property CFGBVS VCCO                        [current_design]
set_property CONFIG_VOLTAGE 3.3                 [current_design]
set_property CONFIG_MODE SPIx4                  [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE    [current_design]
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 4    [current_design]
set_property BITSTREAM.CONFIG.CONFIGRATE 33     [current_design]
