# gfx_test.xdc - what phase 3 of the video card (gfx_test_top.v) needs besides hdmi_test.xdc
#
# Revision 1, 17 Dec 2026. hdmi_test.xdc has the pins and the oscillator's clock. The DDR3 controller brings its own
# constraints: its 48 pins, their levels and the timing inside it. Vivado makes them from ddr3_pt.prj. Read this file
# last.

# The controller's clock, which the 68030's side of the card runs on too, against the two others. All that passes
# between them goes through synchronisers, or stands still until a synchroniser has said that it's there (cardregs.v,
# gfxmode.v). That works as long as nothing is on its way for longer than a clock of the side that takes it.
set osc_clock   [get_clocks clk100]
set card_clock  [get_clocks -of_objects [get_nets clk]]
set pixel_clock [get_clocks -of_objects [get_pins {u_pixclk/u_mmcm/CLKOUT0 u_pixclk/u_mmcm/CLKOUT1}]]
set_max_delay -datapath_only -from $card_clock  -to $pixel_clock 10.000
set_max_delay -datapath_only -from $pixel_clock -to $card_clock  10.000
set_max_delay -datapath_only -from $card_clock  -to $osc_clock   10.000
set_max_delay -datapath_only -from $osc_clock   -to $card_clock  10.000
