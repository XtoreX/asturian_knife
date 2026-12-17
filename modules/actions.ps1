# Registro, ejecución de tareas en consola propia y ventanas de acciones rápidas / herramientas externas

$DirLogs = Join-Path $Base 'logs'
$FicheroLog = Join-Path $DirLogs ("{0}_{1}.log" -f $env:COMPUTERNAME, (Get-Date -Format 'yyyyMMdd'))

function Write-Registro {
    param([string]$Texto)
    try {
        if (-not (Test-Path -LiteralPath $DirLogs)) { [void](New-Item -ItemType Directory -Path $DirLogs) }
        $linea = "{0}  [{1}\{2}]  {3}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $env:USERDOMAIN, $env:USERNAME, $Texto
        Add-Content -LiteralPath $FicheroLog -Value $linea -Encoding UTF8
    } catch {
        # Un fallo del registro no debe parar el panel, pero se avisa
        $textoEstado.Text = 'AVISO: no se puede escribir en el registro'
    }
}

# Convierte un texto en un literal de PowerShell entre comillas simples
function ConvertTo-Literal {
    param([string]$Texto)
    return "'" + [System.Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent($Texto) + "'"
}

# Lanza un código PowerShell en su propia consola (elevada si hace falta) con registro y cuenta atrás
function Start-Tarea {
    param([string]$Nombre, [string]$Codigo, [bool]$RequiereAdmin, [bool]$AutoCierre)
    try {
        if (-not (Test-Path -LiteralPath $DirLogs)) { [void](New-Item -ItemType Directory -Path $DirLogs) }
        $segundos = 0
        if ($AutoCierre -and -not [int]::TryParse([string]$Config.CierreConsolaSegundos, [ref]$segundos)) { $segundos = 0 }
        $cabecera = @(
            "`$SegundosCierre = $segundos"
            "`$FicheroLog = $(ConvertTo-Literal $FicheroLog)"
            "`$DirBase = $(ConvertTo-Literal $Base)"
            "`$FormatoNombre = $(ConvertTo-Literal ([string]$Config.FormatoNombre))"
            "`$NombreTarea = $(ConvertTo-Literal $Nombre)"
            "`$ErrorActionPreference = 'Stop'"
            ". $(ConvertTo-Literal (Join-Path $Base 'modules\_common.ps1'))"
        ) -join "`r`n"
        $cuerpo = @'
Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue
$Host.UI.RawUI.WindowTitle = $NombreTarea
Anotar "INICIO: $NombreTarea"
Paso $NombreTarea {
__CODIGO__
}
$resultado = if ($global:Nav.Fallos) { "FINALIZADO CON $($global:Nav.Fallos) AVISO(S)/ERROR(ES)" } else { 'FINALIZADO sin errores detectados' }
Anotar "${resultado}: $NombreTarea"
Write-Host "`n$resultado. Revise la salida anterior." -ForegroundColor Yellow
# Con errores la ventana siempre espera
if ($global:Nav.Fallos) { $SegundosCierre = 0 }
Cerrar-Consola $SegundosCierre
'@.Replace('__CODIGO__', $Codigo)

        $temporal = Join-Path $env:TEMP ("Navaja_{0}.ps1" -f [guid]::NewGuid().ToString('N'))
        Set-Content -LiteralPath $temporal -Value ($cabecera, $cuerpo) -Encoding UTF8
        $p = @{
            FilePath     = Join-Path $PSHOME 'powershell.exe'
            ArgumentList = "-NoProfile -ExecutionPolicy Bypass -File `"$temporal`""
        }
        if ($RequiereAdmin -and -not $EsAdmin) { $p.Verb = 'RunAs' }
        Start-Process @p
        Write-Registro "Lanzada tarea: $Nombre"
    } catch {
        if ($temporal) { Remove-Item -LiteralPath $temporal -Force -ErrorAction SilentlyContinue }
        Write-Registro "No se pudo lanzar: $Nombre. $($_.Exception.Message)"
        Show-Aviso "No se ha podido lanzar '$Nombre'.`r`n$($_.Exception.Message)"
    }
}

# Ventana de acciones a partir de un CSV (Grupo;Nombre;Admin;MinBuild;AutoCierre;Descripcion;Codigo)
function Show-Acciones {
    param(
        [string]$Fichero = 'actions.csv',
        [string]$Titulo = 'Acciones rápidas',
        [switch]$Externa
    )
    $ruta = Join-Path $Base $Fichero
    if (-not (Test-Path -LiteralPath $ruta)) { Show-Aviso "No se encuentra $ruta"; return }
    $acciones = @(Import-Csv -LiteralPath $ruta -Delimiter ';' -Encoding UTF8 |
        Where-Object { $_.Nombre -and $_.Codigo -and (-not $_.MinBuild -or $Build -ge [int]$_.MinBuild) })

    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = $Titulo
    $dlg.Size = New-Object System.Drawing.Size(850, 520)
    $dlg.StartPosition = 'CenterParent'
    $dlg.Font = $form.Font

    $lv = New-Object System.Windows.Forms.ListView
    $lv.Dock = 'Fill'; $lv.View = 'Details'; $lv.FullRowSelect = $true
    $lv.MultiSelect = $false; $lv.HideSelection = $false
    [void]$lv.Columns.Add('Acción', 270)
    [void]$lv.Columns.Add('Admin', 55)
    [void]$lv.Columns.Add('Qué hace', 480)
    foreach ($a in $acciones) {
        $grupo = $lv.Groups | Where-Object { $_.Header -eq $a.Grupo } | Select-Object -First 1
        if (-not $grupo) {
            $grupo = New-Object System.Windows.Forms.ListViewGroup([string]$a.Grupo)
            [void]$lv.Groups.Add($grupo)
        }
        $item = New-Object System.Windows.Forms.ListViewItem([string]$a.Nombre)
        [void]$item.SubItems.Add($(if ($a.Admin -eq 'SI') { 'Sí' } else { '' }))
        [void]$item.SubItems.Add([string]$a.Descripcion)
        $item.Group = $grupo
        $item.Tag = $a
        [void]$lv.Items.Add($item)
    }

    $ejecutar = {
        if ($lv.SelectedItems.Count -eq 0) { return }
        $a = $lv.SelectedItems[0].Tag
        if ($Externa) {
            $texto = "$($a.Nombre)`r`n`r`n$($a.Descripcion)`r`n`r`nSe va a DESCARGAR Y EJECUTAR código de Internet, sin revisarlo antes, con permisos de administrador:`r`n`r`n$($a.Codigo)`r`n`r`nEjecútelo solo si confía en el origen. ¿Continuar en $env:COMPUTERNAME?"
        } else {
            $texto = "$($a.Nombre)`r`n`r`n$($a.Descripcion)`r`n`r`n¿Ejecutar en $env:COMPUTERNAME?"
        }
        $r = [System.Windows.Forms.MessageBox]::Show($texto, 'Confirmar acción', 'YesNo', 'Warning', 'Button2')
        if ($r -eq 'Yes') { Start-Tarea -Nombre $a.Nombre -Codigo $a.Codigo -RequiereAdmin ($a.Admin -eq 'SI') -AutoCierre ($a.AutoCierre -eq 'SI') }
        else { Write-Registro "Cancelada: $($a.Nombre)" }
    }
    $btn = New-Object System.Windows.Forms.Button
    $btn.Text = 'Ejecutar...'; $btn.Dock = 'Bottom'; $btn.Height = 36
    $btn.Add_Click($ejecutar)
    $lv.Add_DoubleClick($ejecutar)

    $dlg.Controls.Add($lv)
    $dlg.Controls.Add($btn)
    [void]$dlg.ShowDialog($form)
    $dlg.Dispose()
}
