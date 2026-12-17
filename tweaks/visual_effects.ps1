#@ Nombre: Efectos visuales: ajuste personalizado para rendimiento (todos los perfiles)
#@ Grupo: Rendimiento
#@ Descripcion: Aplica el ajuste de efectos visuales del script original (modo personalizado, sin animaciones de ventanas ni arrastre con contenido, con miniaturas y sombra de etiquetas) a todos los perfiles existentes y al perfil por defecto, para los usuarios nuevos.
#@ Aviso: Los cambios se ven al cerrar sesión (o reiniciar el Explorador desde esta ventana). Los valores anteriores se guardan para poder revertir.
#@ Riesgo: Bajo
#@ Admin: SI
#@ Reinicio: NO
param([ValidateSet('Estado', 'Aplicar', 'Revertir')][string]$Accion = 'Estado')
. (Join-Path $PSScriptRoot '_common.ps1')

# Valores del script original (visualEffects.bat)
$mascara = [byte[]](0x90, 0x12, 0x03, 0x80, 0x10, 0x00, 0x00, 0x00)
$ajustes = @(
    @{ Sub = 'Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects'; Nombre = 'VisualFXSetting'; Tipo = 'DWord'; Valor = 3 },
    @{ Sub = 'Control Panel\Desktop'; Nombre = 'UserPreferencesMask'; Tipo = 'Binary'; Valor = $mascara },
    @{ Sub = 'Control Panel\Desktop\WindowMetrics'; Nombre = 'MinAnimate'; Tipo = 'String'; Valor = '0' },
    @{ Sub = 'Control Panel\Desktop'; Nombre = 'DragFullWindows'; Tipo = 'String'; Valor = '0' },
    @{ Sub = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Nombre = 'ListviewShadow'; Tipo = 'DWord'; Valor = 1 },
    @{ Sub = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Nombre = 'IconsOnly'; Tipo = 'DWord'; Valor = 0 }
)

switch ($Accion) {
    'Estado' {
        # Se comprueba el usuario que ejecuta la ventana
        $fx = Get-ValorRegistro 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' 'VisualFXSetting'
        $m = Get-ValorRegistro 'HKCU:\Control Panel\Desktop' 'UserPreferencesMask'
        $iguales = $false
        if ($m -is [byte[]] -and $m.Length -ge 8) {
            $iguales = $true
            for ($i = 0; $i -lt 8; $i++) { if ($m[$i] -ne $mascara[$i]) { $iguales = $false } }
        }
        if ($fx -eq 3 -and $iguales) { 'Aplicado' } elseif ($fx -eq 3 -or $iguales) { 'Parcial' } else { 'No aplicado' }
    }
    'Aplicar' {
        Exigir-Admin
        Invoke-EnPerfiles -Accion {
            param($Raiz, $Etiqueta, $NombrePerfil)
            foreach ($a in $ajustes) {
                Set-ValorRegistro -Ruta ($Raiz + '\' + $a.Sub) -Nombre $a.Nombre -Valor $a.Valor -Tipo $a.Tipo -Etiqueta $Etiqueta
            }
            Write-Host "  -> aplicado: $NombrePerfil"
        }
        Write-Host 'Hecho. Cierre sesión o reinicie el Explorador para ver los cambios.' -ForegroundColor Green
    }
    'Revertir' {
        Exigir-Admin
        $cont = @{ N = 0 }
        Invoke-EnPerfiles -Accion {
            param($Raiz, $Etiqueta, $NombrePerfil)
            $n = 0
            foreach ($a in $ajustes) {
                if (Restore-ValorRegistro -Ruta ($Raiz + '\' + $a.Sub) -Nombre $a.Nombre -Etiqueta $Etiqueta) { $n++ }
            }
            if ($n -gt 0) { $cont.N += $n; Write-Host "  -> restaurado: $NombrePerfil" }
        }
        if ($cont.N -eq 0) { Write-Host 'No hay valores anteriores guardados de este equipo; no se ha cambiado nada.' -ForegroundColor Yellow }
        else { Write-Host 'Hecho. Cierre sesión o reinicie el Explorador para ver los cambios.' -ForegroundColor Green }
    }
}
