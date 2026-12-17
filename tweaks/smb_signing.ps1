#@ Nombre: Recursos compartidos: no exigir la firma SMB en el cliente
#@ Grupo: Red y recursos compartidos
#@ Descripcion: Windows 11 (24H2 y posteriores) exige firmar todas las conexiones SMB salientes, lo que impide conectar con NAS, impresoras y equipos antiguos que no firman. Pone RequireSecuritySignature = 0 en el cliente SMB.
#@ Aviso: Quita una protección contra la manipulación de la comunicación (ataques de intermediario). Aplíquelo solo si es necesario y en redes de confianza.
#@ Riesgo: Alto
#@ Admin: SI
#@ Reinicio: SI
param([ValidateSet('Estado', 'Aplicar', 'Revertir')][string]$Accion = 'Estado')
. (Join-Path $PSScriptRoot '_common.ps1')

$ruta = 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters'
$nombre = 'RequireSecuritySignature'

switch ($Accion) {
    'Estado' {
        if ((Get-ValorRegistro $ruta $nombre) -eq 0) { 'Aplicado' } else { 'No aplicado' }
    }
    'Aplicar' {
        Exigir-Admin
        Set-ValorRegistro -Ruta $ruta -Nombre $nombre -Valor 0 -Tipo DWord
        Write-Host "  -> $ruta\$nombre = 0"
        Write-Host 'Hecho. Reinicie el equipo para aplicar los cambios.' -ForegroundColor Green
    }
    'Revertir' {
        Exigir-Admin
        if (Restore-ValorRegistro -Ruta $ruta -Nombre $nombre) {
            Write-Host "  -> restaurado: $ruta\$nombre"
            Write-Host 'Hecho. Reinicie el equipo para aplicar los cambios.' -ForegroundColor Green
        } else {
            Write-Host 'No hay un valor anterior guardado de este equipo; no se ha cambiado nada.' -ForegroundColor Yellow
        }
    }
}
