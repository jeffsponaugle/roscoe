<#
.SYNOPSIS
    Makes card_net.csv: every pin of the video card's parts with a fixed pinout, and the net on it. It's the
    schematic that docs\VideoCardPCB.md describes, in a form that check-card-net.ps1 compares a netlist with.

.DESCRIPTION
    The parts, by the names docs\VideoCardPCB.md gives them:
      EDGE    the slot's edge connector: Jeff's part EXP_BUS_EDGE_CARD (pattern 16BIT_ISA_EDGE), pins A1-A31, B1-B31,
              C1-C18 and D1-D18 as on V4's slots
      BR      the Br V2 Wide under the Pt: Card_BrWide_V2 from gen-card-diptrace.ps1, pins 1-136
      U_IN1, U_IN2    SN74LVTH162244DL; U_DAT1, U_DAT2 SN74LVTH162245DL; U_OUT  SN74LVTH125 (DipTrace's 74LVT125D)
      J1      the jumper in the Pt's +5 V (HDR-1x2)
      J2      the logic analyser's header (LOGICA, as V4's U71)
      RN1, R1, R2, R3, D1, D2   the pull-ups and the two LEDs. Their pins can go in other orders: the "check"
              column says "rule" for them, and check-card-net.ps1 checks what matters instead.
    The capacitors aren't listed: check-card-net.ps1 counts them on each supply.

    It takes:
      - card_pins.csv (gen-card-pins.ps1) for the Br's holes, and which translator channel and slot pin each signal
        goes through. Its "via" column is read strictly: anything unexpected stops the script.
      - the translators' pinouts, from DipTrace's own library parts (read from its ic_logic_buffers library on
        17 Dec 2026): pad number for each pin name, including the "VCC & GND" section of the 16-bit parts.
      - V4's netlist for the slot: which of its pins V4 wires, and what to (SLOT1, U46).

    The nets on the slot side keep V4's names, except nEXP_IRQ3, which V4's netlist calls nEXP_INT2A (slot pin A24).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File fpga\video\gen-card-net.ps1
#>
param(
    [string]$Pins    = (Join-Path $PSScriptRoot 'card_pins.csv'),
    [string]$Netlist = (Join-Path $PSScriptRoot '..\..\schematic\RoscoeMainboardV4Final.net'),
    [string]$OutDir  = $PSScriptRoot
)
$ErrorActionPreference = 'Stop'

# ---- Pinouts: pin name -> pad, as DipTrace's library parts have them ----
function Pads([string]$list) { $h = [ordered]@{}; foreach ($e in ($list -split '\s+' | Where-Object { $_ })) { $k, $v = $e -split '='; $h[$k] = [int]$v }; $h }
$p244 = Pads '1OE=1 1Y1=2 1Y2=3 1Y3=5 1Y4=6 2Y1=8 2Y2=9 2Y3=11 2Y4=12 3Y1=13 3Y2=14 3Y3=16 3Y4=17 4Y1=19 4Y2=20 4Y3=22 4Y4=23
              4OE=24 3OE=25 4A4=26 4A3=27 4A2=29 4A1=30 3A4=32 3A3=33 3A2=35 3A1=36 2A4=37 2A3=38 2A2=40 2A1=41 1A4=43 1A3=44
              1A2=46 1A1=47 2OE=48'
$p245 = Pads '1DIR=1 1B1=2 1B2=3 1B3=5 1B4=6 1B5=8 1B6=9 1B7=11 1B8=12 2B1=13 2B2=14 2B3=16 2B4=17 2B5=19 2B6=20 2B7=22 2B8=23
              2DIR=24 2OE=25 2A8=26 2A7=27 2A6=29 2A5=30 2A4=32 2A3=33 2A2=35 2A1=36 1A8=37 1A7=38 1A6=40 1A5=41 1A4=43 1A3=44
              1A2=46 1A1=47 1OE=48'
$p125 = Pads '1OE=1 1A=2 1Y=3 2OE=4 2A=5 2Y=6 GND=7 3Y=8 3A=9 3OE=10 4Y=11 4A=12 4OE=13 VCC=14'
$gnd48 = 4, 10, 15, 21, 28, 34, 39, 45
$vcc48 = 7, 18, 31, 42
foreach ($h in $p244, $p245) { if ($h.Count -ne 36) { throw 'a 16-bit pinout is incomplete' } }

$rows = New-Object System.Collections.Generic.List[object]
$net = @{}                                       # "PART.pin" -> net, to catch a pin given two nets
function Row([string]$part, [string]$pin, [string]$name, [string]$n, [string]$check, [string]$note) {
    $k = "$part.$pin"
    if ($net.ContainsKey($k)) { throw "$k is given twice: '$($net[$k])' and '$n'" }
    $net[$k] = $n
    $rows.Add([pscustomobject][ordered]@{ part = $part; pin = $pin; pin_name = $name; net = $n; check = $check; note = $note })
}

# ---- The slot, from V4's netlist ----
$text = [System.IO.File]::ReadAllText((Resolve-Path $Netlist).Path)
$v4 = @{}                                        # slot pin -> V4's net
foreach ($n in [regex]::Matches($text, '\(net \(code "?\d+"?\) \(name "?([^")]+)"?\)(.*?)\n    \)', 'Singleline')) {
    foreach ($m in [regex]::Matches($n.Groups[2].Value, '\(node \(ref "?U46"?\) \(pin "?([^")]+)"?\)')) { $v4[$m.Groups[1].Value] = $n.Groups[1].Value }
}
if ($v4.Count -ne 86) { throw "V4's SLOT1 has $($v4.Count) pins wired, not 86" }
$slotNet = @{}                                   # slot pin -> the card's net
function SlotName([string]$v) { if ($v -eq 'nEXP_INT2A') { 'nEXP_IRQ3' } else { $v } }

# ---- The Br, and the translators beyond it, from card_pins.csv ----
$csv = @(Import-Csv (Resolve-Path $Pins).Path)
if ($csv.Count -ne 136) { throw "card_pins.csv has $($csv.Count) holes" }
$enables = [ordered]@{}
:hole foreach ($r in $csv) {
    $pin = $r.pin
    $hole = "$($r.header) hole $($r.hole) ('$($r.silkscreen)')"
    switch -Regex ($r.net) {
        '^GND$'            { Row 'BR' $pin 'GND' 'GND' 'exact' $hole; continue hole }
        '^\+3V3$'          { Row 'BR' $pin '+3V3' '+3V3' 'exact' "$hole, the Pt's 3.3 V: the card's 3.3 V supply"; continue hole }
        '^VCC \(RAW in\)$' { Row 'BR' $pin 'VCC_RAW' '+5V_PT' 'exact' "$hole, the Pt's 5 V in, from J1"; continue hole }
    }
    if (-not $r.dir) {
        $nm = switch -Regex ($r.net) { 'Au VBSEL_A' { 'VBSEL_A' } 'Au VBSEL_B' { 'VBSEL_B' } default { $r.net } }
        Row 'BR' $pin $nm '' 'exact' "$hole, open: $($r.roscoe_signal)"
        continue
    }
    Row 'BR' $pin $r.net $r.net 'exact' "$hole, FPGA ball $($r.fpga_ball), $($r.hdl_port)"
    $slot = ''
    if ($r.roscoe_signal) {
        if ($r.roscoe_signal -notmatch '^(\S+), slot pin ([A-D]\d+)$') { throw "pin $pin`: can't read '$($r.roscoe_signal)'" }
        $sp = $Matches[2]; $slot = SlotName $Matches[1]
        if ($v4[$sp] -ne $Matches[1]) { throw "pin $pin`: card_pins.csv puts $($Matches[1]) on slot pin $sp, V4's netlist has $($v4[$sp])" }
        $slotNet[$sp] = $slot
    }
    $via = $r.via
    switch -Regex ($via) {
        '^(U_IN[12]) SN74LVTH162244 (\d)A(\d) to (\d)Y(\d)$' {
            if ($Matches[2] -ne $Matches[4] -or $Matches[3] -ne $Matches[5]) { throw "pin $pin`: '$via' crosses channels" }
            $a = "$($Matches[2])A$($Matches[3])"; $y = "$($Matches[2])Y$($Matches[3])"
            Row $Matches[1] $p244[$a] $a $slot 'exact' 'from the slot'
            Row $Matches[1] $p244[$y] $y $r.net 'exact' 'to the FPGA'
            continue
        }
        '^(U_DAT[12]) SN74LVTH162245 (\d)B(\d) to (\d)A(\d)$' {
            if ($Matches[2] -ne $Matches[4] -or $Matches[3] -ne $Matches[5]) { throw "pin $pin`: '$via' crosses channels" }
            $b = "$($Matches[2])B$($Matches[3])"; $a = "$($Matches[2])A$($Matches[3])"
            Row $Matches[1] $p245[$a] $a $slot 'exact' 'the slot side: its outputs have the 22 ohm'
            Row $Matches[1] $p245[$b] $b $r.net 'exact' 'the FPGA side'
            continue
        }
        '^U_IN1 and U_IN2: all eight OE; 10K pull-up \(RN1\)$' {
            foreach ($u in 'U_IN1', 'U_IN2') { foreach ($o in '1OE', '2OE', '3OE', '4OE') { Row $u $p244[$o] $o $r.net 'exact' 'high: off' } }
            $enables[$r.net] = 1; continue
        }
        '^U_DAT1 and U_DAT2: 1DIR and 2DIR, high from A \(the slot\) to B; 10K pull-up \(R1\)$' {
            foreach ($u in 'U_DAT1', 'U_DAT2') { foreach ($o in '1DIR', '2DIR') { Row $u $p245[$o] $o $r.net 'exact' 'high: from the slot to the FPGA' } }
            continue
        }
        '^(U_DAT[12]) ([12])OE \(EXP_D\d+-D\d+\); 10K pull-up \(RN1\)$' {
            Row $Matches[1] $p245["$($Matches[2])OE"] "$($Matches[2])OE" $r.net 'exact' 'high: off'
            $enables[$r.net] = 1; continue
        }
        '^U_OUT SN74LVTH125 ([12])A to ([12])Y$' {
            Row 'U_OUT' $p125["$($Matches[1])A"] "$($Matches[1])A" $r.net 'exact' 'from the FPGA'
            Row 'U_OUT' $p125["$($Matches[2])Y"] "$($Matches[2])Y" $slot 'exact' 'to the slot'
            continue
        }
        '^U_OUT ([12])OE; 10K pull-up \(RN1\)$' {
            Row 'U_OUT' $p125["$($Matches[1])OE"] "$($Matches[1])OE" $r.net 'exact' 'high: off'
            $enables[$r.net] = 1; continue
        }
        '^U_OUT 3OE, with 3A on GND, to 3Y; 10K pull-up \(RN1\)$' {
            Row 'U_OUT' $p125['3OE'] '3OE' $r.net 'exact' 'low: the interrupt line low'
            Row 'U_OUT' $p125['3A'] '3A' 'GND' 'exact' 'so that the gate pulls low when it is on'
            Row 'U_OUT' $p125['3Y'] '3Y' $slot 'exact' 'to the slot: open-drain in effect'
            $enables[$r.net] = 1; continue
        }
        '^D2, through its resistor to GND$' { continue }
        '^J2 pin (\d+) \(D(\d+)\)$' { Row 'J2' $Matches[1] "D$($Matches[2])" $r.net 'exact' ''; continue }
        default { throw "pin $pin`: can't read '$via'" }
    }
}
if ($enables.Count -ne 8) { throw "$($enables.Count) enables, not 8" }

# ---- The translators' supplies, U_OUT's spare gate, and the pins nothing else uses ----
foreach ($u in 'U_IN1', 'U_IN2', 'U_DAT1', 'U_DAT2') {
    foreach ($g in $gnd48) { Row $u $g 'GND' 'GND' 'exact' '' }
    foreach ($v in $vcc48) { Row $u $v 'VCC' '+3V3' 'exact' 'the Pt''s 3.3 V, never the slot''s 5 V' }
}
Row 'U_OUT' $p125['GND'] 'GND' 'GND' 'exact' ''
Row 'U_OUT' $p125['VCC'] 'VCC' '+3V3' 'exact' 'the Pt''s 3.3 V, never the slot''s 5 V'
Row 'U_OUT' $p125['4A'] '4A' 'GND' 'exact' 'the spare gate'
Row 'U_OUT' $p125['4OE'] '4OE' '+3V3' 'exact' 'the spare gate, off'
Row 'U_OUT' $p125['4Y'] '4Y' '' 'exact' 'the spare gate'
foreach ($u in 'U_IN1', 'U_IN2') { foreach ($k in $p244.Keys) { if (-not $net.ContainsKey("$u.$($p244[$k])")) { throw "$u $k has no net" } } }
foreach ($u in 'U_DAT1', 'U_DAT2') { foreach ($k in $p245.Keys) { if (-not $net.ContainsKey("$u.$($p245[$k])")) { throw "$u $k has no net" } } }

# ---- The slot's edge connector ----
$power = @{ A10 = '+5V'; B10 = '+5V'; C14 = '+5V'; D14 = '+5V'; A16 = 'GND'; B16 = 'GND'; C5 = 'GND'; D5 = 'GND' }
foreach ($row in @(@('A', 31), @('B', 31), @('C', 18), @('D', 18))) {
    for ($i = 1; $i -le $row[1]; $i++) {
        $sp = "$($row[0])$i"
        $v = if ($v4.ContainsKey($sp)) { $v4[$sp] } else { '' }
        if ($power.ContainsKey($sp)) {
            $want = if ($power[$sp] -eq '+5V') { '5V' } else { 'GND' }
            if ($v -ne $want) { throw "slot pin $sp is $v on V4, not $want" }
            Row 'EDGE' $sp $v $power[$sp] 'exact' $(if ($power[$sp] -eq '+5V') { 'the slot''s +5 V: J1 and the 100 uF only' } else { '' })
        } elseif ($slotNet.ContainsKey($sp)) {
            Row 'EDGE' $sp $v $slotNet[$sp] 'exact' ''
        } else {
            $why = if ($v) { "open: V4 has $v here" } else { 'open: V4 leaves it unconnected' }
            Row 'EDGE' $sp $v '' 'exact' $why
        }
    }
}

# ---- J1, J2, and the parts whose pins can go in another order ----
Row 'J1' 1 'P1' '+5V' 'exact' 'the slot''s +5 V'
Row 'J1' 2 'P2' '+5V_PT' 'exact' 'to the Pt (the Br''s hole marked R)'
Row 'J2' 1 '5V' '' 'exact' 'open, as on V4'
Row 'J2' 2 'CLK2' '' 'exact' 'open'
Row 'J2' 3 'CLK1' '' 'exact' 'open'
Row 'J2' 20 'GND' 'GND' 'exact' ''
$k = 0
foreach ($p in 1, 2, 3, 4, 6, 7, 8, 9) { Row 'RN1' $p "$p" @($enables.Keys)[$k] 'rule' 'any of the eight enables, each on one pin'; $k++ }
Row 'RN1' 5 '5' '+3V3' 'rule' 'common'
Row 'RN1' 10 '10' '+3V3' 'rule' 'common'
Row 'R1' 1 '1' 'D_DIR' 'rule' '10K'
Row 'R1' 2 '2' '+3V3' 'rule' '10K'
Row 'R2' 1 '1' '+3V3' 'rule' 'D1''s resistor'
Row 'R2' 2 '2' 'LED1' 'rule' ''
Row 'D1' 2 'A' 'LED1' 'rule' 'on while the Pt''s 3.3 V is up'
Row 'D1' 1 'K' 'GND' 'rule' ''
Row 'R3' 1 '1' 'LED_D2' 'rule' 'D2''s resistor'
Row 'R3' 2 '2' 'LED2' 'rule' ''
Row 'D2' 2 'A' 'LED2' 'rule' 'on while the FPGA drives LED_D2 high'
Row 'D2' 1 'K' 'GND' 'rule' ''
foreach ($u in 'J2') { for ($p = 1; $p -le 20; $p++) { if (-not $net.ContainsKey("J2.$p")) { throw "J2 pin $p has no row" } } }

$rows | Export-Csv -NoTypeInformation -Encoding ASCII -Path (Join-Path $OutDir 'card_net.csv')
$nets = @($rows | Where-Object { $_.net } | Group-Object net)
"card_net.csv is in $OutDir`: $($rows.Count) pins, $(@($rows | Where-Object { -not $_.net }).Count) of them open, on $($nets.Count) nets"
