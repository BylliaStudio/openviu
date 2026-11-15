# Copyright (c) 2026 BylliaStudio. Openviu.
# Condiciones de uso en LICENSE. Créditos en NOTICE.

# Recorte de márgenes y escalado de los originales de ImageGen, conservando el alfa.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$assetRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../assets/consoles'))
foreach ($console in @('ps5', 'xbox', 'switch')) {
    $source = [Drawing.Bitmap]::new((Join-Path $assetRoot "source/$console.png"))
    $left = $source.Width; $top = $source.Height; $right = 0; $bottom = 0
    for ($y = 0; $y -lt $source.Height; $y += 3) {
        for ($x = 0; $x -lt $source.Width; $x += 3) {
            if ($source.GetPixel($x, $y).A -gt 48) {
                $left = [Math]::Min($left, $x); $right = [Math]::Max($right, $x)
                $top = [Math]::Min($top, $y); $bottom = [Math]::Max($bottom, $y)
            }
        }
    }
    if ($right -le $left -or $bottom -le $top) { throw "Silueta vacía: $console" }
    $left = [Math]::Max(0, $left - 6); $top = [Math]::Max(0, $top - 6)
    $right = [Math]::Min($source.Width, $right + 7)
    $bottom = [Math]::Min($source.Height, $bottom + 7)
    $sourceRect = [Drawing.RectangleF]::new($left, $top, $right - $left, $bottom - $top)
    $scale = [Math]::Min(304 / $sourceRect.Width, 240 / $sourceRect.Height)
    $w = $sourceRect.Width * $scale; $h = $sourceRect.Height * $scale
    $target = [Drawing.Bitmap]::new(320, 256, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [Drawing.Graphics]::FromImage($target)
    $graphics.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $graphics.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $graphics.DrawImage($source, [Drawing.RectangleF]::new((320 - $w) / 2, (256 - $h) / 2, $w, $h), $sourceRect, [Drawing.GraphicsUnit]::Pixel)
    $target.Save((Join-Path $assetRoot "$console.png"), [Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose(); $target.Dispose(); $source.Dispose()
}
Write-Output 'Siluetas de PS5, Xbox y Switch preparadas.'
