<#
.SYNOPSIS
    Makes the five data files for phase 3's graphics test: palette.hex, gfx_page.hex, gfx_fields.hex,
    pointer_image.hex and pointer_colours.hex.

.DESCRIPTION
    Revision 2, 18 Dec 2026: the key p on the report, and the mouse pointer's two files (docs/VideoAccel.md 3).
    palette.hex          The palette at power-up: 256 longwords, 0x00RRGGBB, entry i being the colour RRRGGGBB
                         (docs/VideoCard.md 8.2).
    gfx_page.hex         Text memory, 32,768 longwords (7.2). Rows 0-24 are the report, the rest is empty.
    gfx_fields.hex       Where player_report.v writes its numbers: 64 entries of 24 bits. Its header explains them.
    pointer_image.hex    The pointer's picture at power-up: 512 longwords, 64 rows of 8, each with 8 pixels of 4 bits,
                         the left one in bits 31-28. An arrow in black (1) and white (2), a bar of the other twelve
                         colours (3-14), and a square that turns what's under it over (15). The rest is 0, which
                         lets the screen show through.
    pointer_colours.hex  Its 16 colours, 0x00RRGGBB: 1 black, 2 white, 3-14 round the colour wheel. 0 and 15 aren't
                         used.
    The report below holds its fields as [name:width]. Each name is in $sources. All the files go next to this
    script, or into -OutDir. Vivado's $readmemh reads them.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File fpga\video\gen-gfx-data.ps1
#>
param([string]$OutDir = $PSScriptRoot)
$ErrorActionPreference = 'Stop'

# ---- The palette ----
$sb = New-Object System.Text.StringBuilder
for ($i = 0; $i -lt 256; $i++) {
    $r = $i -shr 5; $g = ($i -shr 2) -band 7; $b = $i -band 3
    $rgb = (($r * 73) -shr 1), (($g * 73) -shr 1), ($b * 85)            # three bits, or two, over and over
    [void]$sb.Append(('00{0:x2}{1:x2}{2:x2}' -f $rgb)).Append("`n")
}
[System.IO.File]::WriteAllText((Join-Path $OutDir 'palette.hex'), $sb.ToString())

# ---- The report ----
# how: 0 decimal, 1 decimal with two places, 2 hexadecimal, 3 decimal with leading zeros
$sources = @{
    ready = 32, 0;  now = 33, 0;  top = 34, 0;  h = 35, 0;  m = 36, 3;  s = 37, 3;  rounds = 38, 0;  wrong = 39, 0
    at = 40, 2;  got = 41, 2;  want = 42, 2
}
for ($i = 0; $i -lt 7; $i++) {
    $sources["fetch$i"] = (4 * $i), 1;  $sources["read$i"] = (4 * $i + 1), 1
    $sources["late$i"] = (4 * $i + 2), 0;  $sources["frames$i"] = (4 * $i + 3), 0
}
$screens = 'this report', '640 x 480, 8 bits', '640 x 480, 16 bits', '800 x 600, 8 bits', '800 x 600, 16 bits',
           '1024 x 768, 8 bits', '1024 x 768, 16 bits'
$table = for ($i = 0; $i -lt 7; $i++) {         # text fetches no lines, so none of them can be late
    $fetch, $late = if ($i) { "[fetch${i}:6]", "[late${i}:10]" } else { '     -', '         -' }
    "  $i  " + $screens[$i].PadRight(26) + $fetch + ' ' * 7 + "[read${i}:6]" + ' ' * 3 + "[frames${i}:10]" + ' ' * 3 + $late
}
$page = @(
    ' Roscoe video card, phase 3: DDR3 and graphics',
    '',
    '  DDR3 ready after [ready:8] us                 The FPGA: [now:3] C, at most [top:3] C',
    '  Running for      [h:4]:[m:2]:[s:2]',
    '',
    '  Memory test      [rounds:10] rounds',
    '                   [wrong:10] wrong longwords',
    '    The first: at 50[at:6] it read [got:8], not [want:8]',
    '',
    '                             the longest, in us              frames',
    '  Screen                   line fetch   68030 read        shown         late'
) + $table + @(
    '',
    '  The button: the next screen. Keys, over USB serial (2000000 baud, 8N1):',
    '    0 to 6  that screen                 s  scroll, or stop',
    '         r  send this report            c  clear the results',
    '         e  make a mistake, for the memory test to find',
    '         p  show the mouse pointer, or hide it'
)

# A colour is three digits from 0 to 7: red, green, blue.
function Get-Attribute([string]$fg, [string]$bg) {
    $c = foreach ($rgb in $fg, $bg) { [int]"$($rgb[0])" + 8 * [int]"$($rgb[1])" + 64 * [int]"$($rgb[2])" }
    [uint32]($c[0] * 256 + $c[1] * 131072)
}
$mem = New-Object 'uint32[]' 32768
$plain = Get-Attribute '666' '000'
for ($i = 0; $i -lt 32768; $i++) { $mem[$i] = [uint32]($plain + 32) }
$fields = @()
for ($row = 0; $row -lt $page.Count; $row++) {
    $text = $page[$row]
    $ink = switch ($row) { 0 { Get-Attribute '777' '014' } 9 { Get-Attribute '366' '000' } 10 { Get-Attribute '366' '000' } default { $plain } }
    if ($row -eq 0) { $text = $text.PadRight(80) }
    $col = 0
    while ($text.Length) {
        if ($text -match '^\[(\w+):(\d+)\]') {
            $name = $Matches[1]; $width = [int]$Matches[2]
            if (-not $sources.ContainsKey($name)) { throw "row ${row}: there's no number called $name" }
            $which, $how = $sources[$name]
            if ($width -gt $(if ($how -eq 2) { 8 } elseif ($how -eq 1) { 11 } else { 10 })) { throw "row ${row}: $name is too wide" }
            $fields += [uint32]($how * 4194304 + $which * 65536 + $width * 4096 + $col * 32 + $row)
            $sources.Remove($name)
            for ($i = 0; $i -lt $width; $i++) { $mem[128 * $row + $col + $i] = [uint32]((Get-Attribute '773' '000') + 32) }
            $col += $width
            $text = $text.Substring($Matches[0].Length)
        } else {
            $mem[128 * $row + $col] = [uint32]($ink + [int][char]$text[0])
            $col++
            $text = $text.Substring(1)
        }
    }
    if ($col -gt 80) { throw "row $row has $col columns" }
}
$left = @($sources.Keys | Where-Object { $_ -notin 'fetch0', 'late0' })
if ($left.Count) { throw "nothing shows $($left -join ', ')" }
if ($fields.Count -gt 63) { throw 'too many fields' }

[void]$sb.Clear()
foreach ($w in $mem) { [void]$sb.Append($w.ToString('x8')).Append("`n") }
[System.IO.File]::WriteAllText((Join-Path $OutDir 'gfx_page.hex'), $sb.ToString())
[void]$sb.Clear()
for ($i = 0; $i -lt 64; $i++) { [void]$sb.Append($(if ($i -lt $fields.Count) { $fields[$i].ToString('x6') } else { '000000' })).Append("`n") }
[System.IO.File]::WriteAllText((Join-Path $OutDir 'gfx_fields.hex'), $sb.ToString())

# ---- The mouse pointer ----
$arrow = @(                                     # B black, W white, the rest see-through
    'B',
    'BB',
    'BWB',
    'BWWB',
    'BWWWB',
    'BWWWWB',
    'BWWWWWB',
    'BWWWWWWB',
    'BWWWWWWWB',
    'BWWWWWWWWB',
    'BWWWWWWWWWB',
    'BWWWWWWBBBBB',
    'BWWWBWWB',
    'BWWBBWWB',
    'BWB  BWWB',
    'BB   BWWB',
    'B     BWWB',
    '      BWWB',
    '       BB'
)
$image = New-Object 'int[,]' 64, 64
for ($y = 0; $y -lt $arrow.Count; $y++) {
    for ($x = 0; $x -lt $arrow[$y].Length; $x++) {
        $image[$y, $x] = switch ($arrow[$y][$x]) { 'B' { 1 } 'W' { 2 } default { 0 } }
    }
}
for ($y = 40; $y -lt 46; $y++) { for ($x = 4; $x -lt 52; $x++) { $image[$y, $x] = 3 + [int][math]::Floor(($x - 4) / 4) } }
for ($y = 48; $y -lt 64; $y++) { for ($x = 48; $x -lt 64; $x++) { $image[$y, $x] = 15 } }
[void]$sb.Clear()
for ($y = 0; $y -lt 64; $y++) {
    for ($w = 0; $w -lt 8; $w++) {
        $l = [uint32]0
        for ($p = 0; $p -lt 8; $p++) { $l = [uint32]($l * 16 + $image[$y, (8 * $w + $p)]) }
        [void]$sb.Append($l.ToString('x8')).Append("`n")
    }
}
[System.IO.File]::WriteAllText((Join-Path $OutDir 'pointer_image.hex'), $sb.ToString())
$wheel = 'ff0000', 'ff8000', 'ffff00', '80ff00', '00ff00', '00ff80', '00ffff', '0080ff', '0000ff', '8000ff', 'ff00ff', 'ff0080'
[void]$sb.Clear()
foreach ($c in @('000000', '000000', 'ffffff') + $wheel + @('000000')) { [void]$sb.Append("00$c").Append("`n") }
[System.IO.File]::WriteAllText((Join-Path $OutDir 'pointer_colours.hex'), $sb.ToString())
"palette.hex, gfx_page.hex, gfx_fields.hex, pointer_image.hex and pointer_colours.hex are in $OutDir ($($fields.Count) numbers in the report)"
