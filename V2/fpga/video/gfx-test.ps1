<#
.SYNOPSIS
    Talks to phase 3's graphics test (gfx_test_top.v) over the Pt's USB serial port: shows a picture, fetches the
    report, or keeps a log of it for hours.

.DESCRIPTION
    Revision 2, 18 Dec 2026: the key p, the mouse pointer. Revision 1, 17 Dec 2026. What it sends has been tried
    in simulation, but not yet on a real port.
    The port is the Pt's second one, and runs at 2,000,000 baud, 8N1. The keys 0-6, s, r, c, e and p work in any
    terminal program too; player_serial.v's header explains them and the commands that this script sends.

.PARAMETER Port
    The Pt's serial port, such as COM5.
.PARAMETER Screen
    1 and 2: 640 x 480 at 8 and 16 bits per pixel. 3 and 4: 800 x 600. 5 and 6: 1024 x 768. 0: the report.
.PARAMETER Picture
    A picture file (PNG, JPEG, BMP or GIF) to show on that screen. It's scaled to fit, and dithered to the colours that
    the screen has. It takes 2 seconds on screen 1 and 8 on screen 6.
.PARAMETER Verify
    Reads the picture back afterwards and compares it.
.PARAMETER Key
    One of the keys: 0-6, s, c, e or p.
.PARAMETER Report
    Fetches the report and prints it.
.PARAMETER Log
    A file to add the report to, with the date and time, every -Minutes minutes until Ctrl+C.
.PARAMETER ToFile
    Writes the bytes to this file instead of sending them, without a port. It's for checking the script.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File fpga\video\gfx-test.ps1 -Port COM5 -Screen 5 -Picture photo.jpg
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File fpga\video\gfx-test.ps1 -Port COM5 -Report
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File fpga\video\gfx-test.ps1 -Port COM5 -Log night.txt -Minutes 10
#>
param(
    [string]$Port = '',
    [ValidateRange(0, 6)][int]$Screen = 1,
    [string]$Picture = '',
    [switch]$Verify,
    [ValidatePattern('^[0-6scepSCEP]?$')][string]$Key = '',
    [switch]$Report,
    [string]$Log = '',
    [ValidateRange(1, 1440)][int]$Minutes = 10,
    [string]$ToFile = ''
)
$ErrorActionPreference = 'Stop'
if (-not $Port -and -not $ToFile) { throw 'Say which port with -Port, for example -Port COM5. The Device Manager lists them.' }
if (-not ($Picture -or $Key -or $Report -or $Log)) { throw 'Say what to do: -Picture, -Key, -Report or -Log.' }

# ---- The picture's bytes: scaled, and dithered after Floyd and Steinberg. C#, because PowerShell takes minutes for it. ----
$code = @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
public static class GfxPicture
{
    // bits per colour: 3, 3 and 2 for the palette RRRGGGBB, or 5, 6 and 5
    static int Shown(int level, int bits)               // a level in 8 bits, as the card shows it
    {
        int v = level << (8 - bits);
        for (int b = bits; b < 8; b += bits) v |= (level << (8 - bits)) >> b;
        return v;
    }
    public static byte[] Make(string path, int width, int height, bool deep)
    {
        byte[] raw;
        int stride;
        using (Image source = Image.FromFile(path))
        using (Bitmap scaled = new Bitmap(width, height, PixelFormat.Format24bppRgb))
        {
            using (Graphics g = Graphics.FromImage(scaled))
            using (ImageAttributes edges = new ImageAttributes())
            {
                edges.SetWrapMode(WrapMode.TileFlipXY);             // or the scaling mixes the edges with black
                g.Clear(Color.Black);
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                g.PixelOffsetMode   = PixelOffsetMode.HighQuality;
                double s = Math.Min((double)width / source.Width, (double)height / source.Height);
                int w = Math.Max(1, (int)Math.Round(source.Width * s)), h = Math.Max(1, (int)Math.Round(source.Height * s));
                g.DrawImage(source, new Rectangle((width - w) / 2, (height - h) / 2, w, h), 0, 0, source.Width, source.Height,
                            GraphicsUnit.Pixel, edges);
            }
            BitmapData d = scaled.LockBits(new Rectangle(0, 0, width, height), ImageLockMode.ReadOnly, PixelFormat.Format24bppRgb);
            stride = d.Stride;
            raw = new byte[stride * height];
            Marshal.Copy(d.Scan0, raw, 0, raw.Length);
            scaled.UnlockBits(d);
        }
        int[] bits = deep ? new int[] { 5, 6, 5 } : new int[] { 3, 3, 2 };
        double[,] now = new double[3, width + 2], next = new double[3, width + 2];      // what's still owed, by column + 1
        byte[] result = new byte[width * height * (deep ? 2 : 1)];
        int at = 0;
        for (int y = 0; y < height; y++)
        {
            for (int x = 0; x < width; x++)
            {
                int[] level = new int[3];
                for (int c = 0; c < 3; c++)
                {
                    double v = raw[y * stride + 3 * x + 2 - c] + now[c, x + 1];         // raw has blue first
                    int top = (1 << bits[c]) - 1;
                    level[c] = Math.Max(0, Math.Min(top, (int)Math.Round(v * top / 255.0)));
                    double owed = v - Shown(level[c], bits[c]);
                    now[c, x + 2]  += owed * 7 / 16;
                    next[c, x]     += owed * 3 / 16;
                    next[c, x + 1] += owed * 5 / 16;
                    next[c, x + 2] += owed * 1 / 16;
                }
                if (deep)
                {
                    int p = (level[0] << 11) | (level[1] << 5) | level[2];
                    result[at++] = (byte)(p >> 8);                                      // the high byte has the lower address
                    result[at++] = (byte)p;
                }
                else result[at++] = (byte)((level[0] << 5) | (level[1] << 2) | level[2]);
            }
            double[,] t = now; now = next; next = t;
            Array.Clear(next, 0, next.Length);
        }
        return result;
    }
}
'@

# ---- The port, or the file --------------------------------------------------------------------------------------
$serial = $null
$file = $null
if ($ToFile) {
    $file = [IO.File]::Create($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ToFile))
} else {
    $serial = New-Object System.IO.Ports.SerialPort $Port, 2000000, 'None', 8, 'One'
    $serial.ReadTimeout  = 5000                         # ms
    $serial.WriteTimeout = 5000
    $serial.ReadBufferSize = 1048576
    $serial.Open()
    $serial.DiscardInBuffer()
}
function Send-Bytes([byte[]]$bytes) {
    for ($i = 0; $i -lt $bytes.Length; $i += 16384) {
        $n = [Math]::Min(16384, $bytes.Length - $i)
        if ($file) { $file.Write($bytes, $i, $n) } else { $serial.Write($bytes, $i, $n) }
        if ($bytes.Length -gt 100000) { Write-Progress -Activity 'Sending the picture' -PercentComplete (100 * $i / $bytes.Length) }
    }
}
function Get-Bytes([int]$count) {                       # wait for that many
    $bytes = New-Object byte[] $count
    $got = 0
    while ($got -lt $count) { $got += $serial.Read($bytes, $got, $count - $got) }
    return , $bytes
}
function Wait-Answer([string]$want) {
    if ($file) { return }
    $b = [char](Get-Bytes 1)[0]
    if ($b -ne $want) { throw "The card answered '$b' instead of '$want'." }
}
function New-Command([int]$code, [int]$address, [int]$count) {
    return [byte[]]($code, (($address -shr 16) -band 255), (($address -shr 8) -band 255), ($address -band 255),
                    (($count -shr 16) -band 255), (($count -shr 8) -band 255), ($count -band 255))
}
function Get-Report {
    Send-Bytes ([byte[]][char]'r')
    if ($file) { return }
    return [Text.Encoding]::ASCII.GetString((Get-Bytes 2050))
}

# ---- The work ------------------------------------------------------------------------------------------------------
try {
    if ($Key) {
        Send-Bytes ([byte[]][char]$Key)
        Wait-Answer $Key
        if ($file) { "Written to $ToFile." } else { "The card answered $Key." }
    }
    if ($Picture) {
        if ($Screen -eq 0) { throw 'Screen 0 is the report. A picture goes on screens 1 to 6.' }
        $width  = (640, 800, 1024)[[Math]::Floor(($Screen - 1) / 2)]
        $height = (480, 600, 768)[[Math]::Floor(($Screen - 1) / 2)]
        $deep   = $Screen % 2 -eq 0
        $pitch  = $width * $(if ($deep) { 2 } else { 1 })               # no gap between the lines, so it's all one block
        Add-Type -TypeDefinition $code -ReferencedAssemblies System.Drawing
        $bytes  = [GfxPicture]::Make((Resolve-Path $Picture).ProviderPath, $width, $height, $deep)
        Send-Bytes ([byte[]][char]"$Screen")                             # the screen, with its palette. It draws its own pictures first.
        Wait-Answer "$Screen"
        $t = Get-Date
        Send-Bytes (New-Command 3 0x10 2)                                # PITCH
        Send-Bytes ([byte[]](($pitch -shr 8), ($pitch -band 255)))
        Wait-Answer 'K'
        Send-Bytes (New-Command 1 0 $bytes.Length)                       # from address 0 on, where START is
        Send-Bytes $bytes
        Wait-Answer 'K'
        Write-Progress -Activity 'Sending the picture' -Completed
        '{0}: {1} x {2}, {3} bytes in {4:n1} s' -f (Split-Path $Picture -Leaf), $width, $height, $bytes.Length, ((Get-Date) - $t).TotalSeconds
        if ($Verify -and -not $file) {
            Send-Bytes (New-Command 2 0 $bytes.Length)
            $back  = Get-Bytes $bytes.Length
            $wrong = 0
            for ($i = 0; $i -lt $bytes.Length; $i++) { if ($back[$i] -ne $bytes[$i]) { $wrong++ } }
            "Read back: $wrong of $($bytes.Length) bytes are wrong."
        }
    }
    if ($Report) { Get-Report }
    if ($Log) {
        $path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Log)
        "Adding the report to $path every $Minutes minutes. Ctrl+C stops it."
        while ($true) {
            $text = Get-Report
            [IO.File]::AppendAllText($path, "==== $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')`r`n$text`r`n")
            "$(Get-Date -Format 'HH:mm:ss')  " + (($text -split "`r`n")[3, 5, 6] -replace '\s+', ' ' -join ';')
            if ($file) { break }
            Start-Sleep -Seconds (60 * $Minutes)
        }
    }
} finally {
    if ($serial) { $serial.Close() }
    if ($file)   { $file.Close() }
}
