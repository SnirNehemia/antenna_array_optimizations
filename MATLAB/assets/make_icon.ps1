# Draws the app icon (optimizer_app_icon.svg) as PNG files and a multi-size .ico, with GDI+.
#
#   powershell -ExecutionPolicy Bypass -File MATLAB\assets\make_icon.ps1
#
# Writes, next to this script:
#   optimizer_app_icon.png       256 px, the window icon (uifigure Icon, R2020b+)
#   optimizer_app_icon.ico       16, 20, 24, 32, 40, 48, 64, 128 and 256 px (256 as PNG),
#                                embedded in OptimizerApp.exe by mcc -r
# The shapes are those of optimizer_app_icon.svg, in its 104-unit frame; keep the two in step.
# Each size is drawn at 4x and scaled down, which antialiases the small sizes cleanly.

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$SIZES      = @(16, 20, 24, 32, 40, 48, 64, 128, 256)
$OVERSAMPLE = 4
$FRAME      = 104.0

$navy  = [System.Drawing.Color]::FromArgb(255, 0x12, 0x23, 0x3D)
$cyan  = [System.Drawing.Color]::FromArgb(255, 0x3F, 0xC1, 0xE0)
$lobe  = [System.Drawing.Color]::FromArgb(140, 0x3F, 0xC1, 0xE0)    # fill-opacity 0.55
$amber = [System.Drawing.Color]::FromArgb(255, 0xF5, 0xA5, 0x24)

function New-IconBitmap([int]$size) {
    $big = $size * $OVERSAMPLE
    $bmp = New-Object System.Drawing.Bitmap $big, $big, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)
    $g.ScaleTransform($big / $FRAME, $big / $FRAME)

    # Rounded square, rx 22
    $r = 22.0; $d = 2 * $r
    $bg = New-Object System.Drawing.Drawing2D.GraphicsPath
    $bg.AddArc(0, 0, $d, $d, 180, 90)
    $bg.AddArc($FRAME - $d, 0, $d, $d, 270, 90)
    $bg.AddArc($FRAME - $d, $FRAME - $d, $d, $d, 0, 90)
    $bg.AddArc(0, $FRAME - $d, $d, $d, 90, 90)
    $bg.CloseFigure()
    $g.FillPath((New-Object System.Drawing.SolidBrush $navy), $bg)

    # Side lobes: ellipse (52,70) rx 5 ry 11, rotated -48 and +48 deg about (52,82)
    $lobeBrush = New-Object System.Drawing.SolidBrush $lobe
    foreach ($angle in @(-48, 48)) {
        $state = $g.Save()
        $g.TranslateTransform(52, 82); $g.RotateTransform($angle); $g.TranslateTransform(-52, -82)
        $g.FillEllipse($lobeBrush, 47, 59, 10, 22)
        $g.Restore($state)
    }

    # Main lobe: M52 82 C36 62 38 20 52 16 C66 20 68 62 52 82 Z
    $main = New-Object System.Drawing.Drawing2D.GraphicsPath
    $main.AddBezier(52, 82, 36, 62, 38, 20, 52, 16)
    $main.AddBezier(52, 16, 66, 20, 68, 62, 52, 82)
    $main.CloseFigure()
    $g.FillPath((New-Object System.Drawing.SolidBrush $cyan), $main)

    # Array elements: five dots, r 3.5, at y 88
    $dot = New-Object System.Drawing.SolidBrush $amber
    foreach ($x in @(28, 40, 52, 64, 76)) { $g.FillEllipse($dot, $x - 3.5, 84.5, 7, 7) }
    $g.Dispose()

    $out = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $h = [System.Drawing.Graphics]::FromImage($out)
    $h.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $h.PixelOffsetMode   = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $h.CompositingMode   = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
    $h.DrawImage($bmp, 0, 0, $size, $size)
    $h.Dispose(); $bmp.Dispose()
    return $out
}

# Icon entry as a 32-bit DIB: BITMAPINFOHEADER (height doubled: XOR image + AND mask), BGRA
# rows bottom-up, then a 1-bit AND mask of zeros (the alpha channel does the masking).
function Get-DibBytes([System.Drawing.Bitmap]$bmp) {
    $n = $bmp.Width
    $maskStride = [int]([Math]::Ceiling($n / 32.0) * 4)
    $ms = New-Object System.IO.MemoryStream
    $w = New-Object System.IO.BinaryWriter $ms
    $w.Write([UInt32]40); $w.Write([Int32]$n); $w.Write([Int32](2 * $n))
    $w.Write([UInt16]1); $w.Write([UInt16]32); $w.Write([UInt32]0)
    $w.Write([UInt32]($n * $n * 4 + $maskStride * $n))
    $w.Write([Int32]0); $w.Write([Int32]0); $w.Write([UInt32]0); $w.Write([UInt32]0)
    for ($y = $n - 1; $y -ge 0; $y--) {
        for ($x = 0; $x -lt $n; $x++) {
            $c = $bmp.GetPixel($x, $y)
            $w.Write([Byte]$c.B); $w.Write([Byte]$c.G); $w.Write([Byte]$c.R); $w.Write([Byte]$c.A)
        }
    }
    $w.Write((New-Object Byte[] ($maskStride * $n)))
    $w.Flush()
    return ,($ms.ToArray())
}

# ── Image data per size: PNG for 256 px, DIB below (the classic layout every reader accepts)
$pngs = @()
foreach ($s in $SIZES) {
    $bmp = New-IconBitmap $s
    if ($s -ge 256) {
        $ms = New-Object System.IO.MemoryStream
        $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
        $bmp.Save((Join-Path $PSScriptRoot 'optimizer_app_icon.png'), [System.Drawing.Imaging.ImageFormat]::Png)
        $pngs += ,($ms.ToArray())
    } else {
        $pngs += ,(Get-DibBytes $bmp)
    }
    $bmp.Dispose()
}

# ── .ico: ICONDIR, one ICONDIRENTRY per size, then the PNG data ────────
$ico = New-Object System.IO.MemoryStream
$w = New-Object System.IO.BinaryWriter $ico
$w.Write([UInt16]0); $w.Write([UInt16]1); $w.Write([UInt16]$SIZES.Count)
$offset = 6 + 16 * $SIZES.Count
for ($i = 0; $i -lt $SIZES.Count; $i++) {
    $dim = if ($SIZES[$i] -ge 256) { 0 } else { $SIZES[$i] }   # 0 means 256
    $w.Write([Byte]$dim); $w.Write([Byte]$dim); $w.Write([Byte]0); $w.Write([Byte]0)
    $w.Write([UInt16]1); $w.Write([UInt16]32)
    $w.Write([UInt32]$pngs[$i].Length); $w.Write([UInt32]$offset)
    $offset += $pngs[$i].Length
}
foreach ($p in $pngs) { $w.Write($p) }
$w.Flush()
[System.IO.File]::WriteAllBytes((Join-Path $PSScriptRoot 'optimizer_app_icon.ico'), $ico.ToArray())
Write-Output ("Wrote optimizer_app_icon.png and optimizer_app_icon.ico ({0} sizes, {1:N0} bytes)" -f $SIZES.Count, $ico.Length)
