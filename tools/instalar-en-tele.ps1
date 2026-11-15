# Copyright (c) 2026 BylliaStudio. Openviu.
# Condiciones de uso en LICENSE. Créditos en NOTICE.
<#
.SYNOPSIS
  Instala Openviu en una tele Android TV / Google TV desde el PC (por red con ADB).

.DESCRIPTION
  1. Conecta con la tele (hay que aceptar "¿Permitir depuración?" en la tele la primera vez).
  2. Instala o actualiza el APK.
  3. Da los permisos de "Recientes" y "Reproduciendo ahora".
  4. Con -ComoInicio: desactiva el lanzador de Google y deja Openviu como pantalla de inicio.
  Con -Revertir: vuelve a activar el lanzador de Google (Openviu sigue instalado como app).

  Antes, en la tele: Ajustes → Sistema → Información → pulsar 7 veces "Compilación del SO"
  (activa Opciones de desarrollador) → Opciones de desarrollador → Depuración USB: activada.
  La IP de la tele está en Ajustes → Red e Internet → (tu red).

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools\instalar-en-tele.ps1 -Ip 192.168.1.50 -ComoInicio
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools\instalar-en-tele.ps1 -Ip 192.168.1.50 -Revertir
#>
param(
    [Parameter(Mandatory = $true)][string]$Ip,
    [string]$Apk,
    [string]$Adb,
    [switch]$ComoInicio,
    [switch]$Revertir
)

$ErrorActionPreference = 'Stop'
$Pkg = 'com.openviu.tv'

# Lanzadores de fábrica conocidos. En Google TV hay que quitar también el asistente
# (setupwraith): si no, su RecoveryActivity se abre en bucle como "inicio".
$Lanzadores = @(
    'com.google.android.apps.tv.launcherx',     # Google TV
    'com.google.android.tungsten.setupwraith',  # asistente de Google TV
    'com.google.android.tvlauncher',            # Android TV clásico
    'com.google.android.leanbacklauncher'       # Android TV antiguo
)

function Find-Adb {
    if ($Adb) { return $Adb }
    $cmd = Get-Command adb -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
    if (Test-Path $sdk) { return $sdk }
    throw 'No encuentro adb. Instala "SDK Platform Tools" de Google o pasa -Adb <ruta a adb.exe>.'
}

function Find-Apk {
    if ($Apk) { return $Apk }
    $here = $PSScriptRoot
    foreach ($p in @(
            (Join-Path $here 'Openviu.apk'),
            (Join-Path $here '..\output\instalar\Openviu.apk'),
            (Join-Path $here '..\build\app\outputs\flutter-apk\app-release.apk'))) {
        if (Test-Path $p) { return (Resolve-Path $p).Path }
    }
    throw 'No encuentro el APK. Compila con "flutter build apk --release" o pasa -Apk <ruta>.'
}

$adbExe = Find-Adb
$S = if ($Ip -match ':') { $Ip } else { "${Ip}:5555" }

function Invoke-Adb { & $adbExe -s $S @args }
function Shell([string]$c) { (& $adbExe -s $S shell $c) -join "`n" }

Write-Host "Conectando con $S ..." -ForegroundColor Cyan
& $adbExe connect $S | Out-Host
for ($i = 0; $i -lt 20; $i++) {
    $state = (& $adbExe -s $S get-state 2>$null)
    if ($state -eq 'device') { break }
    if ($i -eq 0) { Write-Host 'Si la tele pregunta "¿Permitir depuración?", marca "Permitir siempre" y acepta.' -ForegroundColor Yellow }
    Start-Sleep -Seconds 2
    & $adbExe connect $S | Out-Null
}
if ($state -ne 'device') { throw "No hay conexión con la tele ($S). Revisa la IP y que la depuración esté activada." }

if ($Revertir) {
    foreach ($p in $Lanzadores) {
        if ((Shell "pm list packages -d $p") -match "package:$p$") {
            Write-Host "Reactivando $p" ; Shell "pm enable $p" | Out-Host
        }
    }
    Write-Host 'Listo: pulsa Home y vuelve el lanzador original. Openviu sigue instalado como app.' -ForegroundColor Green
    return
}

$apkPath = Find-Apk
Write-Host "Instalando $apkPath ..." -ForegroundColor Cyan
Invoke-Adb install -r $apkPath | Out-Host
if ($LASTEXITCODE -ne 0) {
    throw 'Falló la instalación. Si dice INSTALL_FAILED_UPDATE_INCOMPATIBLE, había otra versión firmada con otra clave: desinstálala primero (adb uninstall com.openviu.tv).'
}

Write-Host 'Dando permisos (Recientes y Reproduciendo ahora)...' -ForegroundColor Cyan
Shell "appops set $Pkg GET_USAGE_STATS allow" | Out-Null
Shell "cmd notification allow_listener $Pkg/$Pkg.MediaListener" | Out-Null

if ($ComoInicio) {
    Write-Host 'Poniendo Openviu como pantalla de inicio...' -ForegroundColor Cyan
    foreach ($p in $Lanzadores) {
        if ((Shell "pm list packages -e $p") -match "package:$p$") {
            Write-Host "  Desactivando $p" ; Shell "pm disable-user --user 0 $p" | Out-Host
        }
    }
    Shell "cmd package set-home-activity $Pkg/.MainActivity" | Out-Null
    Shell 'input keyevent KEYCODE_HOME' | Out-Null
    $inicio = Shell 'cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME'
    if ($inicio -match $Pkg) {
        Write-Host 'Listo: Openviu es la pantalla de inicio. Para deshacerlo: -Revertir' -ForegroundColor Green
    } else {
        Write-Host "Ojo: el inicio sigue siendo otro:`n$inicio" -ForegroundColor Yellow
        Write-Host 'Esta tele tiene un lanzador de fábrica que no conozco; dímelo y lo añadimos a la lista.'
    }
} else {
    Shell "am start -n $Pkg/.MainActivity" | Out-Null
    Write-Host 'Listo: Openviu está instalado como app. Para que sea el inicio, repite con -ComoInicio.' -ForegroundColor Green
}
