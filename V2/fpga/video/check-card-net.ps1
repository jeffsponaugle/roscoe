<#
.SYNOPSIS
    Checks the video card's schematic: compares a netlist exported from DipTrace with card_net.csv, the card as
    docs\VideoCardPCB.md describes it.

.DESCRIPTION
    Export the netlist from DipTrace's schematic with File > Export > Netlist, in its KiCad form (the form of V4's
    schematic\RoscoeMainboardV4Final.net), then:
        powershell -ExecutionPolicy Bypass -File fpga\video\check-card-net.ps1 -Netlist <the .net file>
    It goes by what the parts are and what they connect to, not by their reference designators or the nets' names,
    so the schematic can number and name them as it likes. It finds:
      - the Br by its part, Card_BrWide_V2 (fpga\video\Card_BrWide.elixml);
      - the edge connector by its pins, A1-A31, B1-B31, C1-C18 and D1-D18;
      - the translators by their part names (LVTH162244, LVTH162245, and LVT125 or LVTH125), and which is which of
        a pair by what they connect to;
      - J1, J2, the pull-ups, the LEDs and the capacitors by what they connect to.
    Then it checks:
      - every net of card_net.csv: its pins all on one net of the schematic, and nothing else on that net but
        capacitors, pull-ups, LEDs and (on GND, +3V3 and +5V only) parts it doesn't know, such as mounting pads;
      - every pin that card_net.csv leaves open: on no net with anything else;
      - the translators' supply pins on the Pt's 3.3 V, the same net as the Br's +3V3 hole, never on the slot's +5 V;
      - one 10K pull-up to +3V3 on each of the eight enables and on D_DIR, and nothing else on them;
      - each LED in series with a resistor from its source (+3V3 for D1, LED_D2 for D2) to GND, pointing to GND;
      - the capacitors: 17 of 100 nF and 2 of 10 uF on +3V3, 1 of 100 uF on +5V (docs\VideoCard.md 13.1).
    It prints every fault, and "PASS" or "FAIL" last. It exits 1 on a fault.

.PARAMETER Netlist
    The netlist from DipTrace.
.PARAMETER Expected
    card_net.csv (gen-card-net.ps1), from this folder if left out.
#>
param(
    [Parameter(Mandatory = $true)][string]$Netlist,
    [string]$Expected
)
$ErrorActionPreference = 'Stop'
if (-not $Expected) { $Expected = Join-Path $PSScriptRoot 'card_net.csv' }     # Windows PowerShell 5.1 has no $PSScriptRoot up there
$faults = New-Object System.Collections.Generic.List[string]
function Fault([string]$m) { $faults.Add($m); Write-Host "FAULT: $m" }
function Info([string]$m) { Write-Host "  $m" }
function Short([object[]]$list, [int]$n = 6) { if ($list.Count -le $n) { $list -join ', ' } else { "$(($list | Select-Object -First $n) -join ', ') and $($list.Count - $n) more" } }

# ---- The netlist ----
$text = [System.IO.File]::ReadAllText((Resolve-Path $Netlist).Path)
$libPins = @{}                             # part -> @{ pin -> name }, from the netlist's libparts
foreach ($m in [regex]::Matches($text, '\(libpart \(lib "[^"]*"\) \(part "([^"]+)"\)(.*?)\n    \)', 'Singleline')) {
    $h = @{}; foreach ($p in [regex]::Matches($m.Groups[2].Value, '\(pin \(num "([^"]+)"\) \(name "([^"]*)"\)')) { $h[$p.Groups[1].Value] = $p.Groups[2].Value }
    $libPins[$m.Groups[1].Value] = $h
}
$comp = [ordered]@{}                       # ref -> @{ part; value; footprint; pins = @{ pin -> name } }
foreach ($m in [regex]::Matches($text, '\(comp\s+\(ref "([^"]+)"\)(.*?)\n    \)', 'Singleline')) {
    $b = $m.Groups[2].Value
    $f = @{}; foreach ($k in 'part', 'value', 'footprint') { $x = [regex]::Match($b, '\(' + $k + ' "([^"]*)"\)'); $f[$k] = if ($x.Success) { $x.Groups[1].Value } else { '' } }
    $pins = @{}; if ($libPins.ContainsKey($f.part)) { foreach ($k in $libPins[$f.part].Keys) { $pins[$k] = $libPins[$f.part][$k] } }
    $comp[$m.Groups[1].Value] = @{ part = $f.part; value = $f.value; footprint = $f.footprint; pins = $pins }
}
$nets = New-Object System.Collections.Generic.List[object]      # @{ name; nodes = list of "ref.pin" }
$netOf = @{}                                                    # "ref.pin" -> index into $nets
foreach ($m in [regex]::Matches($text, '\(net \(code "?\d+"?\) \(name "?([^")]*)"?\)(.*?)\n    \)', 'Singleline')) {
    $nodes = New-Object System.Collections.Generic.List[string]
    foreach ($n in [regex]::Matches($m.Groups[2].Value, '\(node \(ref "?([^")]+)"?\) \(pin "?([^")]+)"?\)(?: \(pinfunction "([^"]*)"\))?')) {
        $r = $n.Groups[1].Value; $pin = $n.Groups[2].Value
        if (-not $comp.Contains($r)) { $comp[$r] = @{ part = ''; value = ''; footprint = ''; pins = @{} } }
        if (-not $comp[$r].pins.ContainsKey($pin)) { $comp[$r].pins[$pin] = $n.Groups[3].Value }
        $k = "$r.$pin"
        if ($netOf.ContainsKey($k)) { Fault "the netlist puts $k on two nets: $($nets[$netOf[$k]].name) and $($m.Groups[1].Value)" }
        $netOf[$k] = $nets.Count
        $nodes.Add($k)
    }
    $nets.Add(@{ name = $m.Groups[1].Value; nodes = $nodes })
}
if (-not $comp.Count -or -not $nets.Count) { throw "$Netlist has no components or no nets: is it DipTrace's netlist in its KiCad form?" }
Write-Host "$Netlist`: $($comp.Count) parts, $($nets.Count) nets"
function NetIndex([string]$refPin) { if ($netOf.ContainsKey($refPin)) { $netOf[$refPin] } else { -1 } }
function Members([int]$i) { if ($i -lt 0) { @() } else { @($nets[$i].nodes) } }
function NetName([int]$i) { if ($i -lt 0) { 'no net' } else { "'$($nets[$i].name)'" } }
function Other([string]$r, [string]$p) { @($comp[$r].pins.Keys | Where-Object { $_ -ne $p })[0] }

# ---- What card_net.csv expects ----
$exp = @(Import-Csv (Resolve-Path $Expected).Path)
$ref = @{}                                  # role -> the schematic's ref
$pinMap = @{}                               # role -> @{ expected pin -> the schematic's pin }, for J1 turned round

# ---- Which part is which ----
function ByPart([string]$re) { @($comp.Keys | Where-Object { $comp[$_].part -match $re -or $comp[$_].value -match $re }) }
$br = @(ByPart '^Card_BrWide_V2$')
if ($br.Count -ne 1) { throw "the schematic has $($br.Count) Card_BrWide_V2 parts, not one (fpga\video\Card_BrWide.elixml)" }
$ref.BR = $br[0]
$edgePins = @($exp | Where-Object { $_.part -eq 'EDGE' } | ForEach-Object { $_.pin })
$edge = @($comp.Keys | Where-Object { $c = $comp[$_]; @($edgePins | Where-Object { $c.pins.ContainsKey($_) }).Count -ge 40 })
if ($edge.Count -ne 1) { throw "found $($edge.Count) parts with the slot's pins (A1-D18), not one" }
$ref.EDGE = $edge[0]

# a pair of translators: the order that puts more of their expected nets on the Br's or the edge's
function Score([string]$role, [string]$cand) {
    $s = 0
    foreach ($r in $exp | Where-Object { $_.part -eq $role -and $_.net }) {
        $i = NetIndex "$cand.$($r.pin)"
        if ($i -lt 0) { continue }
        foreach ($o in $exp | Where-Object { $_.net -eq $r.net -and $_.part -in 'BR', 'EDGE' }) {
            if ((NetIndex "$($ref[$o.part]).$($o.pin)") -eq $i) { $s++ }
        }
    }
    $s
}
foreach ($pair in @(@('LVTH162244', 'U_IN1', 'U_IN2'), @('LVTH162245', 'U_DAT1', 'U_DAT2'))) {
    $c = @(ByPart $pair[0])
    if ($c.Count -ne 2) {
        $near = @(ByPart ($pair[0] -replace '^LVTH162', '162?') | Where-Object { $_ -notin $c } | ForEach-Object { "$_ ($($comp[$_].part))" })
        Fault "the schematic has $($c.Count) $($pair[0]) parts, not two$(if ($near) { ". It has $(Short $near): the card needs 3.3 V parts with 5 V tolerant inputs, SN74$($pair[0])" })"
        continue
    }
    if ((Score $pair[1] $c[0]) + (Score $pair[2] $c[1]) -ge (Score $pair[1] $c[1]) + (Score $pair[2] $c[0])) { $ref[$pair[1]] = $c[0]; $ref[$pair[2]] = $c[1] }
    else { $ref[$pair[1]] = $c[1]; $ref[$pair[2]] = $c[0] }
}
$c = @(ByPart 'LVTH?125')
if ($c.Count -ne 1) { Fault "the schematic has $($c.Count) LVTH125 parts, not one (U_OUT)$(if (@(ByPart '125').Count) { ": $(Short @(ByPart '125' | ForEach-Object { "$_ ($($comp[$_].part))" }))" })" } else { $ref.U_OUT = $c[0] }

# J1: the two-pin part between the Br's VCC_RAW hole and the slot's +5V; J2: the part on DBG0
$raw = ($exp | Where-Object { $_.part -eq 'BR' -and $_.pin_name -eq 'VCC_RAW' }).pin
$rawNet = NetIndex "$($ref.BR).$raw"
$fiveNet = NetIndex "$($ref.EDGE).A10"
$j1 = @(Members $rawNet | ForEach-Object { ($_ -split '\.')[0] } | Where-Object { $_ -ne $ref.BR } | Select-Object -Unique)
$j1 = @($j1 | Where-Object { $q = $_; $comp[$q].pins.Count -eq 2 -and @($comp[$q].pins.Keys | Where-Object { (NetIndex "$q.$_") -eq $fiveNet }).Count -eq 1 })
if ($rawNet -ge 0 -and $rawNet -eq $fiveNet) {
    Fault "the Br's VCC_RAW hole (pin $raw) is on the slot's +5V itself, $(NetName $fiveNet): J1 should be between them"
} elseif ($j1.Count -eq 1) {
    $ref.J1 = $j1[0]; $p = @($comp[$j1[0]].pins.Keys)
    $onRaw = @($p | Where-Object { (NetIndex "$($j1[0]).$_") -eq $rawNet })[0]
    $pinMap.J1 = @{ '2' = $onRaw; '1' = (Other $j1[0] $onRaw) }
} else { Fault "found $($j1.Count) two-pin parts between the Br's VCC_RAW hole (pin $raw) and the slot's +5V, not one (J1)" }
$dbg0 = ($exp | Where-Object { $_.part -eq 'BR' -and $_.net -eq 'DBG0' }).pin
$j2 = @(Members (NetIndex "$($ref.BR).$dbg0") | ForEach-Object { ($_ -split '\.')[0] } | Where-Object { $_ -ne $ref.BR } | Select-Object -Unique)
if ($j2.Count -eq 1) { $ref.J2 = $j2[0] } else { Fault "found $($j2.Count) parts on DBG0 besides the Br, not one (J2)" }
foreach ($k in 'EDGE', 'BR', 'U_IN1', 'U_IN2', 'U_DAT1', 'U_DAT2', 'U_OUT', 'J1', 'J2') {
    if ($ref.ContainsKey($k)) { Info ("{0,-7} is {1} ({2})" -f $k, $ref[$k], $(if ($comp[$ref[$k]].part) { $comp[$ref[$k]].part } else { 'no part name' })) }
}
$roleOf = @{}; foreach ($k in $ref.Keys) { $roleOf[$ref[$k]] = $k }

# ---- The other parts: resistors, capacitors and LEDs, by their parts' names or their designators ----
function IsRes([string]$r) { $c = $comp[$r]; -not $roleOf.ContainsKey($r) -and ($c.part -match '^RES|RESIST|^YC3[0-9]{2}' -or $c.footprint -match '^RES' -or ($c.pins.Count -eq 2 -and $r -match '^R\d')) }
function IsCap([string]$r) { $c = $comp[$r]; -not $roleOf.ContainsKey($r) -and ($c.part -match 'CAP' -or $c.footprint -match '^CAP' -or ($c.pins.Count -eq 2 -and $r -match '^C\d')) }
function IsLed([string]$r) { $c = $comp[$r]; -not $roleOf.ContainsKey($r) -and ($c.part -match 'LED' -or ($c.pins.Count -eq 2 -and @($c.pins.Values) -contains 'A' -and @($c.pins.Values) -contains 'K')) }
function Ohms([string]$r) {
    # the value, or a YC358's part number (YC358TJK-0710KL: 10K), in ohms
    $c = $comp[$r]
    $m = [regex]::Match($c.part, 'YC3\d\d[A-Z]*-?[A-Z]*-07(\d+)([RKM])(\d*)L')
    if (-not $m.Success) { $m = [regex]::Match($c.value, '^\s*(\d+)(?:\.(\d+))?\s*([RKM]?)(\d*)', 'IgnoreCase') ; if ($m.Success) { $int = $m.Groups[1].Value; $frac = "$($m.Groups[2].Value)$($m.Groups[4].Value)"; $u = $m.Groups[3].Value } }
    else { $int = $m.Groups[1].Value; $frac = $m.Groups[3].Value; $u = $m.Groups[2].Value }
    if (-not $m.Success) { return $null }
    $x = [double]::Parse("$int.$(if ($frac) { $frac } else { '0' })", [System.Globalization.CultureInfo]::InvariantCulture)
    switch ($u.ToUpper()) { 'K' { $x * 1e3 } 'M' { $x * 1e6 } default { $x } }
}
function OhmsText([string]$r) { $o = Ohms $r; if ($o -eq $null) { "'$($comp[$r].value)'" } elseif ($o -ge 1e3) { '{0:0.##}K' -f ($o / 1e3) } else { '{0:0.##}R' -f $o } }
$power = @{}
foreach ($n in 'GND', '+3V3', '+5V') {
    $r = $exp | Where-Object { $_.net -eq $n -and $_.part -in 'BR', 'EDGE' } | Select-Object -First 1
    $power[$n] = NetIndex "$($ref[$r.part]).$($r.pin)"
}

# ---- 1. Every expected net ----
$exactRows = @($exp | Where-Object { $_.check -eq 'exact' -and $ref.ContainsKey($_.part) })
function Actual($row) { $p = if ($pinMap.ContainsKey($row.part)) { $pinMap[$row.part][$row.pin] } else { $row.pin }; "$($ref[$row.part]).$p" }
$expectedAt = @{}; $label = @{}           # the schematic's "ref.pin" -> expected net ('' for open), and what it is
foreach ($row in $exactRows) {
    $a = Actual $row
    $expectedAt[$a] = $row.net
    $label[$a] = if ($row.pin_name -and $row.pin_name -ne $row.pin) { "$($row.part) $($row.pin_name)" } else { "$($row.part) pin $($row.pin)" }
}
$checked = 0
foreach ($g in $exactRows | Where-Object { $_.net } | Group-Object net) {
    $want = @($g.Group | ForEach-Object { Actual $_ })
    $groups = @($want | Group-Object { NetIndex $_ } | Sort-Object Count -Descending)
    if ($groups.Count -gt 1 -or [int]$groups[0].Name -lt 0) {
        $main = [int]$groups[0].Name
        if ($groups.Count -eq 1) { Fault "$($g.Name) is on no net: $(Short @($want | ForEach-Object { "$_ ($($label[$_]))" }))"; continue }
        $stray = @(foreach ($gg in $groups | Select-Object -Skip 1) { foreach ($m in $gg.Group) { "$m ($($label[$m])) on $(NetName ([int]$gg.Name))" } })
        Fault "$($g.Name) is split: $(Short $stray), and $(if ($groups[0].Count -eq 1) { "$($groups[0].Group[0]) ($($label[$groups[0].Group[0]]))" } else { "the other $($groups[0].Count)" }) on $(NetName $main)"
        continue
    }
    $i = [int]$groups[0].Name
    foreach ($m in $nets[$i].nodes) {
        if ($want -contains $m) { continue }
        $r = ($m -split '\.')[0]
        if ($expectedAt.ContainsKey($m)) {
            $should = if ($expectedAt[$m]) { "it should be on $($expectedAt[$m])" } else { 'it should be open' }
            Fault "$($g.Name) ($(NetName $i)) also has $m ($($label[$m])): $should"
        } elseif ((IsCap $r) -or (IsRes $r) -or (IsLed $r)) {
            # checked below
        } elseif ($i -in $power.Values) {
            Info "$($g.Name) also has $m ($($comp[$r].part)), a part the check doesn't know"
        } else {
            Fault "$($g.Name) ($(NetName $i)) also has $m ($($comp[$r].part)), a part the check doesn't know"
        }
    }
    $checked++
}
Info "$checked nets compared"

# ---- 2. Pins left open ----
foreach ($row in $exactRows | Where-Object { -not $_.net }) {
    $a = Actual $row; $i = NetIndex $a
    $others = @(Members $i | Where-Object { $_ -ne $a })
    if (-not $others.Count) { continue }
    if ($i -in $power.Values) { Fault "$a ($($label[$a])) should be open, and is on $(NetName $i)" }
    else { Fault "$a ($($label[$a])) should be open, and is on $(NetName $i) with $(Short $others)" }
}

# ---- 3. The supplies: the translators' VCC on the Pt's 3.3 V ----
if ($power['+3V3'] -eq $power['+5V'] -and $power['+3V3'] -ge 0) { Fault "the Pt's +3V3 and the slot's +5V are the same net, $(NetName $power['+5V'])" }
foreach ($row in $exactRows | Where-Object { $_.pin_name -eq 'VCC' }) {
    $i = NetIndex (Actual $row)
    if ($i -ne $power['+3V3']) {
        $why = if ($i -eq $power['+5V']) { "the slot's +5V: 5 V on a 3.3 V part" } elseif ($i -lt 0) { 'no net (in DipTrace the 16-bit parts keep VCC and GND in a part of their own, which has to be placed and wired)' } else { NetName $i }
        Fault "$($row.part) VCC ($(Actual $row)) is on $why, not the Pt's +3V3"
    }
}

# ---- 4. Pull-ups ----
foreach ($n in 'nBUF_EN', 'nD_OE0', 'nD_OE1', 'nD_OE2', 'nD_OE3', 'nACK_OE', 'nDEN_OE', 'nIRQ_OE', 'D_DIR') {
    $row = $exp | Where-Object { $_.part -eq 'BR' -and $_.net -eq $n }
    $i = NetIndex "$($ref.BR).$($row.pin)"
    $ups = @(); $bad = @()
    foreach ($m in Members $i) {
        $r, $p = $m -split '\.'
        if (-not (IsRes $r)) { continue }
        $c = $comp[$r]
        if ($c.pins.Count -eq 2) {
            $o = NetIndex "$r.$(Other $r $p)"
            if ($o -eq $power['+3V3']) { $ups += $r } else { $bad += "$r to $(NetName $o)" }
        } elseif ($c.pins.Count -eq 10) {
            # a bussed array, as the YC358: a resistor from each of pins 1-4 and 6-9 to the commons, 5 and 10
            if ($p -in '5', '10') { $bad += "$r's common, pin $p"; continue }
            $commons = @(@((NetIndex "$r.5"), (NetIndex "$r.10")) | Select-Object -Unique)
            if ($commons.Count -eq 1 -and $commons[0] -eq $power['+3V3']) { $ups += $r } else { $bad += "$r pin $p, with its commons on $(($commons | ForEach-Object { NetName $_ }) -join ' and ')" }
        } else { $bad += "$r ($($c.pins.Count) pins)" }
    }
    if ($ups.Count -ne 1) { Fault "$n has $($ups.Count) pull-ups to +3V3$(if ($ups) { " ($($ups -join ', '))" }), not one" }
    if ($bad.Count) { Fault "$n also has $($bad -join ', ')" }
    foreach ($u in $ups) { if ((Ohms $u) -ne 10000) { Fault "$n's pull-up $u is $(OhmsText $u), not 10K" } }
}

# ---- 5. The LEDs ----
$leds = @($comp.Keys | Where-Object { IsLed $_ })
$ledD2 = ($exp | Where-Object { $_.part -eq 'BR' -and $_.net -eq 'LED_D2' }).pin
foreach ($src in @(@('+3V3', $power['+3V3'], 'D1, the 3.3 V light'), @('LED_D2', (NetIndex "$($ref.BR).$ledD2"), 'D2, the FPGA''s light'))) {
    $si = $src[1]; $found = $null
    foreach ($d in $leds) {
        $pa = @($comp[$d].pins.Keys | Where-Object { $comp[$d].pins[$_] -eq 'A' })[0]
        $pk = @($comp[$d].pins.Keys | Where-Object { $comp[$d].pins[$_] -eq 'K' })[0]
        if (-not $pa) { $pa = '2'; $pk = '1' }     # LED_0805: 1 = K, 2 = A
        $ia = NetIndex "$d.$pa"; $ik = NetIndex "$d.$pk"
        # the resistor next to the source (source - R - A, K - GND) or next to GND (source - A, K - R - GND),
        # alone on the net between them
        foreach ($t in @(@($ia, $si, ($ik -eq $power.GND -and $ik -ge 0)), @($ik, $power.GND, ($ia -eq $si -and $ia -ge 0)))) {
            if (-not $t[2]) { continue }
            $mid = @(Members $t[0] | Where-Object { ($_ -split '\.')[0] -ne $d })
            if ($mid.Count -ne 1) { continue }
            $r, $p = $mid[0] -split '\.'
            if ((IsRes $r) -and $comp[$r].pins.Count -eq 2 -and (NetIndex "$r.$(Other $r $p)") -eq $t[1]) { $found = "$d with $r ($(OhmsText $r))" }
        }
        if ($found) { break }
    }
    if ($found) { Info "$($src[2]): $found" } else { Fault "no LED in series with a resistor from $($src[0]) to GND, its anode toward $($src[0]) ($($src[2]))" }
}

# ---- 6. Capacitors ----
function Farads([string]$v) {
    $m = [regex]::Match($v, '^\s*(\d+(?:\.\d+)?)\s*([pnuµm]?)F?', 'IgnoreCase')
    if (-not $m.Success) { return $null }
    $x = [double]::Parse($m.Groups[1].Value, [System.Globalization.CultureInfo]::InvariantCulture)
    switch ($m.Groups[2].Value.ToLower()) { 'p' { $x * 1e-12 } 'n' { $x * 1e-9 } 'u' { $x * 1e-6 } 'µ' { $x * 1e-6 } 'm' { $x * 1e-3 } default { $x } }
}
$caps = @{}
foreach ($r in @($comp.Keys | Where-Object { IsCap $_ })) {
    $ix = @($comp[$r].pins.Keys | ForEach-Object { NetIndex "$r.$_" })
    $rail = if ($ix -contains $power.GND -and $ix -contains $power['+3V3']) { '+3V3' } elseif ($ix -contains $power.GND -and $ix -contains $power['+5V']) { '+5V' } else { ($ix | ForEach-Object { NetName $_ }) -join ' to ' }
    $f = Farads $comp[$r].value
    $k = "$rail $(if ($f -eq $null) { "'$($comp[$r].value)'" } elseif ($f -ge 1e-6) { '{0:0.#} uF' -f ($f * 1e6) } else { '{0:0.#} nF' -f ($f * 1e9) })"
    $caps[$k] = 1 + [int]$caps[$k]
}
foreach ($k in $caps.Keys | Sort-Object) { Info "capacitors: $($caps[$k]) x $k" }
foreach ($want in @(@('+3V3', '100 nF', 17), @('+3V3', '10 uF', 2), @('+5V', '100 uF', 1))) {
    $have = [int]$caps["$($want[0]) $($want[1])"]
    if ($have -lt $want[2]) { Fault "$have capacitors of $($want[1]) on $($want[0]), not $($want[2])" }
}
foreach ($k in $caps.Keys) { if ($k -notmatch '^\+(3V3|5V) ') { Fault "$($caps[$k]) capacitors from $k" } }

# ---- 7. Parts it doesn't know ----
foreach ($r in $comp.Keys) {
    if ($roleOf.ContainsKey($r) -or (IsCap $r) -or (IsRes $r) -or (IsLed $r)) { continue }
    $on = @($comp[$r].pins.Keys | ForEach-Object { NetIndex "$r.$_" } | Where-Object { $_ -ge 0 -and @(Members $_).Count -gt 1 } | Select-Object -Unique)
    $off = @($on | Where-Object { $_ -notin $power.Values })
    if ($off.Count) { Fault "$r ($($comp[$r].part)) is on $(Short @($off | ForEach-Object { NetName $_ })): the card has no such part" }
    elseif ($on.Count) { Info "$r ($($comp[$r].part)) is on $(($on | ForEach-Object { NetName $_ }) -join ', ') only" }
}

if ($faults.Count) { "FAIL: $($faults.Count) faults"; exit 1 }
"PASS: the schematic's netlist is card_net.csv's, $checked nets, with the pull-ups, LEDs and capacitors in place"
