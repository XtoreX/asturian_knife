#@ Nombre: Recursos compartidos: instalar el cliente SMB 1.0
#@ Grupo: Red y recursos compartidos
#@ Descripcion: Instala la característica SMB1Protocol-Client de Windows, necesaria solo para conectar con equipos muy antiguos que no admiten SMB 2 o superior. La comprobación del estado es aproximada.
#@ Aviso: SMB 1.0 es un protocolo obsoleto e inseguro. Instálelo solo si no hay otra opción y desinstálelo cuando deje de hacer falta.
#@ Riesgo: Alto
#@ Admin: SI
#@ Reinicio: SI
param([ValidateSet('Estado', 'Aplicar', 'Revertir')][string]$Accion = 'Estado')
. (Join-Path $PSScriptRoot '_common.ps1')

switch ($Accion) {
    'Estado' {
        if (Test-Path -LiteralPath (Join-Path $env:SystemRoot 'System32\drivers\mrxsmb10.sys')) { 'Aplicado' } else { 'No aplicado' }
    }
    'Aplicar' {
        Exigir-Admin
        & dism.exe /online /enable-feature /featurename:SMB1Protocol-Client /all /norestart
        if ($LASTEXITCODE -eq 3010) {
            $global:LASTEXITCODE = 0
            Write-Host 'Hecho. Es necesario reiniciar el equipo para completar la instalación.' -ForegroundColor Green
        }
    }
    'Revertir' {
        Exigir-Admin
        & dism.exe /online /disable-feature /featurename:SMB1Protocol-Client /norestart
        if ($LASTEXITCODE -eq 3010) {
            $global:LASTEXITCODE = 0
            Write-Host 'Hecho. Es necesario reiniciar el equipo para completar la desinstalación.' -ForegroundColor Green
        }
    }
}
