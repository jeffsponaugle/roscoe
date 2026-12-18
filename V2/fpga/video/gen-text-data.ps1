<#
.SYNOPSIS
    Makes the two data files for phase 2's text test: text_font.hex and text_page.hex.

.DESCRIPTION
    text_font.hex   Fonts 0-7 as 8,192 longwords: 16 bytes a character, 256 characters a font, the leftmost dot in
                    bit 7 (docs/VideoCard.md 7.6). They come from the archive in V2\fonts. Font 0 is IBM's
                    VGA8.F16. Font 7 has 8 lines, for the screen with 60 rows.
    text_page.hex   All 256 rows of text memory, 32,768 longwords (7.2). text_console.v shows these parts of it:
                      rows   0-24    80 x 25, the test page
                      rows  25-54    80 x 30
                      rows  55-91    100 x 37
                      rows  92-139   128 x 48
                      rows 140-199   80 x 60, in font 7
                      rows 200-224   80 x 25, the eight fonts
                      rows 225-247   numbered rows, to scroll through
                      rows 248-255   the status line's text for each of the eight screens
    Both files go next to this script, or into -OutDir. Vivado's $readmemh reads them.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File fpga\video\gen-text-data.ps1
#>
param(
    [string]$Archive = (Join-Path $PSScriptRoot '..\..\fonts\VGAfonts-20-11-25-NO-previews.zip'),
    [string]$OutDir  = $PSScriptRoot
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

# ---- Fonts ----
$fonts = @(
    @{ file = 'PC-IBM/VGA8.F16';     what = "IBM's VGA, built in" },
    @{ file = 'PC-IBM/ISO.F16';      what = 'IBM PC-DOS, ISO 9241' },
    @{ file = 'PC-IBM/PS2THIN1.F16'; what = 'IBM PS/2, thin' },
    @{ file = 'PC-IBM/PGC.F16';      what = 'IBM Professional Graphics' },
    @{ file = 'FATSCII.F16';         what = 'heavy' },
    @{ file = 'DOSV-437.F16';        what = 'after Japanese DOS/V' },
    @{ file = 'FM-T-437.F16';        what = 'after the FM Towns' },
    @{ file = 'PC-IBM/BIOS.F08';     what = "IBM PC BIOS, 8 lines high" }
)
$font = New-Object byte[] 32768
$zip = [System.IO.Compression.ZipFile]::OpenRead((Resolve-Path $Archive).Path)
try {
    for ($f = 0; $f -lt 8; $f++) {
        $entry = @($zip.Entries | Where-Object { $_.FullName -eq "FONTS/$($fonts[$f].file)" })
        if ($entry.Count -ne 1) { throw "$($fonts[$f].file) isn't in $Archive" }
        $lines = $entry[0].Length / 256
        if ($lines -ne 16 -and $lines -ne 8) { throw "$($fonts[$f].file) has $lines lines a character" }
        $reader = New-Object System.IO.BinaryReader($entry[0].Open())
        $bytes = $reader.ReadBytes([int]$entry[0].Length)
        $reader.Close()
        # every character starts on a 16-byte boundary, so an 8-line font leaves the other eight bytes 0
        for ($i = 0; $i -lt $bytes.Length; $i++) { $font[4096 * $f + 16 * [Math]::Floor($i / $lines) + $i % $lines] = $bytes[$i] }
    }
} finally { $zip.Dispose() }

# ---- Cells ----
# A colour is three digits from 0 to 7: red, green, blue.
$cp437 = [System.Text.Encoding]::GetEncoding(437)
$mem = New-Object 'uint32[]' 32768
function Get-Colour([string]$rgb) { [uint32]([int]"$($rgb[0])" + 8 * [int]"$($rgb[1])" + 64 * [int]"$($rgb[2])") }
function Get-Attribute([string]$fg, [string]$bg, [int]$f, [string]$flags) {
    $a = [uint32]((Get-Colour $fg) * 256 + (Get-Colour $bg) * 131072 + $f * 67108864)
    if ($flags -match 'b') { $a += [uint32]536870912 }          # bit 29, blink
    if ($flags -match 'i') { $a += [uint32]1073741824 }         # bit 30, invert
    if ($flags -match 'c') { $a += [uint32]2147483648 }         # bit 31, the cell's own cursor
    return [uint32]$a
}
function Put([int]$row, [int]$col, $text, [string]$fg = '666', [string]$bg = '000', [int]$f = 0, [string]$flags = '') {
    $bytes = if ($text -is [string]) { $cp437.GetBytes($text) } else { [byte[]]$text }
    if ($col + $bytes.Length -gt 128) { throw "row $row is too long: $text" }
    $a = Get-Attribute $fg $bg $f $flags
    for ($i = 0; $i -lt $bytes.Length; $i++) { $mem[128 * $row + $col + $i] = [uint32]($a + $bytes[$i]) }
}
$blank = [uint32]((Get-Attribute '666' '000' 0 '') + 32)
for ($i = 0; $i -lt 32768; $i++) { $mem[$i] = $blank }

# Box-drawing characters, by their codes in code page 437: single lines, then double
$h1 = [char]0x2500; $v1 = [char]0x2502; $tl1 = [char]0x250C; $tr1 = [char]0x2510; $bl1 = [char]0x2514; $br1 = [char]0x2518
$h2 = [char]0x2550; $v2 = [char]0x2551; $tl2 = [char]0x2554; $tr2 = [char]0x2557; $bl2 = [char]0x255A; $br2 = [char]0x255D


# ---- Rows 0-24: the test page ----
Put 0 0 ' Roscoe video card, phase 2: the text engine'.PadRight(80) '777' '014'
Put 0 72 '80 x 25' '773' '014'
Put 1 0 ("$tl2" + "$h2" * 78 + "$tr2") '266'
for ($r = 2; $r -le 23; $r++) { Put $r 0 "$v2" '266'; Put $r 79 "$v2" '266' }
Put 24 0 ("$bl2" + "$h2" * 78 + "$br2") '266'
Put 2 2 "All 256 characters of the built-in font, IBM's VGA:" '773'
for ($i = 0; $i -lt 256; $i++) { Put (3 + [Math]::Floor($i / 64)) (8 + $i % 64) ([byte[]]@($i)) '777' }
Put 8 2 'All 512 colours: green rises downwards, red and blue to the right:' '773'
for ($i = 0; $i -lt 512; $i++) { Put (9 + [Math]::Floor($i / 64)) (8 + $i % 64) ' ' '666' ('{0}{1}{2}' -f ([Math]::Floor($i / 8) % 8), [Math]::Floor($i / 64), ($i % 8)) }
Put 18 2 'normal'
Put 18 10 'inverted' '666' '000' 0 'i'
Put 18 20 'blinking' '666' '000' 0 'b'
Put 18 30 'a cell''s own cursor:'
Put 18 51 '_' '666' '000' 0 'c'
Put 18 54 'red' '711'; Put 18 58 'green' '171'; Put 18 64 'blue' '237'; Put 18 69 'on yellow' '000' '760'
Put 19 2 'The button: the next screen. Or type, over USB serial (115200 baud, 8N1).'
Put 20 2 '\0-\7 a screen    \c cursor    \s status line    \p type in it    \f font'
Put 21 2 '\u \d a row up, down   \a scroll by itself   \e erase   \b blank   \\ a \'
Put 22 2 '>' '773'

# ---- Pages that fill the larger screens: a line round the edge, rulers, and text to read ----
function Put-Page([int]$first, [int]$cols, [int]$rows, [string]$title, [int]$f) {
    $last = $first + $rows - 1
    Put $first 0 ("$tl1" + "$h1" * ($cols - 2) + "$tr1") '777' '000' $f
    Put $last  0 ("$bl1" + "$h1" * ($cols - 2) + "$br1") '777' '000' $f
    for ($r = 1; $r -lt $rows - 1; $r++) {
        Put ($first + $r) 0 "$v1" '777' '000' $f
        Put ($first + $r) ($cols - 1) "$v1" '777' '000' $f
        if ($r -eq $rows - 3) { continue }          # the prompt goes there
        Put ($first + $r) 1 ('{0,2}' -f ($r + 1)) '266' '000' $f
        Put ($first + $r) ($cols - 3) ('{0,2}' -f ($r + 1)) '266' '000' $f
    }
    # the columns, counted from 1: tens above units
    for ($c = 4; $c -lt $cols - 4; $c++) {
        if (($c + 1) % 10 -eq 0) { Put ($first + 1) $c ([string]([Math]::Floor(($c + 1) / 10) % 10)) '266' '000' $f }
        Put ($first + 2) $c ([string](($c + 1) % 10)) '266' '000' $f
    }
    Put ($first + 4) ([int][Math]::Floor(($cols - $title.Length) / 2)) $title '773' '000' $f
    $note = 'The white line should show on all four sides.'
    Put ($first + 5) ([int][Math]::Floor(($cols - $note.Length) / 2)) $note '666' '000' $f
    $words = 'The quick brown fox jumps over the lazy dog. 0123456789 (){}[]<> +-*/= #$%&@ Pack my box with five dozen liquor jugs. ' * 3
    $inks = '666', '777', '374', '276', '763', '745', '467', '555'
    for ($r = 7; $r -lt $rows - 5; $r++) {
        Put ($first + $r) 5 $words.Substring(($r * 7) % 40, $cols - 10) $inks[$r % 8] '000' $f
    }
    Put ($last - 3) 5 'The button goes on to the next screen. What you type appears here:' '666' '000' $f
    Put ($last - 2) 2 '>' '773' '000' $f
}
Put-Page  25  80 30 '80 x 30 at 640 x 480' 0
Put-Page  55 100 37 '100 x 37 at 800 x 600' 0
Put-Page  92 128 48 '128 x 48 at 1024 x 768' 0
Put-Page 140  80 60 '80 x 60 at 640 x 480, with a font of 8 lines' 7

# ---- Rows 200-224: the eight fonts ----
Put 200 0 ' Eight fonts from V2/fonts'.PadRight(80) '777' '014'
Put 201 1 'Font 0 is built into the card. The 68030 can load the other seven.'
for ($f = 0; $f -lt 8; $f++) {
    $r = 203 + 2 * $f + [int][Math]::Floor($f / 4)
    Put $r 1 ('{0}  {1,-20} {2}' -f $f, ($fonts[$f].file -replace '^.*/', ''), $fonts[$f].what) '366'
    Put ($r + 1) 4 'The quick brown fox jumps over the lazy dog. 0123456789 {}[]()<>#$%&@' '777' '000' $f
}
Put 222 2 '>' '773'

# ---- Rows 225-247 ----
for ($r = 225; $r -le 247; $r++) { Put $r 1 ("row $r of 256 in text memory. " + '.' * (($r * 5) % 40)) '353' }

# ---- Rows 248-255: the status line's text, black on light grey, with a clock in columns 70-77 ----
$status = @(
    ' 0  As a reset leaves it',
    ' 1  A status line. The cursor shows its six shapes.',
    ' 2  80 x 30 at 640 x 480',
    ' 3  100 x 37 at 800 x 600',
    ' 4  128 x 48 at 1024 x 768',
    ' 5  80 x 60 at 640 x 480, with a font of 8 lines',
    ' 6  Eight fonts',
    ' 7  Scrolling through 256 rows. This line stays put.'
)
for ($s = 0; $s -lt 8; $s++) {
    if ($status[$s].Length -gt 53) { throw "status line $s runs into the field for typing, at column 54" }
    $f = if ($s -eq 5) { 7 } else { 0 }
    Put (248 + $s) 0 $status[$s].PadRight(128) '666' '000' $f 'i'
    Put (248 + $s) 70 '00:00:00' '666' '000' $f 'i'
}

# ---- Write them ----
$sb = New-Object System.Text.StringBuilder
for ($i = 0; $i -lt 32768; $i += 4) { [void]$sb.Append(('{0:x2}{1:x2}{2:x2}{3:x2}' -f $font[$i], $font[$i + 1], $font[$i + 2], $font[$i + 3])).Append("`n") }
[System.IO.File]::WriteAllText((Join-Path $OutDir 'text_font.hex'), $sb.ToString())
[void]$sb.Clear()
foreach ($w in $mem) { [void]$sb.Append($w.ToString('x8')).Append("`n") }
[System.IO.File]::WriteAllText((Join-Path $OutDir 'text_page.hex'), $sb.ToString())
"text_font.hex and text_page.hex are in $OutDir"
