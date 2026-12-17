#@ Nombre: Recursos compartidos: permitir acceso de invitado (sin credenciales)
#@ Grupo: Red y recursos compartidos
#@ Descripcion: Windows 11 (24H2 y posteriores) bloquea por defecto las conexiones de invitado a recursos compartidos SMB y pide unas credenciales que no existen. Activa AllowInsecureGuestAuth en las tres ubicaciones del script original (dos directivas y el cliente SMB).
#@ Aviso: El acceso de invitado no autentica ni protege la conexión. Úselo solo con equipos y NAS de confianza en redes controladas.
#@ Riesgo: Medio
#@ Admin: SI
#@ Reinicio: SI
param([ValidateSet('Estado', 'Aplicar', 'Revertir')][string]$Accion = 'Estado')
. (Join-Path $PSScriptRoot '_common.ps1')

$ubicaciones = @(
    'HKLM:\SOFTWARE\Policies\Microsoft\Windows\LanmanWorkstation',
    'HKLM:\SOFTWARE\WOW6432Node\Policies\Microsoft\Windows\LanmanWorkstation',
    'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters'
)
$nombre = 'AllowInsecureGuestAuth'

switch ($Accion) {
    'Estado' {
        $activos = 0
        foreach ($u in $ubicaciones) { if ((Get-ValorRegistro $u $nombre) -eq 1) { $activos++ } }
        if ($activos -eq $ubicaciones.Count) { 'Aplicado' } elseif ($activos -gt 0) { 'Parcial' } else { 'No aplicado' }
    }
    'Aplicar' {
        Exigir-Admin
        foreach ($u in $ubicaciones) {
            Set-ValorRegistro -Ruta $u -Nombre $nombre -Valor 1 -Tipo DWord
            Write-Host "  -> $u\$nombre = 1"
        }
        Write-Host 'Hecho. Reinicie el equipo para aplicar los cambios.' -ForegroundColor Green
    }
    'Revertir' {
        Exigir-Admin
        $n = 0
        foreach ($u in $ubicaciones) {
            if (Restore-ValorRegistro -Ruta $u -Nombre $nombre) { $n++; Write-Host "  -> restaurado: $u\$nombre" }
        }
        if ($n -eq 0) { Write-Host 'No hay valores anteriores guardados de este equipo; no se ha cambiado nada.' -ForegroundColor Yellow }
        else { Write-Host 'Hecho. Reinicie el equipo para aplicar los cambios.' -ForegroundColor Green }
    }
}
