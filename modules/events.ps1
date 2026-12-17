# Visor de eventos ágil + catálogo de errores documentados + arreglos (events\fixes\*.ps1)

$DirEventos = Join-Path $Base 'events'
$RutaCatalogo = Join-Path $DirEventos 'error_catalog.json'

function Get-CatalogoEventos {
    $lista = @()
    if (Test-Path -LiteralPath $RutaCatalogo) {
        try {
            $datos = Get-Content -LiteralPath $RutaCatalogo -Raw -Encoding UTF8 | ConvertFrom-Json
            $lista = @($datos | ForEach-Object { $_ })
        } catch { Show-Aviso "El catálogo de errores no es válido:`r`n$($_.Exception.Message)" }
    }
    return @($lista)
}

function Save-CatalogoEventos {
    param($Lista)
    if (-not (Test-Path -LiteralPath $DirEventos)) { [void](New-Item -ItemType Directory -Path $DirEventos) }
    if (Test-Path -LiteralPath $RutaCatalogo) { Copy-Item -LiteralPath $RutaCatalogo -Destination "$RutaCatalogo.bak" -Force }
    $json = ConvertTo-Json -InputObject @($Lista) -Depth 4
    Set-Content -LiteralPath $RutaCatalogo -Value $json -Encoding UTF8
}

function Get-NombreFix {
    param([int]$Id, [string]$Provider)
    $limpio = $Provider -replace '[^a-zA-Z0-9\-]', '_'
    return "fixes\${Id}_${limpio}.ps1"
}

# Ruta del script de arreglo; solo se aceptan rutas dentro de la carpeta Eventos
function Get-RutaFix {
    param($Entrada)
    if (-not $Entrada -or -not $Entrada.FixFile) { return $null }
    try {
        $ruta = [IO.Path]::GetFullPath((Join-Path $DirEventos ([string]$Entrada.FixFile)))
        $raiz = [IO.Path]::GetFullPath($DirEventos).TrimEnd('\') + '\'
        if ($ruta.StartsWith($raiz, [StringComparison]::OrdinalIgnoreCase)) { return $ruta }
    } catch { }
    return $null
}

function Get-NivelTexto {
    param($Nivel)
    switch ([int]$Nivel) {
        1 { return 'Crítico' }
        2 { return 'Error' }
        3 { return 'Advertencia' }
        default { return 'Información' }
    }
}

function Get-TextoEvento {
    param($Evento)
    $m = $null
    try { $m = [string]$Evento.Message } catch { }
    if (-not $m) {
        $datos = @($Evento.Properties | ForEach-Object { [string]$_.Value }) -join ' | '
        $m = "(Sin texto descriptivo disponible.) Datos del evento: $datos"
    }
    return $m
}

function Read-Eventos {
    param([string[]]$Registros, [int[]]$Niveles, [datetime]$Desde, [int]$Max)
    $filtro = @{ LogName = $Registros; Level = $Niveles; StartTime = $Desde }
    try {
        return @(Get-WinEvent -FilterHashtable $filtro -MaxEvents $Max -ErrorAction Stop)
    } catch {
        if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') { return @() }
        throw
    }
}

function New-PlantillaFix {
    param($Entrada)
    $ruta = Get-RutaFix $Entrada
    if (-not $ruta) { throw 'La ruta del script no es válida (debe estar dentro de la carpeta Eventos).' }
    $carpeta = Split-Path $ruta -Parent
    if (-not (Test-Path -LiteralPath $carpeta)) { [void](New-Item -ItemType Directory -Path $carpeta -Force) }
    $plantilla = @"
<#
.SYNOPSIS
    Remediación / información para el Event ID $($Entrada.Id) ($($Entrada.Provider))
.DESCRIPTION
    $($Entrada.Descripcion)
.LINK
    $($Entrada.DocUrl)
#>

# Verificar permisos de administrador
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Error 'Este script requiere ejecutarse como administrador.'
    exit 1
}

Write-Host '=== Ejecutando módulo para ID $($Entrada.Id) - $($Entrada.Provider) ===' -ForegroundColor Cyan

# TODO: añadir aquí el diagnóstico, el mensaje informativo o la reparación.
"@
    Set-Content -LiteralPath $ruta -Value $plantilla -Encoding UTF8
    return $ruta
}

# Diálogo para crear o editar una entrada del catálogo; devuelve $true si se ha guardado
function Show-EditarCatalogo {
    param($Evento, $Entrada, [string]$DescripcionInicial)
    $id = [int]$Evento.Id
    $prov = [string]$Evento.ProviderName

    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = 'Ficha del evento en el catálogo'
    $dlg.ClientSize = New-Object System.Drawing.Size(620, 330)
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.Font = $form.Font

    $campos = @{}
    $y = 14
    $defs = @(@('Id', 'ID del evento'), @('Origen', 'Origen'), @('Categoria', 'Categoría'), @('Severidad', 'Prioridad'), @('Descripcion', 'Descripción'), @('DocUrl', 'Documentación (URL)'))
    foreach ($d in $defs) {
        $l = New-Object System.Windows.Forms.Label
        $l.Text = $d[1]; $l.Left = 14; $l.Top = $y + 3; $l.Width = 140
        $dlg.Controls.Add($l)
        if ($d[0] -eq 'Severidad') {
            $c = New-Object System.Windows.Forms.ComboBox
            $c.DropDownStyle = 'DropDownList'
            [void]$c.Items.AddRange([object[]]@('Alta', 'Media', 'Baja'))
        } else {
            $c = New-Object System.Windows.Forms.TextBox
        }
        $c.Left = 160; $c.Top = $y; $c.Width = 446
        if ($d[0] -eq 'Descripcion') { $c.Multiline = $true; $c.Height = 70; $y += 46 }
        $dlg.Controls.Add($c)
        $campos[$d[0]] = $c
        $y += 32
    }
    $campos.Id.Text = [string]$id; $campos.Id.ReadOnly = $true
    $campos.Origen.Text = $prov; $campos.Origen.ReadOnly = $true
    if ($Entrada) {
        $campos.Categoria.Text = [string]$Entrada.Categoria
        $campos.Descripcion.Text = [string]$Entrada.Descripcion
        $campos.DocUrl.Text = [string]$Entrada.DocUrl
        $sev = [string]$Entrada.SeveridadInterna
        $campos.Severidad.SelectedItem = $sev
    } else {
        $campos.Categoria.Text = 'Sin clasificar'
        $campos.Descripcion.Text = $DescripcionInicial
    }
    if ($campos.Severidad.SelectedIndex -lt 0) { $campos.Severidad.SelectedItem = 'Baja' }

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'Guardar'; $ok.Left = 440; $ok.Top = 292; $ok.Width = 80; $ok.DialogResult = 'OK'
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Cancelar'; $cancel.Left = 526; $cancel.Top = 292; $cancel.Width = 80; $cancel.DialogResult = 'Cancel'
    $dlg.Controls.Add($ok); $dlg.Controls.Add($cancel)
    $dlg.AcceptButton = $ok; $dlg.CancelButton = $cancel

    $resultado = $dlg.ShowDialog($form)
    $guardar = ($resultado -eq 'OK')
    $nuevo = $null
    if ($guardar) {
        $fix = if ($Entrada -and $Entrada.FixFile) { [string]$Entrada.FixFile } else { Get-NombreFix -Id $id -Provider $prov }
        $nuevo = [ordered]@{
            Id               = $id
            Provider         = $prov
            Categoria        = $campos.Categoria.Text.Trim()
            Descripcion      = $campos.Descripcion.Text.Trim()
            SeveridadInterna = [string]$campos.Severidad.SelectedItem
            DocUrl           = $campos.DocUrl.Text.Trim()
            FixFile          = $fix
        }
    }
    $dlg.Dispose()
    if (-not $guardar) { return $false }

    $resto = @(Get-CatalogoEventos | Where-Object { -not ([int]$_.Id -eq $id -and [string]$_.Provider -eq $prov) })
    $lista = @($resto) + @($nuevo)
    $lista = @($lista | Sort-Object { [int]$_.Id }, { [string]$_.Provider })
    Save-CatalogoEventos $lista
    Write-Registro "Catálogo de eventos actualizado: ID $id ($prov)"
    return $true
}

function Show-Eventos {
    $estado = @{ Listo = $false; Indice = @{}; Eventos = @(); Muestras = $null; ContMsg = 0; Truncado = $false }
    $max = 3000
    $m = 0
    if ($Config.EventosMaximo -and [int]::TryParse([string]$Config.EventosMaximo, [ref]$m) -and $m -gt 0) { $max = $m }

    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = "Eventos - $env:COMPUTERNAME"
    $dlg.Size = New-Object System.Drawing.Size(1220, 760)
    $dlg.MinimumSize = New-Object System.Drawing.Size(900, 560)
    $dlg.StartPosition = 'CenterParent'
    $dlg.Font = $form.Font
    $dlg.KeyPreview = $true

    # --- Filtros ---
    $arriba = New-Object System.Windows.Forms.FlowLayoutPanel
    $arriba.Dock = 'Top'; $arriba.AutoSize = $true
    $arriba.Padding = New-Object System.Windows.Forms.Padding(4)

    $cmbRegistro = New-Object System.Windows.Forms.ComboBox
    $cmbRegistro.DropDownStyle = 'DropDownList'; $cmbRegistro.Width = 150
    [void]$cmbRegistro.Items.AddRange([object[]]@('Sistema + Aplicación', 'Sistema', 'Aplicación'))
    $cmbRegistro.SelectedIndex = 0

    $cmbPeriodo = New-Object System.Windows.Forms.ComboBox
    $cmbPeriodo.DropDownStyle = 'DropDownList'; $cmbPeriodo.Width = 100
    [void]$cmbPeriodo.Items.AddRange([object[]]@('1 hora', '6 horas', '24 horas', '3 días', '7 días', '30 días'))
    $cmbPeriodo.SelectedIndex = 2
    $horasPeriodo = @(1, 6, 24, 72, 168, 720)

    $chkCrit = New-Object System.Windows.Forms.CheckBox
    $chkCrit.Text = 'Crítico'; $chkCrit.AutoSize = $true; $chkCrit.Checked = $true
    $chkErr = New-Object System.Windows.Forms.CheckBox
    $chkErr.Text = 'Error'; $chkErr.AutoSize = $true; $chkErr.Checked = $true
    $chkAdv = New-Object System.Windows.Forms.CheckBox
    $chkAdv.Text = 'Advertencia'; $chkAdv.AutoSize = $true
    $chkInf = New-Object System.Windows.Forms.CheckBox
    $chkInf.Text = 'Información'; $chkInf.AutoSize = $true

    $cmbVista = New-Object System.Windows.Forms.ComboBox
    $cmbVista.DropDownStyle = 'DropDownList'; $cmbVista.Width = 190
    [void]$cmbVista.Items.AddRange([object[]]@('Agrupada por ID y origen', 'Detalle (cada evento)'))
    $cmbVista.SelectedIndex = 0

    $txtBuscar = New-Object System.Windows.Forms.TextBox
    $txtBuscar.Width = 200
    $btnActualizar = New-Object System.Windows.Forms.Button
    $btnActualizar.Text = 'Actualizar (F5)'; $btnActualizar.AutoSize = $true

    foreach ($par in @(@('Registro:', $cmbRegistro), @('Periodo:', $cmbPeriodo), @('Niveles:', $null), @('', $chkCrit), @('', $chkErr), @('', $chkAdv), @('', $chkInf), @('Vista:', $cmbVista), @('Filtrar (Ctrl+F):', $txtBuscar), @('', $btnActualizar))) {
        if ($par[0]) {
            $l = New-Object System.Windows.Forms.Label
            $l.Text = $par[0]; $l.AutoSize = $true
            $l.Margin = New-Object System.Windows.Forms.Padding(8, 7, 2, 0)
            $arriba.Controls.Add($l)
        }
        if ($par[1]) { $arriba.Controls.Add($par[1]) }
    }
    foreach ($c in @($chkCrit, $chkErr, $chkAdv, $chkInf)) { $c.Margin = New-Object System.Windows.Forms.Padding(3, 6, 3, 0) }

    # --- Datos y rejilla ---
    $tabla = New-Object System.Data.DataTable
    foreach ($c in 'Prioridad', 'ID', 'Cant', 'Origen', 'Nivel', 'Fecha', 'Registro', 'Fix', 'Descripcion', 'Orden', 'Ref', 'Busqueda') {
        $tipo = [string]
        if ($c -in 'ID', 'Cant', 'Orden', 'Ref') { $tipo = [int] }
        elseif ($c -eq 'Fecha') { $tipo = [datetime] }
        [void]$tabla.Columns.Add($c, $tipo)
    }

    $grid = New-Object System.Windows.Forms.DataGridView
    $grid.Dock = 'Fill'
    $grid.ReadOnly = $true
    $grid.AllowUserToAddRows = $false; $grid.AllowUserToDeleteRows = $false
    $grid.SelectionMode = 'FullRowSelect'; $grid.MultiSelect = $false
    $grid.RowHeadersVisible = $false
    $grid.BackgroundColor = [System.Drawing.Color]::White
    $grid.AutoGenerateColumns = $true
    $grid.DataSource = $tabla.DefaultView

    $detalle = New-Object System.Windows.Forms.TextBox
    $detalle.Dock = 'Fill'; $detalle.Multiline = $true; $detalle.ReadOnly = $true
    $detalle.ScrollBars = 'Both'; $detalle.WordWrap = $true
    $detalle.Font = New-Object System.Drawing.Font('Consolas', 9)

    $split = New-Object System.Windows.Forms.SplitContainer
    $split.Dock = 'Fill'; $split.Orientation = 'Horizontal'
    $split.Panel1.Controls.Add($grid)
    $split.Panel2.Controls.Add($detalle)

    $abajo = New-Object System.Windows.Forms.FlowLayoutPanel
    $abajo.Dock = 'Bottom'; $abajo.AutoSize = $true
    $abajo.Padding = New-Object System.Windows.Forms.Padding(4)

    $st = New-Object System.Windows.Forms.StatusStrip
    $stTexto = New-Object System.Windows.Forms.ToolStripStatusLabel
    [void]$st.Items.Add($stTexto)

    $dlg.Controls.Add($split)
    $dlg.Controls.Add($arriba)
    $dlg.Controls.Add($abajo)
    $dlg.Controls.Add($st)

    # --- Lógica ---
    $recargarCatalogo = {
        $estado.Indice = @{}
        foreach ($e in @(Get-CatalogoEventos)) {
            $estado.Indice[('{0}|{1}' -f [int]$e.Id, [string]$e.Provider)] = $e
        }
    }

    $aplicarVista = {
        $agrupada = ($cmbVista.SelectedIndex -eq 0)
        foreach ($c in 'Orden', 'Ref', 'Busqueda') { if ($grid.Columns[$c]) { $grid.Columns[$c].Visible = $false } }
        if ($grid.Columns['Cant']) { $grid.Columns['Cant'].Visible = $agrupada }
        if ($grid.Columns['Prioridad']) { $grid.Columns['Prioridad'].Visible = $true }
        $anchos = @{ Prioridad = 70; ID = 60; Cant = 55; Origen = 230; Nivel = 85; Fecha = 140; Registro = 90; Fix = 90 }
        foreach ($k in $anchos.Keys) { if ($grid.Columns[$k]) { $grid.Columns[$k].Width = $anchos[$k] } }
        if ($grid.Columns['Fecha']) { $grid.Columns['Fecha'].DefaultCellStyle.Format = 'yyyy-MM-dd HH:mm:ss' }
        if ($grid.Columns['Descripcion']) { $grid.Columns['Descripcion'].AutoSizeMode = 'Fill'; $grid.Columns['Descripcion'].HeaderText = 'Descripción' }
        if ($grid.Columns['Cant']) { $grid.Columns['Cant'].HeaderText = 'Veces' }
        if ($agrupada) { $tabla.DefaultView.Sort = 'Orden ASC, Cant DESC' } else { $tabla.DefaultView.Sort = 'Fecha DESC' }
    }

    $nuevaFila = {
        param($ev, $cant, $nivel)
        $clave = '{0}|{1}' -f $ev.Id, $ev.ProviderName
        $entrada = $estado.Indice[$clave]
        $prioridad = 'Revisar'; $orden = 3; $fix = 'Sin catalogar'; $desc = ''
        if ($entrada) {
            $prioridad = [string]$entrada.SeveridadInterna
            $orden = switch ($prioridad) { 'Alta' { 1 } 'Media' { 2 } default { 4 } }
            $desc = [string]$entrada.Descripcion
            $rutaFix = Get-RutaFix $entrada
            $fix = if ($rutaFix -and (Test-Path -LiteralPath $rutaFix)) { 'Listo' } else { 'Falta .ps1' }
        } elseif ($cmbVista.SelectedIndex -eq 0 -and $estado.ContMsg -lt 60) {
            # En la vista agrupada, un adelanto del mensaje de los primeros grupos sin catalogar
            $estado.ContMsg++
            try { $desc = (Get-TextoEvento $ev) -split "`r?`n" | Select-Object -First 1 } catch { }
        }
        $f = $tabla.NewRow()
        $f['Prioridad'] = $prioridad
        $f['ID'] = [int]$ev.Id
        $f['Cant'] = [int]$cant
        $f['Origen'] = [string]$ev.ProviderName
        $f['Nivel'] = Get-NivelTexto $nivel
        if ($ev.TimeCreated) { $f['Fecha'] = $ev.TimeCreated }
        $f['Registro'] = [string]$ev.LogName
        $f['Fix'] = $fix
        $f['Descripcion'] = [string]$desc
        $f['Orden'] = [int]$orden
        [void]$estado.Muestras.Add($ev)
        $f['Ref'] = [int]($estado.Muestras.Count - 1)
        $f['Busqueda'] = "$($ev.Id) $($ev.ProviderName) $desc $prioridad $fix"
        [void]$tabla.Rows.Add($f)
    }

    $rellenar = {
        $estado.Muestras = New-Object System.Collections.ArrayList
        $estado.ContMsg = 0
        $tabla.BeginLoadData()
        $tabla.Clear()
        if ($cmbVista.SelectedIndex -eq 0) {
            $grupos = @{}
            $claves = New-Object System.Collections.ArrayList
            foreach ($ev in $estado.Eventos) {
                $clave = '{0}|{1}' -f $ev.Id, $ev.ProviderName
                $g = $grupos[$clave]
                $nv = [int]$ev.Level
                if (-not $g) {
                    $g = @{ Cant = 0; Ev = $ev; Nivel = $nv }
                    $grupos[$clave] = $g
                    [void]$claves.Add($clave)
                }
                $g.Cant++
                if ($nv -gt 0 -and ($g.Nivel -eq 0 -or $nv -lt $g.Nivel)) { $g.Nivel = $nv }
            }
            foreach ($clave in $claves) {
                $g = $grupos[$clave]
                & $nuevaFila $g.Ev $g.Cant $g.Nivel
            }
        } else {
            foreach ($ev in $estado.Eventos) { & $nuevaFila $ev 1 ([int]$ev.Level) }
        }
        $tabla.EndLoadData()
        & $aplicarVista
        $aviso = ''
        if ($estado.Truncado) { $aviso = " (lectura limitada a los $max más recientes)" }
        $stTexto.Text = "$($estado.Eventos.Count) eventos leídos$aviso - $($tabla.DefaultView.Count) filas mostradas"
    }

    $cargar = {
        $dlg.Cursor = 'WaitCursor'
        $stTexto.Text = 'Leyendo el visor de eventos...'
        $dlg.Refresh()
        try {
            $niveles = @()
            if ($chkCrit.Checked) { $niveles += 1 }
            if ($chkErr.Checked) { $niveles += 2 }
            if ($chkAdv.Checked) { $niveles += 3 }
            if ($chkInf.Checked) { $niveles += 4; $niveles += 0 }
            $estado.Eventos = @()
            $estado.Truncado = $false
            if ($niveles.Count -gt 0) {
                $registros = @('System', 'Application')
                if ($cmbRegistro.SelectedIndex -eq 1) { $registros = @('System') }
                elseif ($cmbRegistro.SelectedIndex -eq 2) { $registros = @('Application') }
                $desde = (Get-Date).AddHours(-$horasPeriodo[$cmbPeriodo.SelectedIndex])
                $estado.Eventos = @(Read-Eventos -Registros $registros -Niveles $niveles -Desde $desde -Max $max)
                $estado.Truncado = ($estado.Eventos.Count -ge $max)
            }
            & $rellenar
        } catch {
            $stTexto.Text = 'Error al leer los eventos'
            Show-Aviso "No se han podido leer los eventos.`r`n$($_.Exception.Message)"
        } finally {
            $dlg.Cursor = 'Default'
        }
    }

    # Evento seleccionado y su ficha de catálogo
    $seleccion = {
        if (-not $grid.CurrentRow -or -not $grid.CurrentRow.DataBoundItem) { return $null }
        $v = $grid.CurrentRow.DataBoundItem
        $ref = [int]$v['Ref']
        if (-not $estado.Muestras -or $ref -ge $estado.Muestras.Count) { return $null }
        $ev = $estado.Muestras[$ref]
        return @{ Ev = $ev; Cant = [int]$v['Cant']; Entrada = $estado.Indice[('{0}|{1}' -f $ev.Id, $ev.ProviderName)] }
    }

    $mostrarDetalle = {
        $s = & $seleccion
        if (-not $s) { $detalle.Text = ''; return }
        $ev = $s.Ev
        $t = New-Object System.Text.StringBuilder
        $fecha = if ($ev.TimeCreated) { $ev.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss') } else { '?' }
        [void]$t.AppendLine(("{0} | {1} | Registro {2} | ID {3} | {4}" -f $fecha, (Get-NivelTexto $ev.Level), $ev.LogName, $ev.Id, $ev.ProviderName))
        if ($cmbVista.SelectedIndex -eq 0) {
            [void]$t.AppendLine("Vista agrupada: se muestra el evento más reciente; ocurrencias en el periodo: $($s.Cant)")
        }
        if ($s.Entrada) {
            $e = $s.Entrada
            [void]$t.AppendLine('')
            [void]$t.AppendLine('--- CATÁLOGO ---')
            [void]$t.AppendLine("Categoría   : $($e.Categoria)   [Prioridad: $($e.SeveridadInterna)]")
            [void]$t.AppendLine("Descripción : $($e.Descripcion)")
            if ($e.DocUrl) { [void]$t.AppendLine("Documentación: $($e.DocUrl)") }
            [void]$t.AppendLine("Script      : $($e.FixFile)")
        } else {
            [void]$t.AppendLine('')
            [void]$t.AppendLine('(Sin catalogar: use "Catalogar / editar..." para documentarlo.)')
        }
        [void]$t.AppendLine('')
        [void]$t.AppendLine('--- MENSAJE ---')
        [void]$t.AppendLine((Get-TextoEvento $ev))
        $detalle.Text = $t.ToString()
        $detalle.Select(0, 0)
    }

    $colorear = {
        foreach ($r in $grid.Rows) {
            $v = $r.DataBoundItem
            if (-not $v) { continue }
            switch ([string]$v['Nivel']) {
                'Crítico' { $r.DefaultCellStyle.BackColor = [System.Drawing.Color]::FromArgb(255, 200, 200) }
                'Error' { $r.DefaultCellStyle.BackColor = [System.Drawing.Color]::FromArgb(255, 230, 230) }
                'Advertencia' { $r.DefaultCellStyle.BackColor = [System.Drawing.Color]::FromArgb(255, 245, 205) }
                default { $r.DefaultCellStyle.BackColor = [System.Drawing.Color]::White }
            }
        }
    }

    $nuevoBoton = {
        param([string]$Texto, [scriptblock]$Accion)
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $Texto; $b.AutoSize = $true; $b.Height = 30
        $b.Add_Click($Accion)
        $abajo.Controls.Add($b)
    }

    & $nuevoBoton 'Catalogar / editar...' {
        $s = & $seleccion
        if (-not $s) { return }
        $inicial = ''
        try { $inicial = (Get-TextoEvento $s.Ev) -split "`r?`n" | Select-Object -First 1 } catch { }
        if (Show-EditarCatalogo -Evento $s.Ev -Entrada $s.Entrada -DescripcionInicial $inicial) {
            & $recargarCatalogo
            & $rellenar
        }
    }
    & $nuevoBoton 'Ejecutar arreglo...' {
        $s = & $seleccion
        if (-not $s) { return }
        $ruta = Get-RutaFix $s.Entrada
        if (-not $ruta -or -not (Test-Path -LiteralPath $ruta)) {
            Show-Aviso 'Este evento no tiene script de arreglo. Catalogue el evento y cree la plantilla primero.' 'Information'
            return
        }
        $texto = "Evento $($s.Ev.Id) - $($s.Ev.ProviderName)`r`n`r`n$($s.Entrada.Descripcion)`r`n`r`nSe ejecutará el script:`r`n$($s.Entrada.FixFile)`r`n`r`nSe abrirá una consola con permisos de administrador. Revise el script antes si no lo conoce.`r`n`r`n¿Ejecutar en $env:COMPUTERNAME?"
        $r = [System.Windows.Forms.MessageBox]::Show($texto, 'Confirmar arreglo', 'YesNo', 'Warning', 'Button2')
        if ($r -eq 'Yes') {
            Start-Tarea -Nombre ("Arreglo evento {0} ({1})" -f $s.Ev.Id, $s.Ev.ProviderName) -Codigo ('& ' + (ConvertTo-Literal $ruta)) -RequiereAdmin $true -AutoCierre $false
        }
    }
    & $nuevoBoton 'Crear plantilla de arreglo' {
        $s = & $seleccion
        if (-not $s) { return }
        if (-not $s.Entrada) { Show-Aviso 'Catalogue primero el evento (botón "Catalogar / editar...").' 'Information'; return }
        $ruta = Get-RutaFix $s.Entrada
        if ($ruta -and (Test-Path -LiteralPath $ruta)) { Show-Aviso "Ya existe:`r`n$ruta" 'Information'; return }
        try {
            $ruta = New-PlantillaFix $s.Entrada
            Write-Registro "Plantilla de arreglo creada: $ruta"
            & $rellenar
            Start-Process -FilePath 'notepad.exe' -ArgumentList "`"$ruta`""
        } catch { Show-Aviso "No se ha podido crear la plantilla.`r`n$($_.Exception.Message)" }
    }
    & $nuevoBoton 'Documentación' {
        $s = & $seleccion
        if (-not $s) { return }
        $url = if ($s.Entrada) { [string]$s.Entrada.DocUrl } else { '' }
        if ($url -notmatch '^https?://[^/]+/.+') { $url = 'https://www.google.com/search?q=' + [uri]::EscapeDataString("Event ID $($s.Ev.Id) $($s.Ev.ProviderName)") }
        try { Start-Process -FilePath $url } catch { Show-Aviso $_.Exception.Message }
    }
    & $nuevoBoton 'Buscar en Internet' {
        $s = & $seleccion
        if (-not $s) { return }
        try { Start-Process -FilePath ('https://www.google.com/search?q=' + [uri]::EscapeDataString("Event ID $($s.Ev.Id) $($s.Ev.ProviderName) $((Get-TextoEvento $s.Ev) -split "`r?`n" | Select-Object -First 1)")) }
        catch { Show-Aviso $_.Exception.Message }
    }
    & $nuevoBoton 'Copiar' {
        if ($detalle.Text) { [System.Windows.Forms.Clipboard]::SetText($detalle.Text); $stTexto.Text = 'Detalle copiado' }
    }
    & $nuevoBoton 'Exportar CSV' {
        try {
            $vista = $tabla.DefaultView.ToTable()
            $cols = 'Prioridad', 'ID', 'Cant', 'Origen', 'Nivel', 'Fecha', 'Registro', 'Fix', 'Descripcion'
            $ruta = Ruta-Informe 'Eventos' 'csv'
            $vista.Rows | Select-Object $cols | Export-Csv -LiteralPath $ruta -Delimiter ';' -NoTypeInformation -Encoding UTF8
            Write-Registro "Eventos exportados: $ruta"
            $stTexto.Text = "Exportado: $ruta"
            Start-Process -FilePath 'explorer.exe' -ArgumentList "/select,`"$ruta`""
        } catch { Show-Aviso "No se ha podido exportar.`r`n$($_.Exception.Message)" }
    }
    & $nuevoBoton 'Carpeta de arreglos' {
        $c = Join-Path $DirEventos 'fixes'
        if (-not (Test-Path -LiteralPath $c)) { [void](New-Item -ItemType Directory -Path $c -Force) }
        Start-Process -FilePath 'explorer.exe' -ArgumentList "`"$c`""
    }

    # --- Eventos de la ventana ---
    $btnActualizar.Add_Click({ & $cargar })
    $cmbRegistro.Add_SelectedIndexChanged({ if ($estado.Listo) { & $cargar } })
    $cmbPeriodo.Add_SelectedIndexChanged({ if ($estado.Listo) { & $cargar } })
    foreach ($c in @($chkCrit, $chkErr, $chkAdv, $chkInf)) { $c.Add_CheckedChanged({ if ($estado.Listo) { & $cargar } }) }
    $cmbVista.Add_SelectedIndexChanged({ if ($estado.Listo) { & $rellenar } })
    $txtBuscar.Add_TextChanged({
        $v = $txtBuscar.Text.Trim()
        if ($v) {
            $v = ($v -replace '([\[\]\*%])', '[$1]').Replace("'", "''")
            $tabla.DefaultView.RowFilter = "Busqueda LIKE '%$v%'"
        } else {
            $tabla.DefaultView.RowFilter = ''
        }
        $stTexto.Text = "$($estado.Eventos.Count) eventos leídos - $($tabla.DefaultView.Count) filas mostradas"
    })
    $grid.Add_SelectionChanged($mostrarDetalle)
    $grid.Add_DataBindingComplete($colorear)
    $dlg.Add_KeyDown({
        if ($_.KeyCode -eq 'F5') { $_.SuppressKeyPress = $true; & $cargar }
        elseif ($_.Control -and $_.KeyCode -eq 'F') { $_.SuppressKeyPress = $true; [void]$txtBuscar.Focus(); $txtBuscar.SelectAll() }
    })
    $dlg.Add_Shown({
        try { $split.SplitterDistance = [int]($split.Height * 0.6) } catch { }
        & $recargarCatalogo
        $estado.Listo = $true
        & $cargar
        [void]$grid.Focus()
    })

    [void]$dlg.ShowDialog($form)
    $dlg.Dispose()
}
