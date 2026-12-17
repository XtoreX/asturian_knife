<#
.SYNOPSIS
    Reparación Event ID 447 (ESENT) - Corrupción en SRUDB.dat
.DESCRIPTION
    Ejecuta SFC, DISM y regenera la base de datos de diagnóstico de uso de recursos (SRUDB.dat).
#>

# Verificar permisos de Administrador
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Error "Este script requiere ejecutarse como Administrador."
    exit 1
}

Clear-Host
Write-Host "=== REPARANDO ERROR 447 ESENT ===" -ForegroundColor Cyan

# FASE 1: SFC
Write-Host "`n[FASE 1/3] Ejecutando SFC /SCANNOW (puede tardar varios minutos)..." -ForegroundColor Yellow
Start-Process -FilePath "sfc.exe" -ArgumentList "/scannow" -Wait -NoNewWindow

# FASE 2: DISM
Write-Host "`n[FASE 2/3] Ejecutando DISM (ScanHealth, CheckHealth y RestoreHealth)..." -ForegroundColor Yellow
$DismArgs = @(
    "/Online /Cleanup-Image /ScanHealth",
    "/Online /Cleanup-Image /CheckHealth",
    "/Online /Cleanup-Image /RestoreHealth"
)
foreach ($Arg in $DismArgs) {
    Write-Host "  -> dism.exe $Arg" -ForegroundColor DarkGray
    Start-Process -FilePath "dism.exe" -ArgumentList $Arg -Wait -NoNewWindow
}

# FASE 3: Servicio DPS y base de datos SRUDB.dat
Write-Host "`n[FASE 3/3] Deteniendo servicio DPS y regenerando SRUDB.dat..." -ForegroundColor Yellow
$ServicioDPS = Get-Service -Name "DPS" -ErrorAction SilentlyContinue

if ($ServicioDPS -and $ServicioDPS.Status -eq 'Running') {
    Write-Host "  -> Deteniendo servicio DPS..." -ForegroundColor DarkGray
    Stop-Service -Name "DPS" -Force -ErrorAction SilentlyContinue
    $ServicioDPS.WaitForStatus('Stopped', '00:00:30')
}

$RutaSruDb = "C:\Windows\System32\sru\SRUDB.dat"
if (Test-Path $RutaSruDb) {
    # Respaldo preventivo antes de eliminar
    Copy-Item -Path $RutaSruDb -Destination "$RutaSruDb.bak" -Force -ErrorAction SilentlyContinue
    Remove-Item -Path $RutaSruDb -Force -ErrorAction SilentlyContinue
    Write-Host "  -> Archivo SRUDB.dat eliminado (copia de seguridad creada en SRUDB.dat.bak)." -ForegroundColor Green
} else {
    Write-Host "  -> No se encontró SRUDB.dat (ya fue eliminado o no existe)." -ForegroundColor DarkGray
}

Write-Host "  -> Iniciando servicio DPS..." -ForegroundColor DarkGray
Start-Service -Name "DPS" -ErrorAction SilentlyContinue

Write-Host "`nFINALIZADO: Se recomienda reiniciar el equipo para completar la regeneración." -ForegroundColor Green
