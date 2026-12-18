<#
.SYNOPSIS
    Checks the video card's bench tests: simulates every testbench in fpga\video with Vivado's xsim, builds the
    designs for the Alchitry Pt against the real pins, checks the results, and writes the bitstreams.

.DESCRIPTION
    There's a design for each phase so far, and two for phase 4 (docs\VideoCard.md 15). -Phase 1, 2, 3 or 4 checks
    only that one.
      phase 1   hdmi_test_top: the HDMI test (about 3 minutes)
      phase 2   text_test_top: the text engine (about 4 minutes)
      phase 3   gfx_test_top: the DDR3, graphics, the blitter and the mouse pointer (about 45 minutes)
      phase 4   card_top: the card in a V4 slot, and pin_test_top: the bench test of the Br's pins (about 15 minutes)
    It works like fpga\hdl\check-hdl.ps1, on copies in a scratch folder (-WorkDir), so nothing is written next
    to the sources. A phase's testbenches and its build run side by side. For each phase:
      1. For each testbench: xvlog, xelab, xsim. A testbench checks itself and ends with "TB PASS" or
         "TB FAIL". Any warning from the compiler or elaborator fails too, unless it's in $expectedSim.
           tb_testcard    video_timing.v and testcard.v: whole frames in all three resolutions (10 seconds)
           tb_pixclk      pixclk.v, with Vivado's model of the clock generator (a minute)
           tb_hdmi_test   phase 1's whole design, from the button and the serial line to the HDMI pins (3 minutes)
           tb_textmode    the text engine and its registers: whole frames in all three resolutions (3 minutes)
           tb_text_test   phase 2's whole design, up to the HDMI library (2 minutes)
           tb_text_hdmi   the same down to the HDMI pins, for the top of the picture (2 minutes)
           tb_gfxmem      graphics memory: the 68030 and the screen share the DDR3; the blitter's port is tied off (20 seconds)
           tb_blit        the blitter: random fills, copies and expansions against a model, with the 68030 busy too (a minute)
           tb_pointer     the mouse pointer: whole frames against a model, in text and graphics modes (2 minutes)
           tb_videocard   the card without its slot: the memory map, the registers, and whole frames of graphics (28 minutes)
           tb_gfx_test    phase 3's whole design, up to the HDMI library (26 minutes)
           tb_gfx_hdmi    the same down to the HDMI pins, for the top of the picture (9 minutes)
           tb_ddr3        the same with AMD's real DDR3 controller and the model of the DDR3 behind it (30 minutes, after the controller)
           tb_blit_ddr3   the blitter with AMD's real controller: how fast it fills and copies, with the screen off and on
                          (37 minutes, after the controller)
           tb_slot        phase 4's card in a V4 slot, with V4's own HDL from fpga\hdl as the mainboard, and every chip
                          between the 68030 and the card's FPGA with its delays; the blitter and the pointer through the
                          slot too (a minute and a half)
           tb_pins        the pin test: the walk, its report and the frequencies, with faults on the pins (20 seconds)
         The times of phases 3 and 4 are from 18 Dec 2026, with the two run side by side.
         Before that it runs gen-text-data.ps1 again for phase 2, gen-gfx-data.ps1 as well for phase 3, and
         gen-card-data.ps1 and gen-card-pins.ps1 as well for phase 4, and compares what they make with the stored
         files. For phase 4 it also checks card.xdc and pin_test.xdc against card_pins.csv, ball by ball.
      2. Synthesis, place and route, with the phase's .xdc files. It fails on errors, critical warnings, latches, a
         DRC or methodology finding or a warning that isn't in one of the $expected lists or the phase's own below,
         a port off its planned ball, negative slack, or a clock crossing without a synchroniser. It also checks
         the timing of phases 1 and 2 and the pin test for the slower -1 speed grade. Then it writes the .bit and
         .bin files into -WorkDir\impl for phase 1, \impl2 for phase 2, \impl3 for phase 3, and \impl4 and \impl4p
         for phase 4. -SimOnly skips this step.
    For phases 3 and 4, Vivado first makes AMD's DDR3 controller from ddr3_pt.prj, in -WorkDir\ddr3 (3 to 6 minutes),
    once in a run.
    Five files of Project F's library are compiled as they are, from -ProjectF.
    Prints PASS (exit 0) or the problems (exit 1). The logs and reports stay in -WorkDir.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File fpga\video\check-video.ps1
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File fpga\video\check-video.ps1 -Phase 4
#>
param(
    [string]$WorkDir  = (Join-Path $env:TEMP 'roscoe-check-video'),
    [string]$Part     = 'xc7a100tfgg484-2',                 # Alchitry Pt V2: XC7A100T, FGG484
    [string]$ProjectF = (Join-Path $PSScriptRoot '..\projectf\projf-explore-main\lib'),
    [ValidateSet('1', '2', '3', '4')][string[]]$Phase = @('1', '2', '3', '4'),
    [switch]$SimOnly,
    [string]$Vivado   = ''                                  # vivado.bat; default: the newest one installed
)
$ErrorActionPreference = 'Stop'
$problems = New-Object System.Collections.Generic.List[string]
function Fail([string]$m) { $problems.Add($m); "  FAIL: $m" }

$design1 = @('pixclk.v', 'video_timing.v', 'testcard.v', 'uart_rx.v', 'hdmi_test_top.v')
$design2 = @('pixclk.v', 'video_timing.v', 'uart_rx.v', 'vram32.v', 'textmode.v', 'vidregs.v', 'text_console.v', 'text_test_top.v')
$data2   = @('text_page.hex', 'text_font.hex')                  # what the memories hold at power-up
$card3   = @('video_timing.v', 'vram32.v', 'textmode.v', 'cardregs.v', 'gfxmem.v', 'blitter.v', 'gfxmode.v', 'pointer.v', 'videocard.v')
$player3 = @('uart_rx.v', 'uart_tx.v', 'picture.v', 'player_bus.v', 'player_main.v', 'player_report.v', 'player_serial.v', 'gfx_test_top.v')
$data3   = @('gfx_page.hex', 'gfx_fields.hex', 'text_font.hex', 'palette.hex', 'pointer_image.hex', 'pointer_colours.hex')
$slot4   = @('slot.v', 'slotregs.v', 'card_top.v')
$v4hdl   = @('..\hdl\busctrl.v', '..\hdl\dramctrl.v', '..\hdl\intctrl.v', '..\hdl\roscoe_top.v')   # V4's own, as they are
$data4   = @('card_page.hex', 'text_font.hex', 'palette.hex')
$test4   = @('uart_rx.v', 'uart_tx.v', 'pin_test_top.v')
$library = @('display\tmds_encoder_dvi.sv', 'display\xc7\dvi_generator.sv', 'display\xc7\oserdes_10b.sv',
             'display\xc7\tmds_out.sv', 'essential\xc7\async_reset.sv')
$textRams = 'the text and font memories are too deep for blocks with a write enable per byte, so each byte has blocks of its own'
$noOutReg = "the memory blocks have no output registers; the timing is met without them"
$blitDsp  = "the blitter's two multiplies, for where a copy from the bottom up starts, share their DSP blocks with the addition after them, so the blocks' output registers are left out; they're used once a blit, and the timing is met without them"

# A bench: "unisim" when it needs the models of Xilinx's primitives and glbl, "library" when it needs Project F's
# library, "controller" when it needs AMD's DDR3 controller and the model of the DDR3. Its files are copied by name,
# so V4's from ..\hdl too.
# A phase: "xdc" in the order they're read, "data" and "lists" that have to come out of "makers" as they're stored
# (only "data" goes into the build), "pins" to check the last XDC against card_pins.csv, "clockPins" in place of the
# pixel clock and the 100 MHz one for the table of slack by clock, and what's known and harmless in this phase only.
# With "inside", every one of these findings has to name what it says. "untimed" is a pattern for the ports that
# check_timing may list as having no input or output delay.
$phases = @(
    @{ number = '1'; top = 'hdmi_test_top'; name = 'hdmi_test'; impl = 'impl'; design = $design1; data = @()
       xdc = @('hdmi_test.xdc')
       benches = @(
           @{ name = 'tb_testcard';  files = @('video_timing.v', 'testcard.v', 'tb_testcard.v') },
           @{ name = 'tb_pixclk';    files = @('pixclk.v', 'tb_pixclk.v');  unisim = $true },
           @{ name = 'tb_hdmi_test'; files = $design1 + 'tb_hdmi_test.sv';  unisim = $true;  library = $true }
       ) },
    @{ number = '2'; top = 'text_test_top'; name = 'text_test'; impl = 'impl2'; design = $design2; data = $data2
       xdc = @('hdmi_test.xdc'); makers = @('gen-text-data.ps1')
       benches = @(     # tb_text_test.sv has a simple pixclk of its own
           @{ name = 'tb_textmode';  files = @('video_timing.v', 'vram32.v', 'textmode.v', 'vidregs.v', 'text_model.sv', 'tb_textmode.sv') + $data2 },
           @{ name = 'tb_text_test'; files = @($design2 | Where-Object { $_ -ne 'pixclk.v' }) + 'text_model.sv' + 'tb_text_test.sv' + $data2;  unisim = $true },
           @{ name = 'tb_text_hdmi'; files = $design2 + 'text_model.sv' + 'tb_text_hdmi.sv' + $data2;  unisim = $true;  library = $true }
       )
       expected = @(
           @{ re = 'Synth 8-6841\] Block RAM \((u_ram_(text|font)/)?g_byte\[\d\]\.mem_reg\)'; why = $textRams }
       )
       cdc = @(
           @{ re = '^CDC-15\s+Warning\s+89\s'
              why = "CDC-15, the 89 bits of the registers' copy cross to the pixel side together; they stand still from the answer until the next request (vidregs.v)" }
       )
       method = @(
           @{ id = 'SYNTH-15'; why = 'the same as Synth 8-6841 above' },
           @{ id = 'SYNTH-6';  why = $noOutReg }
       ) },
    @{ number = '3'; top = 'gfx_test_top'; name = 'gfx_test'; impl = 'impl3'; design = @('pixclk.v') + $card3 + $player3; data = $data3
       xdc = @('hdmi_test.xdc', 'gfx_test.xdc'); makers = @('gen-text-data.ps1', 'gen-gfx-data.ps1'); controller = 'ddr3_pt'
       clocks = 'u_card/u_mem/app_en_reg/C {DDR3 controller and card}'
       onePart = "it isn't timed at speed grade -1: AMD makes that part for DDR3 at 667 Mb/s, and the Pt's runs at 800"
       benches = @(     # tb_gfx_test.sv and tb_ddr3.sv have hdmi_standins.sv for pixclk.v and the library
           @{ name = 'tb_gfxmem';    files = @('gfxmem.v', 'ddr3_standin.sv', 'tb_gfxmem.sv') },
           @{ name = 'tb_blit';      files = $card3 + 'ddr3_standin.sv' + 'tb_blit.sv' },
           @{ name = 'tb_pointer';   files = $card3 + 'ddr3_standin.sv' + 'tb_pointer.sv' + 'text_page.hex' + 'text_font.hex' },
           @{ name = 'tb_videocard'; files = $card3 + 'ddr3_standin.sv' + 'text_model.sv' + 'card_model.sv' + 'tb_videocard.sv' + 'text_page.hex' + $data3 },
           @{ name = 'tb_gfx_test';  files = $card3 + $player3 + 'ddr3_standin.sv' + 'hdmi_standins.sv' + 'text_model.sv' + 'card_model.sv' + 'tb_gfx_test.sv' + 'text_page.hex' + $data3 },
           @{ name = 'tb_gfx_hdmi';  files = @('pixclk.v') + $card3 + $player3 + 'ddr3_standin.sv' + 'text_model.sv' + 'card_model.sv' + 'tb_gfx_hdmi.sv' + 'text_page.hex' + $data3
              unisim = $true;  library = $true },
           @{ name = 'tb_ddr3';      files = $card3 + $player3 + 'hdmi_standins.sv' + 'tb_ddr3.sv' + $data3;  unisim = $true;  controller = $true },
           @{ name = 'tb_blit_ddr3'; files = $card3 + 'tb_blit_ddr3.sv';  unisim = $true;  controller = $true }
       )
       expected = @(
           @{ re = 'Synth 8-6841\] Block RAM \(((u_text/)?u_ram_(text|font)/)?g_byte\[\d\]\.mem_reg\)'; why = $textRams },
           @{ re = 'INTERNAL_VREF constraint on I/O bank 15 is ignored because'
              why = "Vivado says that it ignores bank 15's reference voltage, but it's in the bitstream (docs\VideoCard.md 14.3)" },
           @{ re = "Vivado 12-13650\] The IP file '.*/ddr3_pt\.xci' has been moved"; why = "the DDR3 controller is read from the folder where it was made" },
           @{ re = 'Synth 8-3332\] Sequential element \((head_reg\[185\]|c_g_reg\[9\])\) is unused and will be removed from module blitter\.'
              why = "the test doesn't use the blitter's interrupt, so the bit of a queued blit that asks for one is left out" }
       )
       cdc = @(
           @{ re = '^CDC-15\s+Warning\s+200\s'
              why = "CDC-15, 200 bits that stand still when a synchroniser says they're there: 123 of the registers' copy (cardregs.v), 28 of a line request (gfxmode.v), 25 of the pointer's place (pointer.v), 24 of the DDR3's start-up time (gfx_test_top.v)" }
       )
       method = @(
           @{ id = 'SYNTH-15';  why = 'the same as Synth 8-6841 above' },
           @{ id = 'SYNTH-6';   why = $noOutReg },
           @{ id = 'TIMING-47'; why = "the three clocks are treated as unrelated on purpose: the pixel clock changes while it runs, and the DDR3 controller's has no fixed place against the others" },
           @{ id = 'LUTAR-1';   inside = 'u_ddr3/';        why = "AMD's DDR3 controller makes one of its resets with logic" },
           @{ id = 'PDRC-190';  inside = 'u_ddr3/';        why = "in AMD's DDR3 controller, the temperature's synchronisers aren't placed as close as they could be" },
           @{ id = 'REQP-1959'; inside = 'u_ddr3/';        why = "in AMD's DDR3 controller, the input registers' reset doesn't come straight from a flip-flop" },
           @{ id = 'XDCB-5';    inside = 'ddr3_pt\.xdc';   why = "AMD's constraints for its DDR3 controller look for their pins in a slow way" },
           @{ id = 'TIMING-18'; inside = ' ddr3_reset_n '; why = "the DDR3's reset has no time to keep to; it's used once, at the start" }
       )
       drc = @(
           @{ id = 'BUFC-1';    inside = 'u_ddr3/'; why = "AMD's DDR3 controller doesn't use two of its input buffers" },
           @{ id = 'REQP-1709'; inside = 'u_ddr3/'; why = "one output of the PLL in AMD's DDR3 controller has another kind of buffer than the rest" },
           @{ id = 'DPOP-1';    inside = 'u_card/u_blit/'; why = $blitDsp }
       )
       untimed = 'ddr3_reset_n' },
    @{ number = '4'; top = 'card_top'; name = 'card'; impl = 'impl4'; design = @('pixclk.v') + $card3 + $slot4; data = $data4
       xdc = @('card.xdc'); makers = @('gen-text-data.ps1', 'gen-gfx-data.ps1', 'gen-card-data.ps1', 'gen-card-pins.ps1')
       lists = @('card_pins.csv'); pins = 'card'; controller = 'ddr3_pt'
       clocks = 'u_card/u_mem/app_en_reg/C {DDR3 controller, card and slot}'
       onePart = "it isn't timed at speed grade -1: AMD makes that part for DDR3 at 667 Mb/s, and the Pt's runs at 800"
       benches = @(     # tb_slot.sv has hdmi_standins.sv for pixclk.v and the library, and ddr3_standin.sv for the controller
           @{ name = 'tb_slot'; files = $card3 + $slot4 + $v4hdl + 'text_model.sv' + 'card_model.sv' + 'ddr3_standin.sv' + 'hdmi_standins.sv' + 'tb_slot.sv' + 'text_page.hex' + $data4
              unisim = $true }
       )
       expected = @(
           @{ re = 'Synth 8-6841\] Block RAM \(((u_text/)?u_ram_(text|font)/)?g_byte\[\d\]\.mem_reg\)'; why = $textRams },
           @{ re = 'INTERNAL_VREF constraint on I/O bank 15 is ignored because'
              why = "Vivado says that it ignores bank 15's reference voltage, but it's in the bitstream (docs\VideoCard.md 14.3)" },
           @{ re = "Vivado 12-13650\] The IP file '.*/ddr3_pt\.xci' has been moved"; why = "the DDR3 controller is read from the folder where it was made" }
       )
       cdc = @(
           @{ re = '^CDC-15\s+Warning\s+186\s'
              why = "CDC-15, 186 bits that stand still when a synchroniser says they're there: 123 of the registers' copy (cardregs.v), 28 of a line request (gfxmode.v), 25 of the pointer's place (pointer.v), 10 of the line on the screen (slotregs.v)" })
       method = @(
           @{ id = 'SYNTH-15';  why = 'the same as Synth 8-6841 above' },
           @{ id = 'SYNTH-6';   why = $noOutReg },
           @{ id = 'TIMING-47'; why = "the three clocks are treated as unrelated on purpose: the pixel clock changes while it runs, and the DDR3 controller's has no fixed place against the others" },
           @{ id = 'LUTAR-1';   inside = 'u_ddr3/';        why = "AMD's DDR3 controller makes one of its resets with logic" },
           @{ id = 'PDRC-190';  inside = 'u_ddr3/';        why = "in AMD's DDR3 controller, the temperature's synchronisers aren't placed as close as they could be" },
           @{ id = 'REQP-1959'; inside = 'u_ddr3/';        why = "in AMD's DDR3 controller, the input registers' reset doesn't come straight from a flip-flop" },
           @{ id = 'XDCB-5';    inside = 'ddr3_pt\.xdc';   why = "AMD's constraints for its DDR3 controller look for their pins in a slow way" },
           @{ id = 'TIMING-18'; inside = ' ddr3_reset_n '; why = "the DDR3's reset has no time to keep to; it's used once, at the start" }
       )
       drc = @(
           @{ id = 'BUFC-1';    inside = 'u_ddr3/'; why = "AMD's DDR3 controller doesn't use two of its input buffers" },
           @{ id = 'REQP-1709'; inside = 'u_ddr3/'; why = "one output of the PLL in AMD's DDR3 controller has another kind of buffer than the rest" },
           @{ id = 'DPOP-1';    inside = 'u_card/u_blit/'; why = $blitDsp }
       )
       untimed = 'ddr3_reset_n' },     # the slot's pins need no entry: card.xdc's set_max_delay times them
    @{ number = '4'; top = 'pin_test_top'; name = 'pin_test'; impl = 'impl4p'; design = $test4; data = @()
       xdc = @('pin_test.xdc'); pins = 'test'; clockPins = 'u_bufg/O {100 MHz clock}'
       benches = @(
           @{ name = 'tb_pins'; files = $test4 + 'tb_pins.sv';  unisim = $true }
       )
       expected = @(
           @{ re = "Netlist 29-101\] Netlist 'pin_test_top' is not ideal for floorplanning"
              why = "the pin test is one module, with a counter for each of its 92 pins; nothing in it is floorplanned" }
       ) }
) | Where-Object { $_.number -in $Phase }

# Warnings that are known and harmless. Each is matched against the whole log line.
$expectedSim = @(       # the simulator's, before the simulation
    @{ re = 'VRFC 10-(3818|2921)\].*async_reset\.sv:\d+\]'
       why = "Project F's async_reset.sv sets its flip-flops' start values in initial blocks, next to an always_ff (hence --relax)" },
    @{ re = 'VRFC 10-(8332|3091|5021|8809)\].*/mig_7series_v4_2_\w+\.v:\d+\]'
       why = "AMD's DDR3 controller has a loop without begin, ports wider than their wires, an unconnected port, and a parameter that's indexed" }
)
$expectedRun = @(       # and during it
    @{ re = '^WARNING: \S+\.u_ddr_mc_phy: The required delay though the phaser_in'
       why = "AMD's controller says this once, at the start of every simulation" },
    @{ re = '^tb_(blit_)?ddr3\.u_chip\.(reset|cmd_task) at time \S+ ps WARNING: (200|500) us is required'
       why = 'in a simulation, the controller leaves out the two long waits before it wakes the DDR3' },
    @{ re = '^tb_(blit_)?ddr3\.u_chip\.dqs_pos_timing_check: at time [\d.]+ ps WARNING: tWLS violation on DQS bit'
       why = 'while the controller looks for the right delay of the strobes (write levelling), it goes past it' }
)
$expected = @(          # the builds'
    @{ re = "Project 1-591\] Current part 'xc7a100tfgg484-1' is different"
       why = 'the finished design is opened again as the slower part, to check its timing at speed grade -1' }
)
# Clock crossings that are more than a plain synchroniser, but safe. The count is part of the match.
$expectedCdc = @(
    @{ re = '^CDC-6\s+Warning\s+1\s'
       why = 'CDC-6, the two bits of the resolution cross to the pixel side together, which only happens while the pixel clock stands still (pixclk.v)' }
)
# Methodology findings that are meant to be there
$expectedMethod = @(
    @{ id = 'TIMING-47'; why = 'the 100 MHz clock and the pixel clock are treated as unrelated on purpose: the pixel clock changes while it runs' }
)

if (-not $Vivado) {
    $Vivado = Get-ChildItem 'C:\AMDDesignTools\*\Vivado\bin\vivado.bat', 'C:\Xilinx\Vivado\*\bin\vivado.bat' -ErrorAction SilentlyContinue |
        Sort-Object { [version]([regex]::Match($_.FullName, '\d{4}\.\d+').Value) } -Descending |
        Select-Object -First 1 -ExpandProperty FullName
    if (-not $Vivado) { throw 'Vivado not found under C:\AMDDesignTools or C:\Xilinx; pass -Vivado <path to vivado.bat>' }
}
$bin = Split-Path $Vivado
foreach ($f in $library) {
    if (-not (Test-Path (Join-Path $ProjectF $f))) {
        throw "Project F's $f isn't in $ProjectF. It comes from https://github.com/projf/projf-explore (MIT licence); pass -ProjectF <its lib folder>."
    }
}
$ProjectF = (Resolve-Path $ProjectF).Path
New-Item -ItemType Directory -Force $WorkDir | Out-Null
$WorkDir = (Resolve-Path $WorkDir).Path
"check-video: phase $(($phases | ForEach-Object { $_.number }) -join ', ')"
"  Vivado:    $Vivado"
"  Project F: $ProjectF"
"  work dir:  $WorkDir"

# Starts some of Vivado's programs in $dir, one after another, in the background. The first that fails ends it, and its
# number is the exit code. Each step is a list: the program and its arguments.
function Start-Steps([string]$dir, [object[]]$steps) {
    $cmd = @('@echo off', 'rem written by check-video.ps1', 'cd /d "%~dp0"')
    for ($i = 0; $i -lt $steps.Count; $i++) {
        $cmd += 'call "{0}" {1} >nul 2>&1 || exit /b {2}' -f (Join-Path $bin $steps[$i][0]), (($steps[$i] | Select-Object -Skip 1) -join ' '), ($i + 1)
    }
    [IO.File]::WriteAllLines((Join-Path $dir 'run.cmd'), [string[]]$cmd)
    $p = Start-Process cmd.exe -ArgumentList '/d', '/c', '.\run.cmd' -WorkingDirectory $dir -NoNewWindow -PassThru
    $null = $p.Handle                                   # or else it has no exit code later
    return @{ process = $p; steps = $steps; dir = $dir }
}
function Wait-Steps($job) {                             # returns '' or what failed
    $job.process.WaitForExit()
    $job.seconds = [int]($job.process.ExitTime - $job.process.StartTime).TotalSeconds
    $n = $job.process.ExitCode
    if ($n -eq 0) { return '' }
    if ($n -gt 0 -and $n -le $job.steps.Count) { return "$($job.steps[$n - 1][0] -replace '\.bat$', '') failed" }
    return "it ended with exit code $n"
}
function Get-Log([string]$path) { if (Test-Path $path) { return @(Get-Content $path) } else { return @() } }
function Copy-Library([string]$dir) { foreach ($f in $library) { Copy-Item (Join-Path $ProjectF $f) (Join-Path $dir (Split-Path $f -Leaf)) -Force } }
$libraryFiles = @($library | ForEach-Object { Split-Path $_ -Leaf })
function New-Folder([string]$name) {
    $dir = Join-Path $WorkDir $name
    New-Item -ItemType Directory -Force $dir | Out-Null
    Get-ChildItem $dir -File | Remove-Item -Force
    return $dir
}
# a DRC or methodology report: the text of each finding, by its kind
function Get-Findings([string]$path) {
    $found = @{}; $id = ''
    foreach ($l in (Get-Log $path)) {
        if ($l -match '^([A-Z0-9]+-\d+)#\d+ ') {
            $id = $matches[1]
            if (-not $found.ContainsKey($id)) { $found[$id] = New-Object System.Collections.Generic.List[string] }
            $found[$id].Add('')
        } elseif ($id) { $found[$id][$found[$id].Count - 1] += "$l`n" }
    }
    return $found
}

# ---- A testbench: start it, and judge it ----
function Start-Bench($b) {
    $dir = New-Folder $b.name
    foreach ($f in $b.files) { Copy-Item (Join-Path $PSScriptRoot $f) (Join-Path $dir (Split-Path $f -Leaf)) -Force }
    $names = @($b.files | ForEach-Object { Split-Path $_ -Leaf })
    $v = @($names | Where-Object { $_ -like '*.v' }); $sv = @($names | Where-Object { $_ -like '*.sv' })
    $tops = @("work.$($b.name)"); $opts = @(); $steps = @()
    if ($b.unisim) {
        Copy-Item (Join-Path (Split-Path $bin) 'data\verilog\src\glbl.v') (Join-Path $dir 'glbl.v') -Force
        $v += 'glbl.v'; $tops += 'work.glbl'; $opts += @('-L', 'unisims_ver', '-L', 'secureip')
    }
    if ($b.controller) {                                # ddr3_pt_mig_sim.v is ddr3_pt_mig.v with a quick start for simulations
        Copy-Item (Join-Path $ddr3 'example_design\sim\ddr3_model.sv'), (Join-Path $ddr3 'example_design\sim\ddr3_model_parameters.vh') $dir -Force
        $rtl = Get-ChildItem (Join-Path $ddr3 'user_design\rtl') -Recurse -Filter '*.v' | Where-Object { $_.Name -ne 'ddr3_pt_mig.v' }
        [IO.File]::WriteAllLines((Join-Path $dir 'controller.f'), [string[]]($rtl | ForEach-Object { '"' + $_.FullName.Replace('\', '/') + '"' }))
        $steps += , @('xvlog.bat', '--relax', '--log', 'xvlog_ip.log', '-f', 'controller.f')
        $sv = @('ddr3_model.sv') + $sv
        $opts += @('-L', 'unimacro_ver', '-L', 'xpm')
    }
    $steps += , (@('xvlog.bat', '--log', 'xvlog.log') + $v)
    if ($sv.Count) { $steps += , (@('xvlog.bat', '--sv', '--log', 'xvlog_sv.log') + $sv) }
    if ($b.library) {                                   # on their own: they change `default_nettype
        Copy-Library $dir
        $steps += , (@('xvlog.bat', '--sv', '--log', 'xvlog_lib.log') + $libraryFiles)
    }
    if ($b.library -or $b.controller) { $opts += '--relax' }        # xelab takes async_reset.sv only with --relax
    $steps += , (@('xelab.bat', '--log', 'xelab.log', '--debug', 'off') + $opts + @('-s', 'sim') + $tops)
    $steps += , @('xsim.bat', 'sim', '-R', '--log', 'xsim.log')
    $b.job = Start-Steps $dir $steps
}
function Test-Bench($b) {
    $failed = Wait-Steps $b.job
    $dir = $b.job.dir
    foreach ($l in 'xvlog_ip.log', 'xvlog.log', 'xvlog_sv.log', 'xvlog_lib.log', 'xelab.log') {
        foreach ($w in (Get-Log (Join-Path $dir $l) | Where-Object { $_ -match '^(WARNING|ERROR|CRITICAL WARNING)' })) {
            if (-not ($expectedSim | Where-Object { $w -match $_.re })) { Fail "$($b.name) $l`: $w" }
        }
    }
    if ($failed) { Fail "$($b.name): $failed; see $dir" }
    $sim = Get-Log (Join-Path $dir 'xsim.log')
    if (-not $sim.Count) { return }
    foreach ($e in ($sim | Where-Object { $_ -match 'FAIL|^ *(Error|Warning|DRC Error)|\b(ERROR|WARNING):' -and $_ -notmatch '^TB FAIL' } | Select-Object -First 400)) {
        if (-not ($expectedRun | Where-Object { $e -match $_.re })) { Fail "$($b.name): $e" }
    }
    $verdict = $sim | Where-Object { $_ -match '^TB (PASS|FAIL)' } | Select-Object -Last 1
    if (-not $verdict) { Fail "$($b.name): no verdict; see $dir\xsim.log" }
    elseif ($verdict -notmatch '^TB PASS') { Fail "$($b.name): $verdict" }
    '{0,-14} {1} ({2} s)' -f $b.name, $(if ($verdict) { $verdict } else { 'no verdict' }), $b.job.seconds
}

# ---- Phase 4's pins: the last XDC against card_pins.csv, ball by ball ----
function Test-Pins($ph) {
    $rows = @(Import-Csv (Join-Path $PSScriptRoot 'card_pins.csv') | Where-Object { $_.fpga_ball })
    if ($rows.Count -ne 92) { Fail "card_pins.csv has $($rows.Count) I/O pins, not 92"; return }
    $file = $ph.xdc[-1]; $xdc = @{}; $pulled = 0
    foreach ($l in (Get-Content (Join-Path $PSScriptRoot $file))) {
        if ($l -match '^\s*set_property\s+-dict\s+\{PACKAGE_PIN\s+(\w+)\s[^}]*\}\s+\[get_ports\s+\{([^}]+)\}\]') {
            $xdc[$matches[2]] = $matches[1]
            if ($matches[2] -like 'pin`[*' -and $l -match '\{[^}]*\bPULLDOWN\s+TRUE\b[^}]*\}') { $pulled++ }
        }
    }
    $before = $problems.Count
    if ($ph.pins -eq 'card') {                          # each port on its ball, and no other port on these balls
        $owner = @{}; foreach ($r in $rows) { $owner[$r.fpga_ball] = $r.hdl_port }
        foreach ($r in $rows) { if ($xdc[$r.hdl_port] -ne $r.fpga_ball) { Fail "$file puts $($r.hdl_port) on '$($xdc[$r.hdl_port])'; card_pins.csv says $($r.fpga_ball)" } }
        foreach ($p in $xdc.Keys) { if ($owner.ContainsKey($xdc[$p]) -and $owner[$xdc[$p]] -ne $p) { Fail "$file puts $p on $($xdc[$p]), which card_pins.csv gives to $($owner[$xdc[$p]])" } }
    } else {                                            # pin[k] on the Pt's pin that pin_test_top.v's label() names
        $byPin = @{}; foreach ($r in $rows) { $byPin[$r.au_pin] = $r }
        $l = @('C29', 'C31', 'C33', 'C35', 'C30', 'C32', 'C34', 'C36')
        for ($k = 0; $k -lt 92; $k++) {
            $label = if ($k -lt 52) { 'A' + [int](3 + 6 * [math]::Floor($k / 4) + $k % 4) }
                     elseif ($k -lt 84) { 'B' + [int](3 + 6 * [math]::Floor(($k - 52) / 4) + ($k - 52) % 4) } else { $l[$k - 84] }
            if (-not $byPin.ContainsKey($label)) { Fail "pin_test_top's pin[$k] is the Pt's $label, which card_pins.csv doesn't have"; continue }
            if ($xdc["pin[$k]"] -ne $byPin[$label].fpga_ball) { Fail "$file puts pin[$k] ($label) on '$($xdc["pin[$k]"])'; card_pins.csv says $($byPin[$label].fpga_ball)" }
        }
        if ($pulled -ne 92) { Fail "$file gives $pulled of the 92 pins a pull-down" }
    }
    if ($problems.Count -eq $before) { "the pins: $file agrees with card_pins.csv on all 92" }
}

$madeController = ''
foreach ($ph in $phases) {
    "phase $($ph.number): $($ph.top)"
    if ($ph.makers) {                                   # the stored data are what the scripts make
        $dir = New-Folder 'data'
        foreach ($m in $ph.makers) { $null = & (Join-Path $PSScriptRoot $m) -OutDir $dir }
        foreach ($f in @($ph.data + $ph.lists | Where-Object { $_ })) {
            if (-not (Test-Path (Join-Path $dir $f)) -or (Get-FileHash (Join-Path $dir $f)).Hash -ne (Get-FileHash (Join-Path $PSScriptRoot $f)).Hash) {
                Fail "$f isn't what $($ph.makers -join ' or ') makes; run it again"
            }
        }
    }
    if ($ph.pins) { Test-Pins $ph }

    # ---- Start it all ----
    foreach ($b in $ph.benches) { if (-not $b.controller) { Start-Bench $b } }
    if ($ph.controller -and $madeController -eq $ph.controller) {
        "the DDR3 controller is made already, in this run"
    } elseif ($ph.controller) {                         # AMD's DDR3 controller, from its .prj
        $dir = New-Folder 'ddr3'
        if (Test-Path (Join-Path $dir 'ip')) { Remove-Item (Join-Path $dir 'ip') -Recurse -Force }
        New-Item -ItemType Directory -Force (Join-Path $dir 'ip') | Out-Null
        Copy-Item (Join-Path $PSScriptRoot "$($ph.controller).prj") $dir -Force
        $tcl = @'
set_part @PART@
create_ip -name mig_7series -vendor xilinx.com -library ip -module_name @NAME@ -dir [file normalize ip]
set ip [get_ips @NAME@]
set_property -dict [list CONFIG.XML_INPUT_FILE [file normalize @NAME@.prj] CONFIG.RESET_BOARD_INTERFACE {Custom} CONFIG.MIG_DONT_TOUCH_PARAM {Custom} CONFIG.BOARD_MIG_PARAM {Custom}] $ip
generate_target all $ip
synth_ip $ip
puts "CHECK-VIDEO DDR3 DONE"
'@
        [IO.File]::WriteAllText((Join-Path $dir 'ddr3.tcl'), $tcl.Replace('@PART@', $Part).Replace('@NAME@', $ph.controller))
        $job = Start-Steps $dir @(, @('vivado.bat', '-mode', 'batch', '-nojournal', '-log', 'ddr3.log', '-notrace', '-source', 'ddr3.tcl'))
        $failed = Wait-Steps $job
        $log = Get-Log (Join-Path $dir 'ddr3.log')
        foreach ($e in ($log | Where-Object { $_ -cmatch '^(ERROR|CRITICAL WARNING)' })) { Fail "the DDR3 controller: $e" }
        foreach ($w in ($log | Where-Object { $_ -cmatch '^WARNING' -and $_ -notmatch 'mig_7series|ddr3_pt' })) { Fail "the DDR3 controller: $w" }
        if ($failed -or -not ($log | Where-Object { $_ -cmatch '^CHECK-VIDEO DDR3 DONE\s*$' })) {
            Fail "Vivado didn't make the DDR3 controller; see $dir\ddr3.log"
        } else {
            "the DDR3 controller is made ($($job.seconds) s); Vivado's $(@($log | Where-Object { $_ -cmatch '^WARNING' }).Count) warnings are about AMD's own files"
            $madeController = $ph.controller
        }
    }
    if ($ph.controller) {
        $ddr3 = Join-Path $WorkDir "ddr3\ip\$($ph.controller)\$($ph.controller)"
        foreach ($b in $ph.benches) { if ($b.controller -and (Test-Path $ddr3)) { Start-Bench $b } }
    }
    if (-not $SimOnly) {
        $build = New-Folder $ph.impl
        foreach ($f in $ph.design + $ph.data + $ph.xdc) { Copy-Item (Join-Path $PSScriptRoot $f) (Join-Path $build $f) -Force }
        Copy-Library $build
        $tcl = @'
@IP@read_verilog {@SOURCES@}
read_verilog -sv {@LIBRARY@}
@XDC@
synth_design -top @TOP@ -part @PART@
opt_design
place_design
route_design
write_checkpoint -force routed.dcp
report_utilization -file util.rpt
report_timing_summary -max_paths 5 -file timing.rpt
report_drc -file drc.rpt
report_methodology -file methodology.rpt
report_cdc -details -file cdc.rpt
check_timing -verbose -file check_timing.rpt
set fh [open ports.txt w]
foreach p [lsort [get_ports]] { puts $fh "[get_property NAME $p] [get_property PACKAGE_PIN $p] [get_property IOSTANDARD $p]" }
close $fh
# worst setup and hold slack within each clock
set fh [open clock_slack.txt w]
foreach {pin name} {@CLOCKS@} {
    set c [get_clocks -of_objects [get_pins $pin]]
    set s [get_timing_paths -from $c -to $c -max_paths 1 -setup]
    set h [get_timing_paths -from $c -to $c -max_paths 1 -hold]
    puts $fh "$name, [get_property PERIOD $c] ns|[get_property SLACK $s]|[get_property SLACK $h]"
}
close $fh
write_bitstream -force -bin_file @NAME@.bit
@SLOW@puts "CHECK-VIDEO IMPL DONE"
'@
        $slow = @'
# the same placement and routing, timed as if it were the slower part
close_design
open_checkpoint routed.dcp -part @SLOWPART@
report_timing_summary -max_paths 5 -file timing_slow.rpt

'@
        $ip = if ($ph.controller) { "set_part $Part`nread_ip ../ddr3/ip/$($ph.controller)/$($ph.controller).xci`n" } else { '' }
        $tcl = $tcl.Replace('@IP@', $ip).Replace('@SOURCES@', ($ph.design -join ' ')).Replace('@XDC@', (($ph.xdc | ForEach-Object { "read_xdc $_" }) -join "`n"))
        $clockPins = if ($ph.clockPins) { $ph.clockPins } else { "u_pixclk/u_mmcm/CLKOUT1 {pixel clock} u_pixclk/u_mmcm/CLKIN1 {100 MHz clock} $($ph.clocks)" }
        $tcl = $tcl.Replace('@SLOW@', $(if ($ph.onePart) { '' } else { $slow })).Replace('@CLOCKS@', $clockPins)
        $tcl = $tcl.Replace('@TOP@', $ph.top).Replace('@NAME@', $ph.name).Replace('@LIBRARY@', ($libraryFiles -join ' ')).Replace('@PART@', $Part).Replace('@SLOWPART@', ($Part -replace '-\d$', '-1'))
        [IO.File]::WriteAllText((Join-Path $build 'impl.tcl'), $tcl.Replace("`r`n", "`n"))
        $buildJob = Start-Steps $build @(, @('vivado.bat', '-mode', 'batch', '-nojournal', '-log', 'impl.log', '-notrace', '-source', 'impl.tcl'))
    }

    # ---- 1. Simulation ----
    foreach ($b in $ph.benches) { if ($b.job) { Test-Bench $b } else { Fail "$($b.name) didn't run" } }

    # ---- 2. Implementation ----
    if (-not $SimOnly) {
        $dir = $build
        $failed = Wait-Steps $buildJob
        $log = Get-Log (Join-Path $dir 'impl.log')
        foreach ($e in ($log | Where-Object { $_ -cmatch '^(ERROR|CRITICAL WARNING)' })) { Fail "implementation: $e" }
        if ($failed -or -not ($log | Where-Object { $_ -cmatch '^CHECK-VIDEO IMPL DONE\s*$' })) { Fail "implementation didn't finish; see $dir\impl.log"; continue }
        foreach ($e in ($log | Where-Object { $_ -match 'inferring latch|Synth 8-327\]' })) { Fail "implementation: $e" }
        $seen = @{}
        foreach ($w in ($log | Where-Object { $_ -cmatch '^WARNING' })) {
            $known = @($expected) + @($ph.expected) | Where-Object { $_ -and $w -match $_.re } | Select-Object -First 1
            if ($known) { $seen[$known.why] = 1 } else { Fail "implementation: $w" }
        }
        foreach ($k in $seen.Keys) { "  expected: $k" }

        # every port on the ball and at the level the XDC gives it. The controller's own XDC has what's in its .prj.
        $want = @{}
        foreach ($l in ($ph.xdc | ForEach-Object { Get-Content (Join-Path $PSScriptRoot $_) })) {
            if ($l -match '^\s*set_property\s+-dict\s+\{PACKAGE_PIN\s+(\w+)\s+IOSTANDARD\s+(\w+)[^}]*\}\s+\[get_ports\s+\{([^}]+)\}\]') { $want[$matches[3]] = "$($matches[1]) $($matches[2])" }
        }
        if ($ph.controller) {
            foreach ($l in (Get-Content (Join-Path $PSScriptRoot "$($ph.controller).prj"))) {
                if ($l -match '<Pin .*IOSTANDARD="(\w+)" PADName="(\w+)".* name="(ddr3_[^"]+)"') { $want[$matches[3]] = "$($matches[2]) $($matches[1])" }
            }
        }
        $placed = @{}
        foreach ($l in (Get-Log (Join-Path $dir 'ports.txt'))) { $f = $l -split ' ', 2; $placed[$f[0]] = $f[1] }
        foreach ($p in $want.Keys) { if ($placed[$p] -ne $want[$p]) { Fail "port $p is on '$($placed[$p])', the XDC says $($want[$p])" } }
        foreach ($p in $placed.Keys) { if (-not $want.ContainsKey($p)) { Fail "port $p isn't in the XDC" } }

        foreach ($r in @(@{ file = 'drc.rpt'; name = 'DRC'; known = @($ph.drc) }, @{ file = 'methodology.rpt'; name = 'methodology'; known = @($ph.method) + @($expectedMethod) })) {
            $found = Get-Findings (Join-Path $dir $r.file)
            if (-not (Test-Path (Join-Path $dir $r.file))) { Fail "no $($r.file)" }
            foreach ($l in (Get-Log (Join-Path $dir $r.file))) {
                if ($l -notmatch '^\|\s*([A-Z0-9]+-\d+)\s*\|.*\|\s*(\d+)\s*\|\s*$') { continue }
                $id = $matches[1]; $count = [int]$matches[2]
                $known = $r.known | Where-Object { $_ -and $_.id -eq $id } | Select-Object -First 1
                if (-not $known) { Fail "$($r.name) $($l -replace '\s+', ' ')"; continue }
                if ($known.inside) {
                    $there = @($found[$id] | Where-Object { $_ -match $known.inside }).Count
                    if ($there -ne $count) { Fail "$($r.name) $id`: only $there of $count name '$($known.inside)'; see $dir\$($r.file)"; continue }
                }
                "  expected: $id, $($known.why)"
            }
        }
        foreach ($r in (Get-Log (Join-Path $dir 'cdc.rpt') | Where-Object { $_ -match '^CDC-\d+\s+(Critical|Warning)\s' })) {
            $known = @($expectedCdc) + @($ph.cdc) | Where-Object { $_ -and $r -match $_.re } | Select-Object -First 1
            if ($known) { "  expected: $($known.why)" } else { Fail "clock crossing: $($r -replace '\s+', ' ')" }
        }

        $util = Get-Log (Join-Path $dir 'util.rpt')
        $luts = ($util | Where-Object { $_ -match '^\|\s*Slice LUTs\*?\s*\|' } | Select-Object -First 1) -replace '^\|\s*Slice LUTs\*?\s*\|\s*(\d+).*$', '$1'
        $ffs  = ($util | Where-Object { $_ -match '^\|\s*Slice Registers\s*\|' } | Select-Object -First 1) -replace '^\|\s*Slice Registers\s*\|\s*(\d+).*$', '$1'
        $rams = ($util | Where-Object { $_ -match '^\|\s*Block RAM Tile\s*\|' } | Select-Object -First 1) -replace '^\|\s*Block RAM Tile\s*\|\s*([\d.]+).*$', '$1'
        # worst setup, hold and pulse-width slack: as built, and at speed grade -1
        $worst = @{}
        foreach ($r in @('timing.rpt') + $(if (-not $ph.onePart) { 'timing_slow.rpt' })) {
            $timing = Get-Log (Join-Path $dir $r)
            for ($i = 0; $i -lt $timing.Count; $i++) {
                if ($timing[$i] -match '^\s*WNS\(ns\)\s+TNS\(ns\)') {
                    $vals = ($timing[$i + 2].Trim() -split '\s+')
                    if (-not ($vals[0], $vals[4], $vals[8] | Where-Object { $_ -notmatch '^-?\d+(\.\d+)?$' })) { $worst[$r] = [double[]]($vals[0], $vals[4], $vals[8]) }
                    break
                }
            }
            if (-not $worst[$r]) { Fail "no worst slack in $dir\$r"; continue }
            for ($i = 0; $i -lt 3; $i++) { if ($worst[$r][$i] -lt 0) { Fail "$r`: worst $(('setup', 'hold', 'pulse-width')[$i]) slack $($worst[$r][$i]) ns" } }
        }
        if ($ph.onePart) { "  $($ph.onePart)" }
        elseif (-not ($timing | Where-Object { $_ -match '^\|\s*Speed File\s*:\s*-1\s' })) { Fail 'timing_slow.rpt is not for speed grade -1' }
        # Every check_timing count must be 0, apart from the slow pins and the HDMI pairs, which hdmi_test.xdc
        # leaves out on purpose (false paths). (The report lists each check twice.)
        $ctSeen = @{}; $noDelay = $false
        foreach ($l in (Get-Log (Join-Path $dir 'check_timing.rpt'))) {
            if ($noDelay -and $l -match '^\s*(\S+)\s*$') { if ($matches[1] -notmatch "^($($ph.untimed))$") { Fail "check_timing: $($matches[1]) has no delay" }; continue }
            $noDelay = $l -match '^\s*There (is|are) [1-9]\d* .*(input|output) delay' -and $l -notmatch 'false path constraint'
            if ($noDelay -and -not $ph.untimed) { Fail "check_timing: $($l.Trim())" }
            if ($l -match '^\s*\d+\.\s+checking\s+(\w+)\s+\((\d+)\)') {
                $check = $matches[1]; $count = [int]$matches[2]
                if ($count -gt 0 -and $check -notin 'no_input_delay', 'no_output_delay' -and -not $ctSeen.ContainsKey($check)) {
                    $ctSeen[$check] = $true
                    Fail "check_timing: $check ($count); see $dir\check_timing.rpt"
                }
            }
        }
        '  {0,-42} {1,10} {2,10}' -f 'worst slack, ns', 'setup', 'hold'
        foreach ($l in (Get-Log (Join-Path $dir 'clock_slack.txt'))) { $f = $l -split '\|'; '  {0,-42} {1,10} {2,10}' -f $f[0], $f[1], $f[2] }
        foreach ($f in "$($ph.name).bit", "$($ph.name).bin") { if (-not (Test-Path (Join-Path $dir $f))) { Fail "no $f" } }
        if ($worst['timing.rpt'])      { '  {0,-42} {1,10:0.000} {2,10:0.000}' -f 'all of it', $worst['timing.rpt'][0], $worst['timing.rpt'][1] }
        if ($worst['timing_slow.rpt']) { '  {0,-42} {1,10:0.000} {2,10:0.000}' -f 'all of it, at speed grade -1', $worst['timing_slow.rpt'][0], $worst['timing_slow.rpt'][1] }
        'implementation: {0} ports placed as the XDC says; {1} LUTs, {2} flip-flops, {3} block RAMs ({4} s)' -f $placed.Count, $luts, $ffs, $rams, $buildJob.seconds
        "bitstream: $(Join-Path $dir "$($ph.name).bin")"
    }
}

if ($problems.Count) { "FAIL: $($problems.Count) problem(s). The logs are in $WorkDir"; exit 1 }
"PASS. The logs are in $WorkDir"
exit 0
