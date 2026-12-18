<#
.SYNOPSIS
    Makes card_pins.csv: every hole of the Br V2 Wide under the video card's Pt, with the FPGA's ball and port on it,
    the net on the card, and where that goes: a translator's channel, and the slot pin beyond it.

.DESCRIPTION
    The columns are those of fpga\BrWide_pinlist.csv, V4's list for its Au, so that V4's DipTrace scripts can make the
    card's Br part from it (docs\VideoCard.md 13.2):
        powershell -ExecutionPolicy Bypass -File fpga\gen-diptrace.ps1 -PinList fpga\video\card_pins.csv -Mount Upright
            -Out fpga\video\Card_BrWide.libxml -PartName Card_BrWide_V2 -LibName 'Roscoe Video Card Br Wide'
            -Board 'the Roscoe video card'
    "au_pin" is then the Pt's pin on its bottom connectors, and "au_net" the Pt's name for it (bank, pair and side).

    It takes:
      - the holes, their labels and their positions from fpga\BrWide_pinlist.csv. The Br is the same board under
        either FPGA board, and the Pt's bottom connectors carry the same pins as the Au's.
      - the Pt's balls from the table below, which came from Alchitry's schematic of the Pt and was checked against
        Vivado's package data for the XC7A100T in FGG484 on 17 Dec 2026. check-video.ps1 checks the banks and pairs
        again in every build. The 20 other holes of the A and B rows, B51-B78 in fours, are the FPGA's transceiver
        pins (bank 216), from the same check: the card leaves them open, and the list says so in place of V4's
        signals there.
      - the slot's pins from the mainboard's netlist, schematic\RoscoeMainboardV4Final.net (SLOT1, U46).
    The balls must be card.xdc's: check-video.ps1 compares them.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File fpga\video\gen-card-pins.ps1
#>
param(
    [string]$Holes   = (Join-Path $PSScriptRoot '..\BrWide_pinlist.csv'),
    [string]$Netlist = (Join-Path $PSScriptRoot '..\..\schematic\RoscoeMainboardV4Final.net'),
    [string]$OutDir  = $PSScriptRoot
)
$ErrorActionPreference = 'Stop'

# ---- The Pt's 92 I/O pins on its bottom connectors: pin, ball, and the Pt's net (bank, pair, side) ----
$pt = @{}
foreach ($e in @(
    'A3 AB1 34_L7_N',   'A4 AA3 34_L9_N',   'A5 AA1 34_L7_P',   'A6 Y3 34_L9_P',
    'A9 D16 16_L5_N',   'A10 A16 16_L9_N',  'A11 E16 16_L5_P',  'A12 A15 16_L9_P',
    'A15 A19 16_L17_N', 'A16 A21 16_L21_N', 'A17 A18 16_L17_P', 'A18 B21 16_L21_P',
    'A21 C20 16_L19_N', 'A22 D21 16_L23_N', 'A23 D20 16_L19_P', 'A24 E21 16_L23_P',
    'A27 B22 16_L20_N', 'A28 D22 16_L22_N', 'A29 C22 16_L20_P', 'A30 E22 16_L22_P',
    'A33 B13 16_L8_N',  'A34 A14 16_L10_N', 'A35 C13 16_L8_P',  'A36 A13 16_L10_P',
    'A39 C17 16_L12_N', 'A40 B18 16_L11_N', 'A41 D17 16_L12_P', 'A42 B17 16_L11_P',
    'A45 C19 16_L13_N', 'A46 D19 16_L14_N', 'A47 C18 16_L13_P', 'A48 E19 16_L14_P',
    'A51 F14 16_L1_N',  'A52 B16 16_L7_N',  'A53 F13 16_L1_P',  'A54 B15 16_L7_P',
    'A57 E17 16_L2_N',  'A58 F20 16_L18_N', 'A59 F16 16_L2_P',  'A60 F19 16_L18_P',
    'A63 E18 16_L15_N', 'A64 A20 16_L16_N', 'A65 F18 16_L15_P', 'A66 B20 16_L16_P',
    'A69 G22 16_L24_N', 'A70 C15 16_L3_N',  'A71 G21 16_L24_P', 'A72 C14 16_L3_P',
    'A75 D15 16_L6_N',  'A76 E14 16_L4_N',  'A77 D14 16_L6_P',  'A78 E13 16_L4_P',
    'B3 Y2 34_L4_N',    'B4 AB6 34_L20_N',  'B5 W2 34_L4_P',    'B6 AB7 34_L20_P',
    'B9 Y7 34_L23_N',   'B10 AB8 34_L22_N', 'B11 Y8 34_L23_P',  'B12 AA8 34_L22_P',
    'B15 AA6 34_L18_N', 'B16 AB5 34_L10_N', 'B17 Y6 34_L18_P',  'B18 AA5 34_L10_P',
    'B21 AB2 34_L8_N',  'B22 Y9 34_L24_N',  'B23 AB3 34_L8_P',  'B24 W9 34_L24_P',
    'B27 T6 34_L17_N',  'B28 W7 34_L19_N',  'B29 R6 34_L17_P',  'B30 V7 34_L19_P',
    'B33 V5 34_L16_N',  'B34 V8 34_L21_N',  'B35 U6 34_L16_P',  'B36 V9 34_L21_P',
    'B39 W4 34_L12_N',  'B40 AA4 34_L11_N', 'B41 V4 34_L12_P',  'B42 Y4 34_L11_P',
    'B45 T4 34_L13_N',  'B46 U5 34_L14_N',  'B47 R4 34_L13_P',  'B48 T5 34_L14_P',
    'C29 U1 34_L1_N',   'C30 W5 34_L15_N',  'C31 T1 34_L1_P',   'C32 W6 34_L15_P',
    'C33 R2 34_L3_N',   'C34 V3 34_L6_N',   'C35 R3 34_L3_P',   'C36 U3 34_L6_P')) {
    $f = $e -split ' '
    $pt[$f[0]] = @{ ball = $f[1]; net = $f[2]; bank = ($f[2] -split '_')[0] }
}
if ($pt.Count -ne 92) { throw "the Pt's table has $($pt.Count) pins, not 92" }
# ... and the 20 others on its A and B rows: the FPGA's transceiver pins, which aren't I/O. The card leaves them open.
$gtp = @{}
foreach ($e in @(
    'B51 E10 MGTREFCLK1N_216', 'B52 E6 MGTREFCLK0N_216', 'B53 F10 MGTREFCLK1P_216', 'B54 F6 MGTREFCLK0P_216',
    'B57 C7 MGTPTXN3_216',     'B58 C11 MGTPRXN1_216',   'B59 D7 MGTPTXP3_216',     'B60 D11 MGTPRXP1_216',
    'B63 A6 MGTPTXN2_216',     'B64 A10 MGTPRXN2_216',   'B65 B6 MGTPTXP2_216',     'B66 B10 MGTPRXP2_216',
    'B69 C5 MGTPTXN1_216',     'B70 C9 MGTPRXN3_216',    'B71 D5 MGTPTXP1_216',     'B72 D9 MGTPRXP3_216',
    'B75 A4 MGTPTXN0_216',     'B76 A8 MGTPRXN0_216',    'B77 B4 MGTPTXP0_216',     'B78 B8 MGTPRXP0_216')) {
    $f = $e -split ' '
    $gtp[$f[0]] = "$($f[2]), ball $($f[1])"
}

# ---- What the card puts on each: port, Pt pin, the net on the card, direction, the slot's net, and the part between ----
$use = New-Object System.Collections.Generic.List[object]
function Add-Use($port, $pin, $net, $dir, $slot, $via) { $use.Add(@{ port = $port; pin = $pin; net = $net; dir = $dir; slot = $slot; via = $via }) }
$aPins = 'A3', 'A4', 'A5', 'A6', 'B3', 'B4', 'B5', 'B6', 'B9', 'B10', 'B11', 'B12', 'B15', 'B16', 'B17', 'B18',
         'B21', 'B22', 'B23', 'B24', 'B27', 'B28', 'B29', 'B30'
for ($k = 0; $k -lt 24; $k++) {
    $chip = if ($k -lt 16) { 'U_IN1' } else { 'U_IN2' }
    $g = [int][math]::Floor(($k % 16) / 4) + 1; $b = $k % 4 + 1
    Add-Use "s_a[$k]" $aPins[$k] "S_A$k" 'in' "EXP_A$k" "$chip SN74LVTH162244 ${g}A$b to ${g}Y$b"
}
$ctl = @(('s_as_n', 'B33', 'nS_AS', 'nEXP_CPU_AS', '3A1 to 3Y1'), ('s_rw', 'B34', 'S_RW', 'EXP_RW', '3A2 to 3Y2'),
         ('s_siz[0]', 'B35', 'S_SIZ0', 'nEXP_CPU_SIZ0', '3A3 to 3Y3'), ('s_siz[1]', 'B36', 'S_SIZ1', 'nEXP_CPU_SIZ1', '3A4 to 3Y4'),
         ('s_vmem_n', 'B39', 'nS_VMEM', 'nEXP_VMEM_CS', '4A1 to 4Y1'), ('s_vio_n', 'B40', 'nS_VIO', 'nEXP_VIO_CS', '4A2 to 4Y2'),
         ('s_clk', 'B41', 'S_CLK', 'EBUS_CPU_CLK', '4A3 to 4Y3'), ('s_rst_n', 'B42', 'nS_RESET', 'nEXP_SYS_RESET', '4A4 to 4Y4'))
foreach ($c in $ctl) { Add-Use $c[0] $c[1] $c[2] 'in' $c[3] "U_IN2 SN74LVTH162244 $($c[4])" }
Add-Use 'buf_en_n' 'B45' 'nBUF_EN' 'out' '' 'U_IN1 and U_IN2: all eight OE; 10K pull-up (RN1)'
Add-Use 'led_d2' 'B46' 'LED_D2' 'out' '' 'D2, through its resistor to GND'
$dPins = 'A9', 'A10', 'A11', 'A12', 'A15', 'A16', 'A17', 'A18', 'A21', 'A22', 'A23', 'A24', 'A27', 'A28', 'A29', 'A30',
         'A33', 'A34', 'A35', 'A36', 'A39', 'A40', 'A41', 'A42', 'A45', 'A46', 'A47', 'A48', 'A51', 'A52', 'A53', 'A54'
for ($k = 0; $k -lt 32; $k++) {
    $chip = if ($k -lt 16) { 'U_DAT1' } else { 'U_DAT2' }
    $h = [int][math]::Floor(($k % 16) / 8) + 1; $b = $k % 8 + 1
    Add-Use "s_d[$k]" $dPins[$k] "S_D$k" 'io' "EXP_D$k" "$chip SN74LVTH162245 ${h}B$b to ${h}A$b"
}
Add-Use 'd_dir' 'A57' 'D_DIR' 'out' '' 'U_DAT1 and U_DAT2: 1DIR and 2DIR, high from A (the slot) to B; 10K pull-up (R1)'
Add-Use 'd_oe_n[0]' 'A58' 'nD_OE0' 'out' '' 'U_DAT1 1OE (EXP_D0-D7); 10K pull-up (RN1)'
Add-Use 'd_oe_n[1]' 'A59' 'nD_OE1' 'out' '' 'U_DAT1 2OE (EXP_D8-D15); 10K pull-up (RN1)'
Add-Use 'd_oe_n[2]' 'A60' 'nD_OE2' 'out' '' 'U_DAT2 1OE (EXP_D16-D23); 10K pull-up (RN1)'
Add-Use 'd_oe_n[3]' 'A63' 'nD_OE3' 'out' '' 'U_DAT2 2OE (EXP_D24-D31); 10K pull-up (RN1)'
Add-Use 'ack_o' 'A64' 'ACK_O' 'out' 'nEXP_ACK' 'U_OUT SN74LVTH125 1A to 1Y'
Add-Use 'ack_oe_n' 'A65' 'nACK_OE' 'out' '' 'U_OUT 1OE; 10K pull-up (RN1)'
Add-Use 'den_o' 'A66' 'DEN_O' 'out' 'nEXP_DATA_EN' 'U_OUT SN74LVTH125 2A to 2Y'
Add-Use 'den_oe_n' 'A69' 'nDEN_OE' 'out' '' 'U_OUT 2OE; 10K pull-up (RN1)'
Add-Use 'irq_oe_n' 'A70' 'nIRQ_OE' 'out' 'nEXP_INT2A' 'U_OUT 3OE, with 3A on GND, to 3Y; 10K pull-up (RN1)'
$jPins = 'B47', 'B48', 'C29', 'C31', 'C33', 'C35', 'C30', 'C32', 'C34', 'C36', 'A71', 'A72', 'A75', 'A76', 'A77', 'A78'   # DBG2-9 on L0-L7
# J2 is the LOGICA header, as V4's U71: pin 1 its 5 V (left open), 2 and 3 the clocks (open here), D15-D0 on pins 4-19,
# GND on 20. So DBGn is Dn, on pin 19 - n.
for ($k = 0; $k -lt 16; $k++) { Add-Use "dbg[$k]" $jPins[$k] "DBG$k" 'out' '' "J2 pin $(19 - $k) (D$k)" }
if ($use.Count -ne 92) { throw "$($use.Count) pins are used, not all 92" }
$taken = @{}
foreach ($u in $use) {
    if (-not $pt.ContainsKey($u.pin)) { throw "$($u.port): the Pt has no I/O pin $($u.pin) underneath" }
    if ($taken.ContainsKey($u.pin)) { throw "$($u.pin) is used twice: $($taken[$u.pin]) and $($u.port)" }
    $taken[$u.pin] = $u.port
}

# ---- The slot's pins, from the netlist ----
$text = [System.IO.File]::ReadAllText((Resolve-Path $Netlist).Path)
$slotPin = @{}
foreach ($n in [regex]::Matches($text, '\(net \(code "?\d+"?\) \(name "?([^")]+)"?\)(.*?)\n    \)', 'Singleline')) {
    foreach ($m in [regex]::Matches($n.Groups[2].Value, '\(node \(ref "?U46"?\) \(pin "?([^")]+)"?\)')) { $slotPin[$n.Groups[1].Value] = $m.Groups[1].Value }
}
foreach ($u in $use) {
    if ($u.slot -and -not $slotPin.ContainsKey($u.slot)) { throw "the netlist has no $($u.slot) on SLOT1 (U46)" }
}

# ---- The holes, as V4's list has them ----
$rows = @(Import-Csv (Resolve-Path $Holes).Path)
if ($rows.Count -ne 136) { throw "$Holes has $($rows.Count) holes, not 136" }
$byPin = @{}; foreach ($u in $use) { $byPin[$u.pin] = $u }
$out = foreach ($r in $rows) {
    $o = [ordered]@{ pin = $r.pin; header = $r.header; hole = $r.hole; silkscreen = $r.silkscreen; net = ''; au_pin = $r.au_pin
                     fpga_ball = ''; fpga_bank = ''; au_net = ''; hdl_port = ''; dir = ''; roscoe_signal = ''; via = ''
                     x_mm = $r.x_mm; y_mm = $r.y_mm; step_x = $r.step_x; step_y = $r.step_y }
    if ($byPin.ContainsKey($r.au_pin)) {
        $u = $byPin[$r.au_pin]; $p = $pt[$r.au_pin]
        $o.net = $u.net; $o.fpga_ball = $p.ball; $o.fpga_bank = $p.bank; $o.au_net = $p.net; $o.hdl_port = $u.port; $o.dir = $u.dir
        $o.roscoe_signal = if ($u.slot) { "$($u.slot), slot pin $($slotPin[$u.slot])" } else { '' }
        $o.via = $u.via
        $byPin.Remove($r.au_pin)
    } elseif ($r.au_pin -and $pt.ContainsKey($r.au_pin)) {
        throw "the Pt's $($r.au_pin) has no use"
    } elseif ($gtp.ContainsKey($r.au_pin)) {
        # V4's list has its own signals here: they're nothing to do with the card. gen-diptrace-symbol.ps1 makes the
        # name of the part's pin from the net.
        $o.net = "NC_$($r.au_pin)"; $o.au_net = $gtp[$r.au_pin]
        $o.roscoe_signal = "NC: one of the FPGA's transceiver pins (bank 216), which aren't I/O"
    } elseif ($r.au_pin -match '^[AB]\d+$') {
        throw "the Pt's $($r.au_pin) is in neither table"
    } else {
        # power, ground and the control holes, which the card doesn't use: as V4's list, apart from what it says
        $o.net = $r.net; $o.hdl_port = $r.hdl_port
        $o.roscoe_signal = switch -Regex ($r.net) {
            '^GND$'          { 'GND' }
            '^\+3V3$'        { "the Pt's 3.3 V: U_IN1, U_IN2, U_DAT1, U_DAT2, U_OUT and the pull-ups" }
            '^VCC \(RAW in\)' { '+5V from the slot, through J1 (3.3)' }
            '^VBSEL'         { 'NC: keeps bank 16 at 3.3 V' }
            '2\.5V'          { "NC: keeps bank 16 at 3.3 V. With a Pt it isn't a supply." }
            '^RESET$'        { "NC (the Pt's reset button)" }
            '^DONE$'         { 'NC' }
            '^PROGRAM_B$'    { 'NC' }
            default          { 'NC' }
        }
    }
    [pscustomobject]$o
}
if ($byPin.Count) { throw "no hole for $($byPin.Keys -join ', ')" }
$out | Export-Csv -NoTypeInformation -Encoding ASCII -Path (Join-Path $OutDir 'card_pins.csv')
"card_pins.csv is in $OutDir (92 I/O pins, $(@($out | Where-Object { $_.roscoe_signal -like '*slot pin*' }).Count) of them to the slot)"
