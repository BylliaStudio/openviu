# Copyright (c) 2026 BylliaStudio. Openviu.
# Condiciones de uso en LICENSE. Creditos en NOTICE.
<#
  Compila el instalador de Windows y monta la carpeta para repartir:

    powershell -ExecutionPolicy Bypass -File tools\instalador\build.ps1 [-SinApk]

  Resultado: output\Openviu-Instalador\  (y output\Openviu-Instalador.zip)
    Instalar Openviu.exe   el programa (ventana: IP de la tele -> Instalar)
    Openviu.apk            el lanzador (build\app\outputs\flutter-apk\app-release.apk)
    adb\                   adb de Google (SDK Platform Tools) con su licencia
    LEEME.txt              instrucciones
  Sin -SinApk, antes compila el APK (solo ARM 32 y 64 bits: las teles no usan x86).
#>
param([switch]$SinApk)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$here = $PSScriptRoot
$root = (Resolve-Path (Join-Path $here '..\..')).Path
$out = Join-Path $root 'output\Openviu-Instalador'
$tmp = Join-Path $env:TEMP 'openviu-instalador-build'
New-Item -ItemType Directory -Force $tmp | Out-Null

# 1. APK del lanzador.
if (-not $SinApk) {
    Push-Location $root
    try { flutter build apk --release --target-platform android-arm,android-arm64; if ($LASTEXITCODE -ne 0) { throw 'flutter build fallo' } } finally { Pop-Location }
}
$apk = Join-Path $root 'build\app\outputs\flutter-apk\app-release.apk'
if (-not (Test-Path $apk)) { throw "No existe $apk (compila sin -SinApk)." }

# 2. adb (de SDK Platform Tools).
$pt = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools'
if (-not (Test-Path (Join-Path $pt 'adb.exe'))) { throw "No encuentro adb en $pt" }

# 3. Icono: la marca blanca sobre un cuadrado oscuro redondeado (PNG de 256 dentro de un .ico).
$mark = Join-Path $root 'assets\branding\openviu-mark.png'
$icoPng = Join-Path $tmp 'icon256.png'
$bmp = New-Object System.Drawing.Bitmap 256, 256
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'; $g.InterpolationMode = 'HighQualityBicubic'
$path = New-Object System.Drawing.Drawing2D.GraphicsPath
$r = 56; $s = 255
$path.AddArc(0, 0, $r, $r, 180, 90); $path.AddArc($s - $r, 0, $r, $r, 270, 90)
$path.AddArc($s - $r, $s - $r, $r, $r, 0, 90); $path.AddArc(0, $s - $r, $r, $r, 90, 90); $path.CloseFigure()
$g.FillPath((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(22, 22, 24))), $path)
$img = [System.Drawing.Image]::FromFile($mark)
$g.DrawImage($img, 36, 36, 184, 184)
$img.Dispose(); $g.Dispose()
$bmp.Save($icoPng, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
$pngBytes = [IO.File]::ReadAllBytes($icoPng)
$ico = Join-Path $tmp 'openviu.ico'
$ms = New-Object IO.MemoryStream
$bw = New-Object IO.BinaryWriter $ms
$bw.Write([uint16]0); $bw.Write([uint16]1); $bw.Write([uint16]1)           # cabecera ICO
$bw.Write([byte]0); $bw.Write([byte]0); $bw.Write([byte]0); $bw.Write([byte]0)  # 256x256
$bw.Write([uint16]1); $bw.Write([uint16]32); $bw.Write([uint32]$pngBytes.Length); $bw.Write([uint32]22)
$bw.Write($pngBytes); $bw.Flush()
[IO.File]::WriteAllBytes($ico, $ms.ToArray())

# 4. Compilar con el csc.exe de .NET Framework (viene con Windows).
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$exe = Join-Path $tmp 'Instalar Openviu.exe'
& $csc /nologo /target:winexe /optimize+ /codepage:65001 "/out:$exe" "/win32icon:$ico" "/win32manifest:$(Join-Path $here 'app.manifest')" `
    "/resource:$mark,logo.png" /r:System.dll /r:System.Core.dll /r:System.Drawing.dll /r:System.Windows.Forms.dll `
    (Join-Path $here 'OpenviuInstalador.cs')
if ($LASTEXITCODE -ne 0) { throw 'csc fallo' }

# 5. Montar la carpeta.
if (Test-Path $out) { Remove-Item -Recurse -Force $out }
New-Item -ItemType Directory -Force (Join-Path $out 'adb') | Out-Null
Copy-Item $exe $out
Copy-Item $apk (Join-Path $out 'Openviu.apk')
foreach ($f in 'adb.exe', 'AdbWinApi.dll', 'AdbWinUsbApi.dll', 'libwinpthread-1.dll', 'NOTICE.txt') {
    $p = Join-Path $pt $f
    if (Test-Path $p) { Copy-Item $p (Join-Path $out 'adb') }
}
Copy-Item (Join-Path $here 'LEEME.txt') $out
foreach ($f in 'LICENSE', 'NOTICE') { $p = Join-Path $root $f; if (Test-Path $p) { Copy-Item $p (Join-Path $out "$f.txt") } }

$zip = "$out.zip"
if (Test-Path $zip) { Remove-Item $zip }
Compress-Archive -Path (Join-Path $out '*') -DestinationPath $zip

# 6. Huellas SHA-256 para publicarlas junto a la descarga (quien baje los archivos puede
#    comprobar que son exactamente estos: Get-FileHash archivo).
$sums = Join-Path (Split-Path $out) 'SHA256SUMS.txt'
$lines = foreach ($f in @($zip, (Join-Path $out 'Openviu.apk'), (Join-Path $out 'Instalar Openviu.exe'))) {
    '{0}  {1}' -f (Get-FileHash $f -Algorithm SHA256).Hash.ToLower(), (Split-Path $f -Leaf)
}
[IO.File]::WriteAllLines($sums, $lines)
Write-Host "Listo: $out" -ForegroundColor Green
Write-Host "       $zip ($([math]::Round((Get-Item $zip).Length / 1MB)) MB)" -ForegroundColor Green
