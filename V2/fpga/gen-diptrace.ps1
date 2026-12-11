<#
  gen-diptrace.ps1 - write Roscoe_BrWide.libxml, a DipTrace pattern library (DipTrace XML, Pattern Editor dialect)
  holding one pattern: the footprint Roscoe needs under an Alchitry Br Wide V2.

  Source: BrWide_pinlist.csv (run gen-pinlist.ps1 first). Then:
      powershell -ExecutionPolicy Bypass -File fpga\gen-diptrace.ps1
  Load it in DipTrace's Pattern Editor with Library > Import > DipXML.

  What the pattern holds:
  - 136 through-hole pads, numbered 1-136 (Roscoe's Br pin numbers), at the hole positions from Alchitry's
    BrWide.step. Drill 1.016, pad 1.88 (the Br's own sizes); pad 1 is square. Each pad's Note is its Br hole and net.
  - The four 2.2 mm mounting holes (shared with the Au), keepout 4.0.
  - Top Silk: socket outlines around the three hole fields and the first pin number of each field.
  - Top Courtyard: the same three outlines plus 0.25.
  - Top Assy: the Br outline, the Au, the DF40 receptacles when they face Roscoe, and labels.
  - A 3D model (23 Nov 2026): Alchitry's BrWide.step, the Br alone, without the Au or the 0.1" headers. The STEP's
    frame is the Au drawing's (origin at the Au's lower-left, 55 mm edge along X). The model path is written as an
    absolute path; pass -Model3D '' to leave the model out.
  Pattern origin (0,0) = centre of the mounting-hole rectangle = centre of the Br's 70 x 55 outline box, which is
  (35.00, 27.50) in the CSV frame. The CSV holds the Br's own frame: seen from above with its silkscreen side up,
  Bank B on the left, Control and Bank A on the right, the logo edge (+Y) at the top. DipTrace XML is Y-up.

  -Mount Flipped (the default since 24 Nov 2026, Jeff): the Br is fitted upside-down, its silkscreen side facing
  Roscoe, so the Au sits on top and the space under the Br is free for parts. Turning the Br over about its Y axis
  mirrors the hole pattern left/right: X becomes 70 - x, Y stays. Seen from above Roscoe: Bank A (pins 1-56) and
  Control (113-136, the small field, at the top) on the left, Bank B (57-112) on the right. The pin numbers don't
  change, so the schematic symbol doesn't either. The header pins then go in from the Br's silkscreen side.
    3D: the model is turned over about its own x axis (Rotate X 180), then turned -90 deg (Rotate Z 270), and its
    origin goes to pattern (+22.5, +27.5). Z puts the Br's silkscreen-side solder mask (model z = 1.5196) -Stack mm
    above Roscoe. That assumes DipTrace applies the X rotation before the Z one. If the model lands off the pads,
    rotated half a turn, DipTrace does Z first: rerun with -FlipRotateZ 90.
  -Mount Upright: the Br silkscreen side up, the Au underneath it (the 23 Nov 2026 pattern). 3D: Rotate Z 270,
    origin at pattern (-22.5, +27.5), and Z lifts the Br's underside -Stack mm above Roscoe plus the 0.08 mm of
    solder mask under the model's z = 0.
  Either way -Stack is the height of the Br's lower face above Roscoe: 8.5 mm sockets + 2.5 mm header spacers = 11.

  -PartName, -LibName and -Board name the pattern, its library and the board in the library's hint. The defaults
  make V4's Roscoe_BrWide.libxml. The backplane CPU card's part (docs/CPUCard.md) uses the same footprint with its
  own pin list and names:
      powershell -ExecutionPolicy Bypass -File fpga\gen-diptrace.ps1 -PinList fpga\CPUCard_pinlist.csv
          -Out fpga\CPUCard_BrWide.libxml -PartName CPUCard_BrWide_V2 -LibName 'Roscoe CPU Card Br Wide'
          -Board 'the Roscoe CPU card'
#>
param(
  [string]$PinList = (Join-Path $PSScriptRoot 'BrWide_pinlist.csv'),
  [string]$Out     = (Join-Path $PSScriptRoot 'Roscoe_BrWide.libxml'),
  [double]$Drill   = 1.016,
  [double]$PadDia  = 1.88,
  [string]$Model3D = (Join-Path $PSScriptRoot 'BrWide.step'),   # '' = no 3D model
  [double]$Stack   = 11.0,                                       # the Br's lower face above Roscoe, mm
  [ValidateSet('Flipped', 'Upright')][string]$Mount = 'Flipped', # Flipped: Br upside-down, Au on top (Jeff, 24 Nov 2026)
  [ValidateSet(90, 270)][int]$FlipRotateZ = 270,                # 3D Rotate Z for Flipped (90 if DipTrace rotates Z first)
  [string]$PartName = 'Roscoe_BrWide_V2',                        # the pattern's name (and its library id's seed)
  [string]$LibName = 'Roscoe Br Wide',                           # the library's name
  [string]$Board   = 'Roscoe'                                    # the board, in the library's hint
)
$ErrorActionPreference = 'Stop'
$inv = [System.Globalization.CultureInfo]::InvariantCulture
$rows = @(Import-Csv $PinList | Sort-Object { [int]$_.pin })
if ($rows.Count -ne 136) { throw "Expected 136 holes in $PinList, found $($rows.Count)" }
for ($i = 0; $i -lt 136; $i++) { if ([int]$rows[$i].pin -ne $i + 1) { throw "Pin numbers are not 1..136 (row $i has $($rows[$i].pin))" } }

$cx = 35.0; $cy = 27.5                     # CSV frame -> pattern frame
$flip = ($Mount -eq 'Flipped')
$mx = if ($flip) { -1.0 } else { 1.0 }     # Flipped: the hole pattern mirrors left/right
function N([double]$v) { $v.ToString('0.###', $inv) }
function PX([double]$x) { N ($mx * ($x - $cx)) }
function PY([double]$y) { N ($y - $cy) }

# stable library id from the name
$md5 = [System.Security.Cryptography.MD5]::Create()
$uid = [BitConverter]::ToUInt32($md5.ComputeHash([Text.Encoding]::UTF8.GetBytes($PartName)), 0)

$ws = New-Object System.Xml.XmlWriterSettings
$ws.Indent = $true; $ws.IndentChars = '  '; $ws.NewLineChars = "`n"; $ws.Encoding = New-Object System.Text.UTF8Encoding($false)
$sbOut = New-Object System.IO.MemoryStream
$w = [System.Xml.XmlWriter]::Create($sbOut, $ws)
function Attr([string]$n, $v) { $w.WriteAttributeString($n, [string]$v) }

$w.WriteStartDocument()
$w.WriteStartElement('Library')
Attr 'Type' 'DipTrace-PatternLibrary'; Attr 'Name' $LibName
Attr 'Hint' $(if ($flip) { "Alchitry Br Wide V2 socket for $Board, Br mounted upside-down (Au on top), pins 1-136" } else { "Alchitry Br Wide V2 socket for $Board (Au underneath), pins 1-136" })
Attr 'Version' '5.3.5.0'; Attr 'UID32' $uid; Attr 'Units' 'mm'

# ---- pad styles
$w.WriteStartElement('PadStyles')
foreach ($ps in @(@('BrWidePad', 'Ellipse'), @('BrWidePad1', 'Rectangle'))) {
  $w.WriteStartElement('PadStyle')
  Attr 'Name' $ps[0]; Attr 'Type' 'Through'; Attr 'HoleType' 'Round'; Attr 'Hole' (N $Drill)
  $w.WriteStartElement('MainStack'); Attr 'Shape' $ps[1]; Attr 'Width' (N $PadDia); Attr 'Height' (N $PadDia); $w.WriteEndElement()
  $w.WriteEndElement()
}
$w.WriteEndElement()

# ---- the pattern
$w.WriteStartElement('Patterns')
$w.WriteStartElement('Pattern')
Attr 'Id' 0; Attr 'RefDes' 'J'; Attr 'Mounting' 'Through'; Attr 'Width' '70'; Attr 'Height' '55'; Attr 'Orientation' '0'
Attr 'LockTypeChange' 'N'; Attr 'Type' 'Free'; Attr 'Float1' '0'; Attr 'Float2' '0'; Attr 'Float3' '0'; Attr 'Int1' '0'; Attr 'Int2' '0'
$w.WriteElementString('Name', $PartName)
$mountText = if ($flip) { 'Alchitry Br Wide V2 mounted upside-down (silkscreen side down, Au on top), so the hole pattern is mirrored: Bank A and Control on the left, Bank B on the right.' } else { 'Alchitry Br Wide V2 with the Au plugged in underneath.' }
$w.WriteElementString('Name_Description', "$mountText Roscoe pins 1-136: pin = 14*(J-7)+hole for J7-J14, 112+6*(J-17)+hole for J17-J20. Origin = centre of the mounting-hole rectangle.")
$w.WriteStartElement('Value'); $w.WriteEndElement()
$w.WriteStartElement('DefPad'); Attr 'Style' 'BrWidePad'; $w.WriteEndElement()

$w.WriteStartElement('Pads')
foreach ($r in $rows) {
  $pin = [int]$r.pin
  $first = ($pin -eq 1)
  $w.WriteStartElement('Pad')
  Attr 'Id' ($pin - 1); Attr 'Style' ($(if ($first) { 'BrWidePad1' } else { 'BrWidePad' }))
  Attr 'X' (PX ([double]::Parse($r.x_mm, $inv))); Attr 'Y' (PY ([double]::Parse($r.y_mm, $inv)))
  Attr 'Angle' '0'; Attr 'Locked' 'N'; Attr 'Side' 'Top'; Attr 'DefStyle' ($(if ($first) { 'N' } else { 'Y' })); Attr 'Group' '-1'
  $w.WriteElementString('Number', [string]$pin)
  $w.WriteElementString('Note', ('{0}-{1} {2}' -f $r.header, $r.hole, $r.net))
  $w.WriteEndElement()
}
$w.WriteEndElement()

# ---- shapes
$script:sid = 0
function Shape([string]$type, [string]$layer, [double[][]]$pts) {
  $w.WriteStartElement('Shape')
  Attr 'Id' $script:sid; Attr 'Type' $type; Attr 'Locked' 'N'; Attr 'Layer' $layer; Attr 'Group' '-1'
  $w.WriteStartElement('Points')
  foreach ($p in $pts) { $w.WriteStartElement('Point'); Attr 'X' (PX $p[0]); Attr 'Y' (PY $p[1]); $w.WriteEndElement() }
  $w.WriteEndElement(); $w.WriteEndElement(); $script:sid++
}
function Text([string]$layer, [double]$x, [double]$y, [string]$text, [string]$horz = 'Center', [double]$size = 3, [double]$angle = 0) {
  if ($flip) { $horz = @{ Left = 'Right'; Right = 'Left'; Center = 'Center' }[$horz] }   # text stays readable
  $w.WriteStartElement('Shape')
  Attr 'Id' $script:sid; Attr 'Type' 'Text'; Attr 'Locked' 'N'; Attr 'Layer' $layer; Attr 'FontVector' 'Y'
  Attr 'FontSize' ([int][math]::Round($size)); Attr 'FontSizeFloat' (N $size); Attr 'FontScale' '1'; Attr 'FontWidth' '-2'
  Attr 'TextShow' 'Any Text'; Attr 'HorzAlign' $horz; Attr 'VertAlign' 'Center'; Attr 'TextAlign' 'Center'; Attr 'LineSpacing' '1.2'
  Attr 'Angle' (N $angle); Attr 'AllLayers' 'N'; Attr 'Group' '-1'
  $w.WriteStartElement('TextLines'); $w.WriteElementString('TextLine', $text); $w.WriteEndElement()
  $w.WriteStartElement('Points'); $w.WriteStartElement('Point'); Attr 'X' (PX $x); Attr 'Y' (PY $y); $w.WriteEndElement(); $w.WriteEndElement()
  $w.WriteEndElement(); $script:sid++
}
# field extents from the pin list
function Field([string[]]$hdrs) {
  $sel = $rows | Where-Object { $_.header -in $hdrs }
  $xs = $sel | ForEach-Object { [double]::Parse($_.x_mm, $inv) }; $ys = $sel | ForEach-Object { [double]::Parse($_.y_mm, $inv) }
  return @((($xs | Measure-Object -Minimum).Minimum), (($xs | Measure-Object -Maximum).Maximum), (($ys | Measure-Object -Minimum).Minimum), (($ys | Measure-Object -Maximum).Maximum))
}
$fields = [ordered]@{ B = (Field 'J11','J12','J13','J14'); A = (Field 'J7','J8','J9','J10'); C = (Field 'J17','J18','J19','J20') }
$w.WriteStartElement('Shapes')
foreach ($k in $fields.Keys) {
  $f = $fields[$k]; $m = 1.27
  Shape 'Rectangle' 'Top Silk' @(@(($f[0] - $m), ($f[2] - $m)), @(($f[1] + $m), ($f[3] + $m)))
}
foreach ($k in $fields.Keys) {
  $f = $fields[$k]; $m = 1.52
  Shape 'Rectangle' 'Top Courtyard' @(@(($f[0] - $m), ($f[2] - $m)), @(($f[1] + $m), ($f[3] + $m)))
}
# first pin of each field
Text 'Top Silk' 58.0 35.26 '1' 'Right'
Text 'Top Silk' 2.06 37.75 '57'
Text 'Top Silk' 60.26 54.15 '113'
# Br outline (from BrWide.step), the Au, labels (all in the CSV frame; PX mirrors them for -Mount Flipped)
$outline = @(@(1.5,0), @(19,0), @(20.5,1.5), @(20.5,4), @(22,5.5), @(48,5.5), @(49.5,4), @(49.5,1.5), @(51,0), @(68.5,0),
             @(70,1.5), @(70,53.5), @(68.5,55), @(1.5,55), @(0,53.5), @(0,1.5), @(1.5,0))
Shape 'Polyline' 'Top Assy' $outline
Shape 'Rectangle' 'Top Assy' @(@(12.5, 0), @(57.5, 55))
if ($flip) {
  # The Br's DF40 receptacles (its top side, from BrWide.step) now face Roscoe: the only parts of the Br under it
  foreach ($d in @(@(14.8, 7.75, 18.2, 26.25), @(51.8, 7.75, 55.2, 26.25), @(51.8, 32.25, 55.2, 44.75))) {
    Shape 'Rectangle' 'Top Assy' @(@($d[0], $d[1]), @($d[2], $d[3]))
  }
  Text 'Top Assy' 35 30 'Br upside-down: Au V2 on top'
  Text 'Top Assy' 35 26.5 'parts OK under the Br, clear of the DF40s'
} else {
  Text 'Top Assy' 35 30 'Au V2 underneath, 4 mm below the Br'
  Text 'Top Assy' 35 26.5 'keep parts here low'
}
Text 'Top Assy' 47.65 53 'Au USB-C'
Text 'Top Assy' 6 41 'BANK B 57-112'
Text 'Top Assy' 64.1 -1.8 'BANK A 1-56'
Text 'Top Assy' 64.1 56.8 'CONTROL 113-136'
$w.WriteEndElement()

# ---- mounting holes (the Au's own, through both boards)
$w.WriteStartElement('Holes')
$mh = @(@(15, 2.5), @(15, 52.5), @(55, 2.5), @(55, 52.5))
for ($i = 0; $i -lt 4; $i++) {
  $w.WriteStartElement('Hole'); Attr 'Id' $i; Attr 'Locked' 'N'; Attr 'X' (PX $mh[$i][0]); Attr 'Y' (PY $mh[$i][1])
  Attr 'Diam' '4'; Attr 'HoleDiam' '2.2'; Attr 'Group' '-1'; $w.WriteEndElement()
}
$w.WriteEndElement()

# ---- 3D model (DipTrace pattern XML spec, <Model3D>: rotate in degrees, offsets in the library's mm)
# Upright: STEP (sx, sy, sz) -> CSV (sy + 12.5, 55 - sx) -> pattern (sy - 22.5, 27.5 - sx, sz + Stack + 0.08): Rotate
#   Z 270 (x -> y, y -> -x), STEP origin at pattern (-22.5, +27.5).
# Flipped: the Roscoe-side frame is CSV x' = 70 - x, so pattern (22.5 - sy, 27.5 - sx, Stack + 1.5196 - sz): the turn
#   over the model's own x axis (Rotate X 180: y -> -y, z -> -z) followed by Rotate Z 270, origin at (+22.5, +27.5).
#   1.5196 is the top of the model's silkscreen-side solder mask (board 0..1.4392, mask 0.0804), which now sits on
#   the header spacers. With FlipRotateZ 90 the same pose results if DipTrace applies Z before X.
$modelNote = 'no 3D model'
if ($Model3D) {
  if (-not (Test-Path $Model3D)) { throw "3D model not found: $Model3D (pass -Model3D '' to leave it out)" }
  $full = (Resolve-Path $Model3D).Path
  if ($flip) { $rot = @(180, 0, $FlipRotateZ); $off = @((N (57.5 - $cx)), (N (55 - $cy)), (N ($Stack + 1.5196))) }
  else       { $rot = @(0, 0, 270);            $off = @((N (12.5 - $cx)), (N (55 - $cy)), (N ($Stack + 0.08))) }
  $w.WriteStartElement('Model3D')
  Attr 'Mirror' 'N'; Attr 'NoSearch' 'N'; Attr 'Units' 'mm'; Attr 'IPC_XOff' '0'; Attr 'IPC_YOff' '0'
  Attr 'AutoHeight' '0.9'; Attr 'AutoColor' '0'; Attr 'Type' 'File'; Attr 'KeepPins' 'N'
  $w.WriteStartElement('Filename'); $w.WriteElementString('Path', $full); $w.WriteElementString('Var', $full); $w.WriteEndElement()
  $w.WriteStartElement('Rotate'); Attr 'X' $rot[0]; Attr 'Y' $rot[1]; Attr 'Z' $rot[2]; $w.WriteEndElement()
  $w.WriteStartElement('Offset'); Attr 'X' $off[0]; Attr 'Y' $off[1]; Attr 'Z' $off[2]; $w.WriteEndElement()
  $w.WriteStartElement('Zoom'); Attr 'X' '1'; Attr 'Y' '1'; Attr 'Z' '1'; $w.WriteEndElement()
  $w.WriteEndElement()
  $modelNote = '3D model {0} (rotate X {1} Y {2} Z {3}, offset {4}, {5}, {6})' -f (Split-Path $full -Leaf), $rot[0], $rot[1], $rot[2], $off[0], $off[1], $off[2]
}

$w.WriteEndElement()   # Pattern
$w.WriteEndElement()   # Patterns
$w.WriteEndElement()   # Library
$w.WriteEndDocument(); $w.Flush(); $w.Close()
$xmlText = [System.Text.Encoding]::UTF8.GetString($sbOut.ToArray()).Replace('<?xml version="1.0" encoding="utf-8"?>', '<?xml version="1.0" encoding="UTF-8"?>')
[System.IO.File]::WriteAllText($Out, $xmlText + "`n", (New-Object System.Text.UTF8Encoding($false)))
'Wrote {0} ({1}): 136 pads, {2} shapes, 4 mounting holes (pattern origin = CSV (35.00, 27.50)), {3}' -f $Out, $Mount, $script:sid, $modelNote
