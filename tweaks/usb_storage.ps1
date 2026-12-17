#@ Nombre: Seguridad: gestionar almacenamiento USB y dispositivos extraíbles
#@ Grupo: Seguridad
#@ Descripcion: Permite bloquear el almacenamiento USB y los dispositivos extraíbles mediante servicios y políticas de Windows. Guarda los valores originales para poder restaurarlos. Opcionalmente permite mantener el bloqueo mediante una tarea programada al inicio.
#@ Aviso: El bloqueo puede impedir el uso de memorias USB, discos externos y otros dispositivos de almacenamiento. Compruebe que dispone de otro medio de recuperación.
#@ Riesgo: Medio
#@ Admin: SI
#@ Reinicio: SI

param(
    [ValidateSet('Estado', 'Aplicar', 'Revertir')]
    [string]$Accion = 'Estado',

    [switch]$Persistencia,

    [switch]$SinPersistencia
)

. (Join-Path $PSScriptRoot '_common.ps1')

$servicios = @(
    'USBSTOR',
    'UASPStor',
    'WpdUpFltr',
    'sdbus',
    'sdstor'
)

$rutaPolitica = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\RemovableStorageDevices'
$rutaExplorer = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer'

$nombreDenyAll = 'DenyAll'
$nombreAutoRun = 'NoDriveTypeAutoRun'

$basePersistencia = Join-Path $env:ProgramData 'AsturianKnife\usb_storage'
$scriptPersistencia = Join-Path $basePersistencia 'usb_storage_persistence.ps1'
$configPersistencia = Join-Path $basePersistencia 'usb_storage_config.json'
$nombreTarea = 'AsturianKnife_USB_Storage_Block'

function Set-ValorDirecto {
    param(
        [string]$Ruta,
        [string]$Nombre,
        [object]$Valor,
        [string]$Tipo
    )

    if (-not (Test-Path $Ruta)) {
        New-Item -Path $Ruta -Force | Out-Null
    }

    New-ItemProperty `
        -Path $Ruta `
        -Name $Nombre `
        -Value $Valor `
        -PropertyType $Tipo `
        -Force | Out-Null
}

function Remove-ValorDirecto {
    param(
        [string]$Ruta,
        [string]$Nombre
    )

    if (Test-Path $Ruta) {
        Remove-ItemProperty -Path $Ruta -Name $Nombre -ErrorAction SilentlyContinue
    }
}

function Instalar-Persistencia {
    Exigir-Admin

    if (-not (Test-Path $basePersistencia)) {
        New-Item -Path $basePersistencia -ItemType Directory -Force | Out-Null
    }

    $origen = Join-Path $PSScriptRoot 'usb_storage_persistence.ps!'

    if (-not (Test-Path $origen)) {
        throw "No se encuentra el auxiliar: $origen"
    }

    Copy-Item -Path $origen -Destination $scriptPersistencia -Force

    $config = @{
        Services        = $servicios
        DenyAll         = $true
        DisableAutoRun  = $true
    }

    $config | ConvertTo-Json -Depth 4 |
        Set-Content -Path $configPersistencia -Encoding UTF8

    $accionTarea = New-ScheduledTaskAction `
        -Execute 'powershell.exe' `
        -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$scriptPersistencia`""

    $triggerTarea = New-ScheduledTaskTrigger -AtStartup

    $principalTarea = New-ScheduledTaskPrincipal `
        -UserId 'SYSTEM' `
        -LogonType ServiceAccount `
        -RunLevel Highest

    Register-ScheduledTask `
        -TaskName $nombreTarea `
        -Action $accionTarea `
        -Trigger $triggerTarea `
        -Principal $principalTarea `
        -Force | Out-Null

    Write-Host "  -> persistencia instalada: $nombreTarea"
}

function Quitar-Persistencia {
    Exigir-Admin

    Unregister-ScheduledTask `
        -TaskName $nombreTarea `
        -Confirm:$false `
        -ErrorAction SilentlyContinue

    if (Test-Path $basePersistencia) {
        Remove-Item -Path $basePersistencia -Recurse -Force
    }

    Write-Host '  -> persistencia eliminada'
    Write-Host 'El bloqueo actual no se ha modificado.'
}

switch ($Accion) {
    'Estado' {
        $bloqueado = $true
        $encontrados = 0

        foreach ($s in $servicios) {
            $rutaServicio = "HKLM:\SYSTEM\CurrentControlSet\Services\$s"

            if (Test-Path $rutaServicio) {
                $encontrados++
                $valor = Get-ValorRegistro $rutaServicio 'Start'

                if ($valor -ne 4) {
                    $bloqueado = $false
                }
            }
        }

        $deny = Get-ValorRegistro $rutaPolitica $nombreDenyAll
        $autorun = Get-ValorRegistro $rutaExplorer $nombreAutoRun

        if ($deny -ne 1 -or $autorun -ne 255) {
            $bloqueado = $false
        }

        if ($encontrados -gt 0 -and $bloqueado) {
            'Aplicado'
        } else {
            'No aplicado'
        }

        $tarea = Get-ScheduledTask `
            -TaskName $nombreTarea `
            -ErrorAction SilentlyContinue

        if ($tarea) {
            Write-Host 'Persistencia: instalada'
        } else {
            Write-Host 'Persistencia: no instalada'
        }
    }


    'Aplicar' {
        Exigir-Admin

        foreach ($s in $servicios) {
            $rutaServicio = "HKLM:\SYSTEM\CurrentControlSet\Services\$s"

            if (Test-Path $rutaServicio) {
                Set-ValorRegistro `
                    -Ruta $rutaServicio `
                    -Nombre 'Start' `
                    -Valor 4 `
                    -Tipo DWord `
                    -Etiqueta "USB_Service_$s"

                Write-Host "  -> servicio bloqueado: $s"
            } else {
                Write-Host "  -> servicio no presente: $s" -ForegroundColor Yellow
            }
        }

        Set-ValorRegistro `
            -Ruta $rutaPolitica `
            -Nombre $nombreDenyAll `
            -Valor 1 `
            -Tipo DWord `
            -Etiqueta 'USB_Policy_DenyAll'

        Set-ValorRegistro `
            -Ruta $rutaExplorer `
            -Nombre $nombreAutoRun `
            -Valor 255 `
            -Tipo DWord `
            -Etiqueta 'USB_Policy_NoDriveTypeAutoRun'

        Write-Host '  -> política de dispositivos extraíbles aplicada'
        Write-Host '  -> AutoRun deshabilitado'

        Instalar-Persistencia

        Write-Host 'Hecho. Bloqueo aplicado y persistencia instalada.' -ForegroundColor Green
        Write-Host 'Reinicie el equipo para aplicar todos los cambios.'
    }

    'Revertir' {
        Exigir-Admin

        foreach ($s in $servicios) {
            $rutaServicio = "HKLM:\SYSTEM\CurrentControlSet\Services\$s"

            if (Test-Path $rutaServicio) {
                if (Restore-ValorRegistro `
                    -Ruta $rutaServicio `
                    -Nombre 'Start' `
                    -Etiqueta "USB_Service_$s") {

                    Write-Host "  -> restaurado: $s"
                } else {
                    Set-ValorDirecto `
                        -Ruta $rutaServicio `
                        -Nombre 'Start' `
                        -Valor 3 `
                        -Tipo 'DWord'

                    Write-Host "  -> ${s}: sin backup, establecido Start=3" -ForegroundColor Yellow
                }
            } else {
                Write-Host "  -> servicio no presente: $s" -ForegroundColor Yellow
            }
        }

        if (-not (Restore-ValorRegistro `
            -Ruta $rutaPolitica `
            -Nombre $nombreDenyAll `
            -Etiqueta 'USB_Policy_DenyAll')) {

            Remove-ValorDirecto -Ruta $rutaPolitica -Nombre $nombreDenyAll
            Write-Host '  -> DenyAll eliminado (sin backup)'
        }

        if (-not (Restore-ValorRegistro `
            -Ruta $rutaExplorer `
            -Nombre $nombreAutoRun `
            -Etiqueta 'USB_Policy_NoDriveTypeAutoRun')) {

            Remove-ValorDirecto -Ruta $rutaExplorer -Nombre $nombreAutoRun
            Write-Host '  -> NoDriveTypeAutoRun eliminado (sin backup)'
        }

        Quitar-Persistencia

        Write-Host 'Hecho. Bloqueo revertido y persistencia eliminada.' -ForegroundColor Green
        Write-Host 'Reinicie el equipo para aplicar los cambios.'
    }

}
