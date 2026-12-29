# Navaja Asturiana : caja de herramientas técnica portátil (Windows PowerShell 5.1)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

function Show-Aviso {
    param([string]$Texto, [string]$Icono = 'Warning')
    [void][System.Windows.Forms.MessageBox]::Show($Texto, 'Navaja Asturiana', 'OK', $Icono)
}

if ($PSVersionTable.PSVersion -lt [version]'5.1') {
    Show-Aviso 'Se necesita Windows PowerShell 5.1 o superior.' 'Error'
    exit 1
}

$ErrorActionPreference = 'Stop'

try {
    [System.Windows.Forms.Application]::EnableVisualStyles()

    $RutaScript = $PSCommandPath
    $Base = $PSScriptRoot
    $identidad = [Security.Principal.WindowsIdentity]::GetCurrent()
    $EsAdmin = (New-Object Security.Principal.WindowsPrincipal($identidad)).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)

    # --- Configuración ---
    $Config = @{
        NombreTaller = 'Mi Taller'; Titulo = 'Navaja Asturiana'; Telefono = ''; Direccion = ''; Logo = ''; Tecnico = ''
        FormatoNombre = '{FECHAHORA}_{HOST}'; Separadores = $true; CierreConsolaSegundos = 8; EventosMaximo = 3000
    }
    $rutaConfig = Join-Path $Base 'config.json'
    if (Test-Path -LiteralPath $rutaConfig) {
        try {
            $json = Get-Content -LiteralPath $rutaConfig -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($p in $json.PSObject.Properties) { $Config[$p.Name] = $p.Value }
        } catch {
            Show-Aviso "config.json no es válido. Se usan los valores por defecto.`r`n$($_.Exception.Message)"
        }
    }

    # Variables que usan los módulos y las consolas de tareas
    $DirBase = $Base
    $FormatoNombre = [string]$Config.FormatoNombre
    if ([string]::IsNullOrWhiteSpace($FormatoNombre)) { $FormatoNombre = '{FECHAHORA}_{HOST}'; $Config.FormatoNombre = $FormatoNombre }
    $Sesion = @{ Tecnico = '' }

    # --- Datos del sistema ---
    $RegWin = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $Build = [int]$RegWin.CurrentBuildNumber
    $EsHome = $RegWin.EditionID -like 'Core*'
    $Sys32 = Join-Path $env:SystemRoot 'System32'

    # Devuelve la ruta completa del comando, o $null si no existe
    function Resolve-Comando {
        param([string]$Comando)
        $Comando = [Environment]::ExpandEnvironmentVariables($Comando)
        if ([IO.Path]::IsPathRooted($Comando)) {
            if (Test-Path -LiteralPath $Comando -PathType Leaf) { return $Comando }
            return $null
        }
        foreach ($carpeta in @($Sys32, $env:SystemRoot, (Join-Path $Sys32 'WindowsPowerShell\v1.0'))) {
            $ruta = Join-Path $carpeta $Comando
            if (Test-Path -LiteralPath $ruta -PathType Leaf) { return $ruta }
        }
        $cmd = Get-Command $Comando -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) { return $cmd.Source }
        return $null
    }

    # Protocolo (ms-settings:, windowsdefender:...) frente a fichero
    function Test-Uri-Comando {
        param([string]$Comando)
        return $Comando -match '^[a-z][a-z0-9\-\.]+:'
    }

    # --- Catálogo ---
    $rutaCsv = Join-Path $Base 'shortcuts.csv'
    if (-not (Test-Path -LiteralPath $rutaCsv)) { throw "No se encuentra el catálogo: $rutaCsv" }

    $Accesos = @(Import-Csv -LiteralPath $rutaCsv -Delimiter ';' -Encoding UTF8 | Where-Object {
        if (-not $_.Nombre -or -not $_.Comando) { return $false }
        if ($_.MinBuild -and $Build -lt [int]$_.MinBuild) { return $false }
        if ($_.NoHome -eq 'SI' -and $EsHome) { return $false }
        if (Test-Uri-Comando $_.Comando) { return $true }
        return [bool](Resolve-Comando $_.Comando)
    })

    # --- Ventana ---
    $form = New-Object System.Windows.Forms.Form
    $modo = if ($EsAdmin) { 'Administrador' } else { 'Usuario estándar' }
    $form.Text = "$($Config.NombreTaller) - $($Config.Titulo) [$modo]"
    $form.Size = New-Object System.Drawing.Size(1050, 700)
    $form.MinimumSize = New-Object System.Drawing.Size(850, 550)
    $form.StartPosition = 'CenterScreen'
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 9)
    $form.KeyPreview = $true

    $lista = New-Object System.Windows.Forms.ListView
    $lista.Dock = 'Fill'
    $lista.View = 'Details'
    $lista.FullRowSelect = $true
    $lista.MultiSelect = $false
    $lista.HideSelection = $false
    $lista.ShowItemToolTips = $true
    [void]$lista.Columns.Add('Nombre', 240)
    [void]$lista.Columns.Add('Descripción', 320)
    [void]$lista.Columns.Add('Admin', 55)
    [void]$lista.Columns.Add('Categoría', 175)

    $categorias = New-Object System.Windows.Forms.ListBox
    $categorias.Dock = 'Left'
    $categorias.Width = 200
    $categorias.IntegralHeight = $false
    [void]$categorias.Items.Add('(Todas)')
    foreach ($c in ($Accesos | ForEach-Object { $_.Categoria } | Select-Object -Unique)) {
        [void]$categorias.Items.Add($c)
    }

    $panelBuscar = New-Object System.Windows.Forms.Panel
    $panelBuscar.Dock = 'Top'
    $panelBuscar.Height = 34
    $panelBuscar.Padding = New-Object System.Windows.Forms.Padding(6, 5, 6, 3)
    $buscar = New-Object System.Windows.Forms.TextBox
    $buscar.Dock = 'Fill'
    $etqBuscar = New-Object System.Windows.Forms.Label
    $etqBuscar.Text = 'Buscar (Ctrl+F):'
    $etqBuscar.Dock = 'Left'
    $etqBuscar.Width = 110
    $etqBuscar.TextAlign = 'MiddleLeft'
    $panelBuscar.Controls.Add($buscar)
    $panelBuscar.Controls.Add($etqBuscar)

    $chkSeparadores = New-Object System.Windows.Forms.CheckBox
    $chkSeparadores.Text = 'Separar por categorías'
    $chkSeparadores.Dock = 'Right'
    $chkSeparadores.Width = 180
    $chkSeparadores.Padding = New-Object System.Windows.Forms.Padding(10, 0, 0, 0)
    $chkSeparadores.Checked = ([string]$Config.Separadores -ne 'False')
    $panelBuscar.Controls.Add($chkSeparadores)
    # El cuadro de búsqueda (Fill) debe quedar delante para ocupar solo el hueco libre
    $buscar.BringToFront()
    $fuenteSeparador = New-Object System.Drawing.Font($form.Font, [System.Drawing.FontStyle]::Bold)

    $grupoFicha = New-Object System.Windows.Forms.GroupBox
    $grupoFicha.Text = 'Ficha del equipo'
    $grupoFicha.Dock = 'Top'
    $grupoFicha.Height = 185
    $ficha = New-Object System.Windows.Forms.TextBox
    $ficha.Dock = 'Fill'
    $ficha.Multiline = $true
    $ficha.ReadOnly = $true
    $ficha.ScrollBars = 'Both'
    $ficha.WordWrap = $false
    $ficha.Font = New-Object System.Drawing.Font('Consolas', 9)
    $grupoFicha.Controls.Add($ficha)

    $botones = New-Object System.Windows.Forms.FlowLayoutPanel
    $botones.Dock = 'Bottom'
    $botones.AutoSize = $true
    $botones.Padding = New-Object System.Windows.Forms.Padding(4)

    # Apartados (módulos) de la herramienta, en una barra superior
    $apartados = New-Object System.Windows.Forms.FlowLayoutPanel
    $apartados.Dock = 'Top'
    $apartados.AutoSize = $true
    $apartados.Padding = New-Object System.Windows.Forms.Padding(4)

    function New-BotonApartado {
        param([string]$Texto, [scriptblock]$Accion)
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $Texto
        $b.AutoSize = $true
        $b.Height = 32
        $b.Add_Click($Accion)
        $apartados.Controls.Add($b)
    }

    function New-Boton {
        param([string]$Texto, [scriptblock]$Accion)
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $Texto
        $b.AutoSize = $true
        $b.Height = 30
        $b.Add_Click($Accion)
        $botones.Controls.Add($b)
        return $b
    }

    $estado = New-Object System.Windows.Forms.StatusStrip
    $textoEstado = New-Object System.Windows.Forms.ToolStripStatusLabel
    [void]$estado.Items.Add($textoEstado)

    # El control con Dock=Fill se añade primero
    $form.Controls.Add($lista)
    $form.Controls.Add($categorias)
    $form.Controls.Add($panelBuscar)
    $form.Controls.Add($grupoFicha)
    $form.Controls.Add($apartados)
    $form.Controls.Add($botones)
    $form.Controls.Add($estado)

    # --- Funciones de la interfaz ---
    function Get-PrimerAcceso {
        foreach ($i in $lista.Items) { if ($i.Tag) { return $i } }
        return $null
    }

    function Update-Lista {
        $filtro = $buscar.Text.Trim()
        $cat = [string]$categorias.SelectedItem
        $lista.BeginUpdate()
        $lista.Items.Clear()
        $mostrados = 0
        $categoriaAnterior = $null
        $origen = $Accesos
        if ($chkSeparadores.Checked) {
            # Agrupa respetando el orden de aparición en el CSV
            $origen = @(foreach ($nombreCat in ($Accesos | ForEach-Object { $_.Categoria } | Select-Object -Unique)) {
                $Accesos | Where-Object { $_.Categoria -eq $nombreCat }
            })
        }
        foreach ($a in $origen) {
            # Al buscar se ignora la categoría seleccionada
            if (-not $filtro -and $cat -and $cat -ne '(Todas)' -and $a.Categoria -ne $cat) { continue }
            if ($filtro) {
                $texto = "$($a.Nombre) $($a.Descripcion) $($a.Comando) $($a.Argumentos) $($a.Categoria)"
                $comparador = [Globalization.CultureInfo]::CurrentCulture.CompareInfo
                $opciones = [Globalization.CompareOptions]'IgnoreCase, IgnoreNonSpace'
                if ($comparador.IndexOf($texto, $filtro, $opciones) -lt 0) { continue }
            }
            $item = New-Object System.Windows.Forms.ListViewItem([string]$a.Nombre)
            [void]$item.SubItems.Add([string]$a.Descripcion)
            [void]$item.SubItems.Add($(if ($a.Admin -eq 'SI') { 'Sí' } else { '' }))
            [void]$item.SubItems.Add([string]$a.Categoria)
            $item.ToolTipText = "$($a.Comando) $($a.Argumentos)".Trim()
            $item.Tag = $a
            if ($chkSeparadores.Checked -and $a.Categoria -ne $categoriaAnterior) {
                # Fila separadora: sin Tag, por lo que no ejecuta nada
                $sep = New-Object System.Windows.Forms.ListViewItem(([string]$a.Categoria).ToUpper())
                foreach ($i in 1..3) { [void]$sep.SubItems.Add('') }
                $sep.BackColor = [System.Drawing.Color]::FromArgb(207, 226, 243)
                $sep.ForeColor = [System.Drawing.Color]::FromArgb(20, 55, 90)
                $sep.Font = $fuenteSeparador
                [void]$lista.Items.Add($sep)
                $categoriaAnterior = $a.Categoria
            }
            [void]$lista.Items.Add($item)
            $mostrados++
        }
        $lista.EndUpdate()
        $primero = Get-PrimerAcceso
        if ($primero) { $primero.Selected = $true; $primero.Focused = $true }
        $textoEstado.Text = "$mostrados accesos mostrados de $($Accesos.Count) disponibles - $modo"
    }

    function Get-Seleccion {
        if ($lista.SelectedItems.Count -eq 0) { return $null }
        return $lista.SelectedItems[0].Tag
    }

    function Start-Acceso {
        param([switch]$ForzarAdmin)
        $a = Get-Seleccion
        if (-not $a) { return }
        try {
            $argumentos = [Environment]::ExpandEnvironmentVariables([string]$a.Argumentos)
            $p = @{}
            if (Test-Uri-Comando $a.Comando) {
                # Los protocolos de Windows no se elevan
                $p.FilePath = $a.Comando
            } else {
                $ruta = Resolve-Comando $a.Comando
                if ($ruta -like '*.msc') {
                    $p.FilePath = Join-Path $Sys32 'mmc.exe'
                    $p.ArgumentList = "`"$ruta`" $argumentos".Trim()
                } elseif ($ruta -like '*.cpl') {
                    $p.FilePath = Join-Path $Sys32 'control.exe'
                    $p.ArgumentList = "`"$ruta`" $argumentos".Trim()
                } else {
                    $p.FilePath = $ruta
                    if ($argumentos) { $p.ArgumentList = $argumentos }
                }
                $p.WorkingDirectory = $Sys32
                if (-not $EsAdmin -and ($ForzarAdmin -or $a.Admin -eq 'SI')) { $p.Verb = 'RunAs' }
            }
            Start-Process @p
            $textoEstado.Text = "Lanzado: $($a.Nombre)"
            Write-Registro "Acceso abierto: $($a.Nombre)"
        } catch {
            Show-Aviso "No se ha podido abrir '$($a.Nombre)'.`r`n$($_.Exception.Message)"
        }
    }

    function Get-Ficha {
        $lineas = New-Object System.Collections.Generic.List[string]
        # Cada bloque va protegido: si falla una consulta, se muestran las demás
        try {
            $cs = Get-CimInstance Win32_ComputerSystem
            $bios = Get-CimInstance Win32_BIOS
            $lineas.Add("Equipo    : $env:COMPUTERNAME   Usuario: $env:USERDOMAIN\$env:USERNAME")
            $lineas.Add("Modelo    : $($cs.Manufacturer) $($cs.Model)   N/S: $($bios.SerialNumber)   BIOS: $($bios.SMBIOSBIOSVersion)")
            $ram = '{0:N1} GB' -f ($cs.TotalPhysicalMemory / 1GB)
        } catch { $lineas.Add('Equipo    : no disponible'); $ram = 'no disponible' }
        try {
            $cpu = @(Get-CimInstance Win32_Processor)[0]
            $lineas.Add("CPU       : $($cpu.Name.Trim())   RAM utilizable: $ram")
        } catch { $lineas.Add('CPU       : no disponible') }
        try {
            $so = Get-CimInstance Win32_OperatingSystem
            $version = if ($RegWin.PSObject.Properties['DisplayVersion']) { $RegWin.DisplayVersion } else { $RegWin.ReleaseId }
            $activo = (Get-Date) - $so.LastBootUpTime
            $encendido = '{0} d {1} h {2} min' -f $activo.Days, $activo.Hours, $activo.Minutes
            $lineas.Add("Windows   : $($so.Caption) $version (build $Build) $($so.OSArchitecture)   Encendido: $encendido")
        } catch { $lineas.Add('Windows   : no disponible') }
        try {
            foreach ($d in (Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3')) {
                if ($d.Size) {
                    $lineas.Add(("Disco {0}  : {1:N1} GB libres de {2:N1} GB ({3:P0} libre)" -f `
                        $d.DeviceID, ($d.FreeSpace / 1GB), ($d.Size / 1GB), ($d.FreeSpace / $d.Size)))
                }
            }
        } catch { $lineas.Add('Discos    : no disponible') }
        try {
            $redes = @(foreach ($n in (Get-CimInstance Win32_NetworkAdapterConfiguration -Filter 'IPEnabled=TRUE')) {
                $ip = @($n.IPAddress | Where-Object { $_ -and $_ -notmatch ':' }) -join ', '
                if (-not $ip) { continue }
                $gw = @($n.DefaultIPGateway | Where-Object { $_ -and $_ -notmatch ':' -and $_ -ne '0.0.0.0' }) -join ', '
                New-Object psobject -Property @{ Nombre = [string]$n.Description; IP = $ip; GW = $gw }
            })
            # Primero las que tienen puerta de enlace; cada bloque, por nombre
            $redes = @($redes | Sort-Object @{ Expression = { if ($_.GW) { 0 } else { 1 } } }, Nombre)
            $ancho = 0
            foreach ($r in $redes) { if ($r.Nombre.Length -gt $ancho) { $ancho = $r.Nombre.Length } }
            foreach ($r in $redes) {
                $gw = if ($r.GW) { $r.GW } else { '-' }
                $lineas.Add("Red       : $($r.Nombre.PadRight($ancho)) : $($r.IP) : GW $gw")
            }
        } catch { $lineas.Add('Red       : no disponible') }
        return ($lineas -join "`r`n")
    }

    function Update-Ficha {
        $form.Cursor = 'WaitCursor'
        $ficha.Text = 'Recopilando datos...'
        $ficha.Refresh()
        $ficha.Text = Get-Ficha
        $ficha.Select(0, 0)
        # La altura se ajusta al número de líneas, con límites; el resto es para el listado
        $alto = @($ficha.Lines).Count * $ficha.Font.Height + [System.Windows.Forms.SystemInformation]::HorizontalScrollBarHeight + $ficha.Font.Height + 14
        $grupoFicha.Height = [Math]::Max(100, [Math]::Min($alto, 220))
        $form.Cursor = 'Default'
    }

    foreach ($modulo in '_common', 'actions', 'drivers', 'reports', 'events', 'tweaks', 'cleanup') {
        . (Join-Path $Base "modules\$modulo.ps1")
    }
    Write-Registro "Navaja Asturiana abierta ($modo)"

    # --- Botones ---
    New-BotonApartado 'Informe del equipo' { Show-InformeEquipo }
    New-BotonApartado 'Informe de red' { Show-InformeRed }
    New-BotonApartado 'Eventos' { Show-Eventos }
    New-BotonApartado 'Tweaks' { Show-Tweaks }
    New-BotonApartado 'Limpieza' { Show-Limpieza }
    New-BotonApartado 'Acciones rápidas' { Show-Acciones }
    New-BotonApartado 'Drivers' { Show-Drivers }
    New-BotonApartado 'Herramientas externas' { Show-Acciones -Fichero 'external_tools.csv' -Titulo 'Herramientas externas' -Externa }
    [void](New-Boton 'Abrir' { Start-Acceso })
    [void](New-Boton 'Abrir como administrador' { Start-Acceso -ForzarAdmin })
    [void](New-Boton 'Copiar comando' {
        $a = Get-Seleccion
        if ($a) {
            [System.Windows.Forms.Clipboard]::SetText("$($a.Comando) $($a.Argumentos)".Trim())
            $textoEstado.Text = 'Comando copiado'
        }
    })
    [void](New-Boton 'Copiar ficha' {
        if ($ficha.Text) {
            [System.Windows.Forms.Clipboard]::SetText($ficha.Text)
            $textoEstado.Text = 'Ficha copiada'
        }
    })
    [void](New-Boton 'Actualizar ficha' { Update-Ficha })
    $btnElevar = New-Boton 'Reiniciar como administrador' {
        try {
            Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -Verb RunAs -ArgumentList `
                "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$RutaScript`""
            $form.Close()
        } catch {
            $textoEstado.Text = 'Elevación cancelada o no permitida'
        }
    }
    $btnElevar.Enabled = -not $EsAdmin

    # --- Eventos ---
    $buscar.Add_TextChanged({ Update-Lista })
    $chkSeparadores.Add_CheckedChanged({ Update-Lista })
    $categorias.Add_SelectedIndexChanged({
        if ($buscar.Text) { $buscar.Clear() } else { Update-Lista }
    })
    $lista.Add_DoubleClick({ Start-Acceso })
    $lista.Add_KeyDown({
        if ($_.KeyCode -eq 'Return') { $_.SuppressKeyPress = $true; Start-Acceso }
    })
    $buscar.Add_KeyDown({
        if ($_.KeyCode -eq 'Return') { $_.SuppressKeyPress = $true; Start-Acceso }
        elseif ($_.KeyCode -eq 'Down' -and $lista.Items.Count -gt 0) {
            $_.SuppressKeyPress = $true
            [void]$lista.Focus()
            $primero = Get-PrimerAcceso
            if ($primero) { $primero.Selected = $true; $primero.Focused = $true }
        }
    })
    $form.Add_KeyDown({
        if ($_.Control -and $_.KeyCode -eq 'F') {
            $_.SuppressKeyPress = $true; [void]$buscar.Focus(); $buscar.SelectAll()
        } elseif ($_.KeyCode -eq 'Escape') {
            $_.SuppressKeyPress = $true; $buscar.Clear(); [void]$buscar.Focus()
        }
    })
    $form.Add_Shown({
        $form.Activate()
        $form.Refresh()
        Update-Ficha
        [void]$buscar.Focus()
    })

    $categorias.SelectedIndex = 0
    [void]$form.ShowDialog()
    $form.Dispose()
}
catch {
    Show-Aviso "Error en Navaja Asturiana:`r`n$($_.Exception.Message)`r`n`r`n$($_.InvocationInfo.PositionMessage)" 'Error'
    exit 1
}
