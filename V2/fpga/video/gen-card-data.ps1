<#
.SYNOPSIS
    Makes card_page.hex, what phase 4's card shows from power-up until the 68030 writes to its text memory.

.DESCRIPTION
    Revision 2, 18 Dec 2026: logic version 2, with the blitter and the mouse pointer (docs/VideoAccel.md).
    card_page.hex   Text memory, 32,768 longwords (docs/VideoCard.md 7.2). Rows 0-9 hold the banner, and every other
                    cell is a space, light grey on black: 0x0001B620, the BLANK of 7.4's example.
    The card uses phase 2's font (text_font.hex) and phase 3's palette (palette.hex) as they are. The file goes next to
    this script, or into -OutDir. Vivado's $readmemh reads it.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File fpga\video\gen-card-data.ps1
#>
param([string]$OutDir = $PSScriptRoot)
$ErrorActionPreference = 'Stop'

$page = @(
    ' Roscoe video card',
    '',
    '  Logic version 2, from phase 4 with the blitter and the pointer (18 Dec 2026)',
    '',
    '  Registers  0x3000_0500   "RVID" at 00, the version at 04, STATUS at 05',
    '  Memory     0x5000_0000   graphics, 14 MB; text from 0x50E0_0000',
    '  Blitter    0x50E5_0000   the mouse pointer at 0x50E5_0100',
    '',
    '  This page is part of the card''s bitstream. Nothing has written to the screen',
    '  since the card loaded. docs/VideoCard.md has the rest.'
)

# A colour is three digits from 0 to 7: red, green, blue.
function Get-Attribute([string]$fg, [string]$bg) {
    $c = foreach ($rgb in $fg, $bg) { [int]"$($rgb[0])" + 8 * [int]"$($rgb[1])" + 64 * [int]"$($rgb[2])" }
    [uint32]($c[0] * 256 + $c[1] * 131072)
}
$mem = New-Object 'uint32[]' 32768
$plain = Get-Attribute '666' '000'
for ($i = 0; $i -lt 32768; $i++) { $mem[$i] = [uint32]($plain + 32) }
for ($row = 0; $row -lt $page.Count; $row++) {
    $text = $page[$row]
    $ink = $plain
    if ($row -eq 0) { $text = $text.PadRight(80); $ink = Get-Attribute '777' '014' }
    if ($text.Length -gt 80) { throw "row $row has $($text.Length) columns" }
    for ($col = 0; $col -lt $text.Length; $col++) { $mem[128 * $row + $col] = [uint32]($ink + [int][char]$text[$col]) }
}

$sb = New-Object System.Text.StringBuilder
foreach ($w in $mem) { [void]$sb.Append($w.ToString('x8')).Append("`n") }
[System.IO.File]::WriteAllText((Join-Path $OutDir 'card_page.hex'), $sb.ToString())
"card_page.hex is in $OutDir"
