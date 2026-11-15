# Copyright (c) 2026 BylliaStudio. Openviu.
# Condiciones de uso en LICENSE. Créditos en NOTICE.

# Deriva los tamaños de producción del original de ImageGen, sin dependencias.
param([string]$Source = "$PSScriptRoot/../assets/branding/openviu-source.png")
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$projectRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$resRoot = Join-Path $projectRoot 'android/app/src/main/res'
$assetRoot = Join-Path $projectRoot 'assets/branding'
$sourceImage = [Drawing.Bitmap]::new([IO.Path]::GetFullPath($Source))

function New-Surface([int]$Width, [int]$Height) {
    $bitmap = [Drawing.Bitmap]::new($Width, $Height, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [Drawing.Graphics]::FromImage($bitmap)
    $graphics.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $graphics.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $graphics.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    return @{ Bitmap = $bitmap; Graphics = $graphics }
}

function Save-Surface($Surface, [string]$Path) {
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path)) | Out-Null
    $Surface.Bitmap.Save($Path, [Drawing.Imaging.ImageFormat]::Png)
    $Surface.Graphics.Dispose()
    $Surface.Bitmap.Dispose()
}

# Encuadre del símbolo conservando su transparencia. Muestreo suficiente para
# localizar el contenido y un margen adicional para los bordes antialias.
$left = $sourceImage.Width; $top = $sourceImage.Height; $right = 0; $bottom = 0
for ($y = 0; $y -lt $sourceImage.Height; $y += 3) {
    for ($x = 0; $x -lt $sourceImage.Width; $x += 3) {
        if ($sourceImage.GetPixel($x, $y).A -gt 48) {
            $left = [Math]::Min($left, $x); $right = [Math]::Max($right, $x)
            $top = [Math]::Min($top, $y); $bottom = [Math]::Max($bottom, $y)
        }
    }
}
if ($right -le $left -or $bottom -le $top) { throw 'El original no contiene un símbolo visible.' }
$left = [Math]::Max(0, $left - 6); $top = [Math]::Max(0, $top - 6)
$right = [Math]::Min($sourceImage.Width, $right + 7)
$bottom = [Math]::Min($sourceImage.Height, $bottom + 7)
$sourceRect = [Drawing.RectangleF]::new($left, $top, $right - $left, $bottom - $top)

function Draw-Mark($Graphics, [float]$X, [float]$Y, [float]$Size) {
    $scale = $Size / [Math]::Max($sourceRect.Width, $sourceRect.Height)
    $w = $sourceRect.Width * $scale; $h = $sourceRect.Height * $scale
    $target = [Drawing.RectangleF]::new($X + ($Size - $w) / 2, $Y + ($Size - $h) / 2, $w, $h)
    $Graphics.DrawImage($sourceImage, $target, $sourceRect, [Drawing.GraphicsUnit]::Pixel)
}

$mark = New-Surface 256 256
Draw-Mark $mark.Graphics 10 10 236
Save-Surface $mark (Join-Path $assetRoot 'openviu-mark.png')

# Iconos clásicos para Android anterior a 8 y launchers que no usan adaptive icons.
foreach ($density in @{mdpi=48; hdpi=72; xhdpi=96; xxhdpi=144; xxxhdpi=192}.GetEnumerator()) {
    $size = $density.Value
    $icon = New-Surface $size $size
    $icon.Graphics.Clear([Drawing.ColorTranslator]::FromHtml('#111315'))
    Draw-Mark $icon.Graphics ($size * 0.15) ($size * 0.15) ($size * 0.7)
    Save-Surface $icon (Join-Path $resRoot "mipmap-$($density.Key)/ic_launcher.png")
}

# Foreground transparente y margen seguro para las máscaras de Android.
$adaptive = New-Surface 432 432
Draw-Mark $adaptive.Graphics 116 116 200
Save-Surface $adaptive (Join-Path $resRoot 'drawable-nodpi/openviu_icon_foreground.png')

# Banner de TV 16:9: el nombre se compone con tipografía real para que quede exacto.
$banner = New-Surface 640 360
$banner.Graphics.Clear([Drawing.ColorTranslator]::FromHtml('#111315'))
Draw-Mark $banner.Graphics 80 80 200
$font = [Drawing.Font]::new('Segoe UI Semibold', 44, [Drawing.FontStyle]::Regular, [Drawing.GraphicsUnit]::Pixel)
$smallFont = [Drawing.Font]::new('Segoe UI', 17, [Drawing.FontStyle]::Regular, [Drawing.GraphicsUnit]::Pixel)
$soft = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml('#A0A4A8'))
$ink = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml('#F5F5F2'))
$banner.Graphics.DrawString('Openviu', $font, $ink, 300, 136)
$banner.Graphics.DrawString('Tu tele. Libre y rápida.', $smallFont, $soft, 303, 198)
$font.Dispose(); $smallFont.Dispose(); $soft.Dispose(); $ink.Dispose()
$banner.Bitmap.Save((Join-Path $assetRoot 'openviu-banner.png'), [Drawing.Imaging.ImageFormat]::Png)
Save-Surface $banner (Join-Path $resRoot 'drawable-nodpi/openviu_banner.png')

# Imagen de arranque con tamaño lógico estable (drawable-xhdpi: 192 px = 96 dp).
$splash = New-Surface 192 192
Draw-Mark $splash.Graphics 14 14 164
Save-Surface $splash (Join-Path $resRoot 'drawable-xhdpi/openviu_splash.png')
$sourceImage.Dispose()
Write-Output 'Logo, iconos, banner y splash de Openviu generados.'
