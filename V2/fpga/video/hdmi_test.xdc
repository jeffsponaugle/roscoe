# hdmi_test.xdc - pins, clocks and configuration for phase 1 of the video card (hdmi_test_top.v)
#
# Revision 1, 17 Dec 2026. Alchitry Pt V2 (XC7A100T, FGG484) with an Hd V2 on top. The balls come from Alchitry's
# schematics of the two boards (in datasheets/), and agree with the pin maps in its Alchitry-Labs-V2 repository.

# ---- The Pt itself -------------------------------------------------------------------------------------------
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

# ---- The Hd's port 1 -------------------------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN L3   IOSTANDARD TMDS_33}  [get_ports {hdmi1_clk_p}]
set_property -dict {PACKAGE_PIN K3   IOSTANDARD TMDS_33}  [get_ports {hdmi1_clk_n}]
set_property -dict {PACKAGE_PIN N4   IOSTANDARD TMDS_33}  [get_ports {hdmi1_d_p[0]}]
set_property -dict {PACKAGE_PIN N3   IOSTANDARD TMDS_33}  [get_ports {hdmi1_d_n[0]}]
set_property -dict {PACKAGE_PIN B1   IOSTANDARD TMDS_33}  [get_ports {hdmi1_d_p[1]}]
set_property -dict {PACKAGE_PIN A1   IOSTANDARD TMDS_33}  [get_ports {hdmi1_d_n[1]}]
set_property -dict {PACKAGE_PIN E1   IOSTANDARD TMDS_33}  [get_ports {hdmi1_d_p[2]}]
set_property -dict {PACKAGE_PIN D1   IOSTANDARD TMDS_33}  [get_ports {hdmi1_d_n[2]}]
# Without an Hd, the pull-down keeps "display plugged in" off.
set_property -dict {PACKAGE_PIN K2   IOSTANDARD LVCMOS33 PULLDOWN TRUE} [get_ports {hdmi1_hpd}]

# ---- Clocks ------------------------------------------------------------------------------------------------------
create_clock -name clk100 -period 10.000 [get_ports {clk100}]
# Vivado works out the pixel clock and the 5x clock from pixclk.v's built-in settings, which are those for
# 1024 x 768, the fastest. Everything that passes between clk100 and the pixel side goes through synchronisers.
set_clock_groups -asynchronous \
    -group [get_clocks clk100] \
    -group [get_clocks -of_objects [get_pins {u_pixclk/u_mmcm/CLKOUT0 u_pixclk/u_mmcm/CLKOUT1}]]

# No timing matters on the slow pins. The HDMI pairs all leave from the same kind of serialiser, on the same clocks.
set_false_path -from [get_ports {btn_n usb_rx hdmi1_hpd}]
set_false_path -to   [get_ports {led[*] usb_tx hdmi1_clk_p hdmi1_clk_n hdmi1_d_p[*] hdmi1_d_n[*]}]

# ---- Configuration: as docs/VideoCard.md 3.3 ----------------------------------------------------------------------
set_property CFGBVS VCCO                        [current_design]
set_property CONFIG_VOLTAGE 3.3                 [current_design]
set_property CONFIG_MODE SPIx4                  [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE    [current_design]
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 4    [current_design]
set_property BITSTREAM.CONFIG.CONFIGRATE 33     [current_design]
