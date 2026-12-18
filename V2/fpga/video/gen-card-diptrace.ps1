<#
.SYNOPSIS
    Makes the video card's DipTrace part for the Br V2 Wide under its Pt: Card_BrWide.libxml, the footprint, and
    Card_BrWide.elixml, the symbol with the footprint attached. Both come from card_pins.csv.

.DESCRIPTION
    It runs V4's two scripts with the card's pin list and names, and leaves them as they are:
        fpga\gen-diptrace.ps1 -Mount Upright         the footprint, the Br silkscreen side up (docs\VideoCard.md 3.1)
        fpga\gen-diptrace-symbol.ps1 -ClockNet S_CLK the symbol: three parts, pins 1-136, named by card_pins.csv's nets
    Then it puts right what they say about the board on the Br. They were written for V4, where it's an Au; on the
    card it's a Pt, plugged into the Br's sockets from above, with the Hd on the Pt. So it changes:
      - the texts that speak of the Au, in the library's hint, the pattern's description, the symbol's hint and the
        assembly layer;
      - the assembly layer's outlines: the Br's three DF40 plugs, on its underside, face the card, so they're drawn
        there. The 45 x 55 mm rectangle stays: the Pt's outline is where V4's scripts draw the Au's.
    Where the Pt and the Br's plugs are comes from Alchitry's 3D models, datasheets\Alchitry Platinum v2.step and
    fpga\BrWide.step (17 Dec 2026). In the Br's frame (card_pins.csv's x_mm, y_mm) the Pt's own frame is x = y_pt +
    12.5, y = 55 - x_pt, as V4's scripts have it for the Au. Both boards have the DF40s at (16.5, 41), (38, 41) and
    (38, 4) of that frame, sockets on top and plugs underneath, and the Pt's USB-C is at (7.7, 34.5): here (47.0,
    47.3), by the edge at y = 55, where V4's label for the Au's sits.

    The 3D model in the footprint is the Br alone (fpga\BrWide.step), as V4's. Its pose for a Br silkscreen side up
    hasn't been seen in DipTrace's 3D view yet: check there that the model's holes sit on the pads.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File fpga\video\gen-card-diptrace.ps1
    In DipTrace: the Pattern Editor and the Component Editor each load theirs with Library > Import > DipXML.
#>
param(
    [string]$PinList = (Join-Path $PSScriptRoot 'card_pins.csv'),
    [string]$OutDir  = $PSScriptRoot
)
$ErrorActionPreference = 'Stop'
$fpga = Join-Path $PSScriptRoot '..'
$lib  = Join-Path $OutDir 'Card_BrWide.libxml'
$comp = Join-Path $OutDir 'Card_BrWide.elixml'
$names = @{ PartName = 'Card_BrWide_V2'; LibName = 'Roscoe Video Card Br Wide'; Board = 'the Roscoe video card' }

# ---- the footprint, from V4's script
$r = & (Join-Path $fpga 'gen-diptrace.ps1') -PinList $PinList -Mount Upright -Out $lib @names
Write-Host $r

$utf8 = New-Object System.Text.UTF8Encoding($false)
$text = [System.IO.File]::ReadAllText($lib, $utf8)
$swaps = @(
    @('socket for the Roscoe video card (Au underneath), pins 1-136', 'socket for the Roscoe video card (Pt V2 on top), pins 1-136'),
    @('Alchitry Br Wide V2 with the Au plugged in underneath.',
      'Alchitry Br Wide V2, silkscreen side up, with the Pt V2 plugged into its sockets from above and the Hd V2 on the Pt (the Roscoe video card).'),
    @('<TextLine>Au V2 underneath, 4 mm below the Br</TextLine>', '<TextLine>Pt V2 on top, 4 mm above the Br; Hd V2 on the Pt</TextLine>'),
    @('<TextLine>keep parts here low</TextLine>', '<TextLine>the Br''s DF40 plugs face the card (outlined)</TextLine>'),
    @('<TextLine>Au USB-C</TextLine>', '<TextLine>Pt USB-C (Hd HDMI on this edge)</TextLine>'))
foreach ($s in $swaps) {
    $n = ([regex]::Matches($text, [regex]::Escape($s[0]))).Count
    if ($n -ne 1) { throw "Card_BrWide.libxml: expected '$($s[0])' once, found it $n times. Has fpga\gen-diptrace.ps1 changed?" }
    $text = $text.Replace($s[0], $s[1])
}
# Nothing else may speak of the Au, apart from the pads' notes: those are card_pins.csv's nets, and two of them say
# which of the Au's pins the Pt's bank 16 selects sit on (VS and 2.5, which the card leaves open).
$left = [regex]::Matches($text, '<(TextLine|Name_Description)>[^<]*\bAu\b[^<]*<|Hint="[^"]*\bAu\b[^"]*"') | ForEach-Object { $_.Value }
if ($left) { throw "Card_BrWide.libxml still speaks of the Au: $($left -join ' / ')" }

# the Br's three DF40 plugs, on its underside, in the CSV frame: (x0, y0, x1, y1), as V4's script draws the sockets
[xml]$x = $text
$shapes = $x.Library.Patterns.Pattern.Shapes
$nextId = 1 + (($shapes.Shape | ForEach-Object { [int]$_.Id }) | Measure-Object -Maximum).Maximum
$inv = [System.Globalization.CultureInfo]::InvariantCulture
foreach ($d in @(@(14.8, 7.75, 18.2, 26.25), @(51.8, 7.75, 55.2, 26.25), @(51.8, 32.25, 55.2, 44.75))) {
    $sh = $x.CreateElement('Shape')
    foreach ($a in @(@('Id', $nextId), @('Type', 'Rectangle'), @('Locked', 'N'), @('Layer', 'Top Assy'), @('Group', '-1'))) { $sh.SetAttribute($a[0], [string]$a[1]) }
    $pts = $x.CreateElement('Points')
    foreach ($p in @(@($d[0], $d[1]), @($d[2], $d[3]))) {
        $pt = $x.CreateElement('Point')
        $pt.SetAttribute('X', ($p[0] - 35.0).ToString('0.###', $inv)); $pt.SetAttribute('Y', ($p[1] - 27.5).ToString('0.###', $inv))
        [void]$pts.AppendChild($pt)
    }
    [void]$sh.AppendChild($pts); [void]$shapes.AppendChild($sh); $nextId++
}
$ws = New-Object System.Xml.XmlWriterSettings
$ws.Indent = $true; $ws.IndentChars = '  '; $ws.NewLineChars = "`n"; $ws.Encoding = $utf8
$ms = New-Object System.IO.MemoryStream
$w = [System.Xml.XmlWriter]::Create($ms, $ws); $x.Save($w); $w.Close()
$out = $utf8.GetString($ms.ToArray()).Replace('<?xml version="1.0" encoding="utf-8"?>', '<?xml version="1.0" encoding="UTF-8"?>')
[System.IO.File]::WriteAllText($lib, $out.TrimEnd() + "`n", $utf8)

# ---- the symbol, from V4's script, with this footprint attached
$r = & (Join-Path $fpga 'gen-diptrace-symbol.ps1') -PinList $PinList -Pattern $lib -Out $comp -ClockNet S_CLK @names
Write-Host $r
$text = [System.IO.File]::ReadAllText($comp, $utf8)
$old = 'Alchitry Br Wide V2 with the Au V2, for the Roscoe video card:'
if (([regex]::Matches($text, [regex]::Escape($old))).Count -ne 1) { throw "Card_BrWide.elixml: its hint isn't as expected. Has fpga\gen-diptrace-symbol.ps1 changed?" }
$text = $text.Replace($old, 'Alchitry Br Wide V2 under the Pt V2, for the Roscoe video card:')
[System.IO.File]::WriteAllText($comp, $text, $utf8)
"Card_BrWide.libxml and Card_BrWide.elixml are in $OutDir, with the Pt in place of the Au"
