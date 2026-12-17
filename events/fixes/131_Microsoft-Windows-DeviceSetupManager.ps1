<#
.SYNOPSIS
    Reparación Event ID 131 (Microsoft-Windows-DeviceSetupManager)
.DESCRIPTION
    Deshabilita el canal Admin de DeviceSetupManager y bloquea la descarga de metadatos de dispositivos desde red.
#>

# Verificar permisos de Administrador
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Error "Este script requiere ejecutarse como Administrador."
    exit 1
}

Write-Host "=== REPARANDO ERROR 131 (DeviceSetupManager) ===" -ForegroundColor Cyan

# 1. Configuración del canal de eventos WINEVT
$RutaChannel = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\Microsoft-Windows-DeviceSetupManager/Admin"
if (-not (Test-Path $RutaChannel)) {
    New-Item -Path $RutaChannel -Force | Out-Null
}

Set-ItemProperty -Path $RutaChannel -Name "OwningPublisher" -Value "{fcbb06bb-6a2a-46e3-abaa-246cb4e508b2}" -Type String
Set-ItemProperty -Path $RutaChannel -Name "Enabled"         -Value 0 -Type DWord
Set-ItemProperty -Path $RutaChannel -Name "Isolation"       -Value 1 -Type DWord
Set-ItemProperty -Path $RutaChannel -Name "ChannelAccess"   -Value "O:BAG:SYD:(A;;0xf0007;;;SY)(A;;0x7;;;BA)(A;;0x3;;;BO)(A;;0x5;;;SO)(A;;0x1;;;IU)(A;;0x3;;;SU)(A;;0x1;;;S-1-5-3)(A;;0x2;;;S-1-5-33)(A;;0x1;;;S-1-5-32-573)" -Type String
Set-ItemProperty -Path $RutaChannel -Name "Type"            -Value 0 -Type DWord
Write-Host "  -> Clave WINEVT\Channels\Microsoft-Windows-DeviceSetupManager/Admin actualizada." -ForegroundColor Green

# 2. Configuración de Device Metadata
$RutaMetadata = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Device Metadata"
if (-not (Test-Path $RutaMetadata)) {
    New-Item -Path $RutaMetadata -Force | Out-Null
}

Set-ItemProperty -Path $RutaMetadata -Name "BackOffInterval"                  -Value 5  -Type DWord
Set-ItemProperty -Path $RutaMetadata -Name "CheckBackMDNotRetrieved"          -Value 5  -Type DWord
Set-ItemProperty -Path $RutaMetadata -Name "CheckBackMDRetrieved"             -Value 8  -Type DWord
Set-ItemProperty -Path $RutaMetadata -Name "DeviceMetadataServiceURL"         -Value "http://dmd.metaservices.microsoft.com/dms/metadata.svc" -Type String
Set-ItemProperty -Path $RutaMetadata -Name "MaxRetryLimit"                    -Value 2  -Type DWord
Set-ItemProperty -Path $RutaMetadata -Name "PreventDeviceMetadataFromNetwork" -Value 1  -Type DWord
Set-ItemProperty -Path $RutaMetadata -Name "RequestBatchSize"                 -Value 25 -Type DWord # 0x19 en hexadecimal = 25 en decimal
Write-Host "  -> Clave Device Metadata configurada (PreventDeviceMetadataFromNetwork = 1)." -ForegroundColor Green

# 3. Asegurar subclave ActiveDownloads
$RutaActiveDownloads = "$RutaMetadata\ActiveDownloads"
if (-not (Test-Path $RutaActiveDownloads)) {
    New-Item -Path $RutaActiveDownloads -Force | Out-Null
    Write-Host "  -> Subclave ActiveDownloads verificada/creada." -ForegroundColor Green
}

Write-Host "`nFINALIZADO: Configuración de DeviceSetupManager aplicada correctamente." -ForegroundColor Green
