# Identificación y recolección de drivers

function Get-InventarioDrivers {
    $firmados = @{}
    foreach ($d in (Get-CimInstance Win32_PnPSignedDriver)) {
        if ($d.DeviceID) { $firmados[$d.DeviceID] = $d }
    }

    $t = New-Object System.Data.DataTable
    foreach ($c in 'Dispositivo','Clase','COM','VID_PID','Proveedor','Version','Fecha','INF','Estado','HardwareID','InstanciaID','Busqueda') {
        [void]$t.Columns.Add($c, [string])
    }
    foreach ($c in 'Terceros','Problema','Serie','Tactil') { [void]$t.Columns.Add($c, [bool]) }

    foreach ($e in (Get-CimInstance Win32_PnPEntity)) {
        $d = $null
        if ($e.PNPDeviceID) { $d = $firmados[$e.PNPDeviceID] }
        $nombre = if ($e.Name) { [string]$e.Name } else { '(dispositivo sin nombre)' }
        $hw = @($e.HardwareID) -join ' | '
        $ids = "$($e.PNPDeviceID) $hw"

        $f = $t.NewRow()
        $f.Dispositivo = $nombre
        $f.Clase = [string]$e.PNPClass
        $f.COM = if ($nombre -match '\((COM\d+)\)') { $Matches[1] } else { '' }
        # USB usa VID_xxxx&PID_xxxx y PCI usa VEN_xxxx&DEV_xxxx
        $f.VID_PID = if ($ids -match 'VID_([0-9A-F]{4}).{0,3}?PID_([0-9A-F]{4})') { "USB $($Matches[1]):$($Matches[2])" }
                     elseif ($ids -match 'VEN_([0-9A-F]{4})&DEV_([0-9A-F]{4})') { "PCI $($Matches[1]):$($Matches[2])" }
                     else { '' }
        $f.Proveedor = if ($d) { [string]$d.DriverProviderName } else { '' }
        $f.Version = if ($d) { [string]$d.DriverVersion } else { '' }
        $f.Fecha = if ($d -and $d.DriverDate) { ([datetime]$d.DriverDate).ToString('yyyy-MM-dd') } else { '' }
        $f.INF = if ($d) { [string]$d.InfName } else { '' }
        $f.Estado = if ($e.ConfigManagerErrorCode) { "Código $($e.ConfigManagerErrorCode)" } else { 'OK' }
        $f.HardwareID = $hw
        $f.InstanciaID = [string]$e.PNPDeviceID
        $f.Terceros = $f.INF -match '^oem\d+\.inf$'
        $f.Problema = [bool]$e.ConfigManagerErrorCode
        # Puertos COM y fabricantes habituales de adaptadores: FTDI, WCH, Silicon Labs, Prolific
        $f.Serie = [bool]($f.COM -or $f.Clase -eq 'Ports' -or $ids -match 'FTDIBUS|VID_(0403|1A86|10C4|067B)')
        # HID página 0Dh: uso 04h = pantalla táctil, 01h = digitalizador, 02h = lápiz
        $f.Tactil = [bool]($ids -match 'HID_DEVICE_UP:000D_U:000[124]' -or $ids -match 'VID_0EEF' -or
            $nombre -match 'touch|t[aá]ctil|digitiz|digitaliz')
        $f.Busqueda = "$nombre $($f.Clase) $($f.COM) $($f.VID_PID) $($f.Proveedor) $($f.INF) $ids"
        [void]$t.Rows.Add($f)
    }
    return ,$t
}

function New-CarpetaDrivers {
    $nombre = Get-NombreBase $FormatoNombre
    $ruta = Join-Path (Join-Path $Base 'drivers') $nombre
    [void](New-Item -ItemType Directory -Path $ruta -Force)
    return $ruta
}

function Save-Inventario {
    param($Tabla, [string]$Carpeta)
    $columnas = 'Dispositivo','Clase','COM','VID_PID','Proveedor','Version','Fecha','INF','Estado','Terceros','HardwareID','InstanciaID'
    $Tabla.Rows | Select-Object $columnas | Sort-Object Clase, Dispositivo |
        Export-Csv -LiteralPath (Join-Path $Carpeta 'inventario.csv') -Delimiter ';' -NoTypeInformation -Encoding UTF8
}

function Save-Restaurador {
    param([string]$Carpeta)
    $cmd = @(
        '@echo off'
        'fltmc >nul 2>&1'
        'if errorlevel 1 echo Ejecute este fichero como administrador. & pause & exit /b 1'
        'echo Se instalaran los drivers de esta carpeta. Use solo en hardware compatible.'
        'choice /c SN /m "Continuar"'
        'if errorlevel 2 exit /b 0'
        'pnputil.exe /add-driver "%~dp0*.inf" /subdirs /install'
        'echo Codigo de salida: %errorlevel%'
        'pause'
    )
    Set-Content -LiteralPath (Join-Path $Carpeta 'Restaurar.cmd') -Value $cmd -Encoding Ascii
}

# Exporta los paquetes indicados; sin lista, todos los de terceros
function Export-Drivers {
    param($Tabla, [string[]]$Infs)
    if ($Build -lt 10240) { Show-Aviso 'La exportación está prevista para Windows 10 o superior.'; return }
    try {
        $carpeta = New-CarpetaDrivers
        Save-Inventario $Tabla $carpeta
        Save-Restaurador $carpeta
        # Relación oemNN.inf -> nombres de dispositivo según el inventario
        $porInf = @{}
        foreach ($fila in $Tabla.Rows) {
            if (-not $fila.Terceros -or $fila.Dispositivo -eq '(dispositivo sin nombre)') { continue }
            if (-not $porInf.ContainsKey($fila.INF)) { $porInf[$fila.INF] = @() }
            # Se quita el número de puerto: no forma parte del nombre del dispositivo
            $porInf[$fila.INF] += ($fila.Dispositivo -replace '\s*\(COM\d+\)', '')
        }
        $mapa = @(foreach ($clave in $porInf.Keys) {
            $nombres = @($porInf[$clave] | Sort-Object -Unique | ForEach-Object { ConvertTo-Literal $_ })
            "`$Mapa[$(ConvertTo-Literal $clave)] = @($($nombres -join ', '))"
        })
        $solo = @($Infs | Where-Object { $_ } | ForEach-Object { ConvertTo-Literal $_ }) -join ', '
        $codigo = @(
            '$Mapa = @{}'
            $mapa
            "Exportar-Paquetes -Destino $(ConvertTo-Literal $carpeta) -Mapa `$Mapa -Solo @($solo)"
        ) -join "`r`n"
        $nombre = if ($Infs) { "Exportar $($Infs.Count) driver(s)" } else { 'Exportar todos los drivers de terceros' }
        Start-Tarea -Nombre $nombre -Codigo $codigo -RequiereAdmin $true -AutoCierre $true
        Write-Registro "Destino de drivers: $carpeta"
    } catch {
        Show-Aviso "No se ha podido preparar la exportación.`r`n$($_.Exception.Message)"
    }
}

function Show-Drivers {
    $form.Cursor = 'WaitCursor'
    $textoEstado.Text = 'Analizando dispositivos y drivers...'
    $form.Refresh()
    try { $tabla = Get-InventarioDrivers }
    catch { Show-Aviso "No se ha podido obtener el inventario.`r`n$($_.Exception.Message)"; return }
    finally { $form.Cursor = 'Default' }
    $textoEstado.Text = "$($tabla.Rows.Count) dispositivos analizados"

    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = "Drivers - $env:COMPUTERNAME"
    $dlg.Size = New-Object System.Drawing.Size(1150, 650)
    $dlg.StartPosition = 'CenterParent'
    $dlg.Font = $form.Font

    $grid = New-Object System.Windows.Forms.DataGridView
    $grid.Dock = 'Fill'; $grid.ReadOnly = $true
    $grid.AllowUserToAddRows = $false; $grid.AllowUserToDeleteRows = $false
    $grid.SelectionMode = 'FullRowSelect'; $grid.MultiSelect = $true
    $grid.RowHeadersVisible = $false; $grid.BackgroundColor = [System.Drawing.Color]::White
    $grid.DataSource = $tabla.DefaultView

    $arriba = New-Object System.Windows.Forms.FlowLayoutPanel
    $arriba.Dock = 'Top'; $arriba.AutoSize = $true
    $vista = New-Object System.Windows.Forms.ComboBox
    $vista.DropDownStyle = 'DropDownList'; $vista.Width = 230
    [void]$vista.Items.AddRange([object[]]@('Todos los dispositivos', 'Con driver de terceros',
        'Con problemas', 'Puertos COM / USB-serie', 'Táctiles y digitalizadores'))
    $caja = New-Object System.Windows.Forms.TextBox
    $caja.Width = 320
    $etq = New-Object System.Windows.Forms.Label
    $etq.Text = 'Buscar:'; $etq.AutoSize = $true
    $etq.Margin = New-Object System.Windows.Forms.Padding(12, 6, 3, 0)
    $cuenta = New-Object System.Windows.Forms.Label
    $cuenta.AutoSize = $true
    $cuenta.Margin = New-Object System.Windows.Forms.Padding(12, 6, 3, 0)
    $arriba.Controls.AddRange([System.Windows.Forms.Control[]]@($vista, $etq, $caja, $cuenta))

    $filtrar = {
        $condiciones = @()
        switch ($vista.SelectedIndex) {
            1 { $condiciones += 'Terceros = True' }
            2 { $condiciones += 'Problema = True' }
            3 { $condiciones += 'Serie = True' }
            4 { $condiciones += 'Tactil = True' }
        }
        if ($caja.Text.Trim()) {
            $valor = ($caja.Text.Trim() -replace '([\[\]\*%])', '[$1]').Replace("'", "''")
            $condiciones += "Busqueda LIKE '%$valor%'"
        }
        $tabla.DefaultView.RowFilter = $condiciones -join ' AND '
        $cuenta.Text = "$($tabla.DefaultView.Count) dispositivos"
    }

    $abajo = New-Object System.Windows.Forms.FlowLayoutPanel
    $abajo.Dock = 'Bottom'; $abajo.AutoSize = $true
    $nuevoBoton = {
        param([string]$Texto, [scriptblock]$Accion)
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $Texto; $b.AutoSize = $true; $b.Height = 30
        $b.Add_Click($Accion)
        $abajo.Controls.Add($b)
    }
    & $nuevoBoton 'Exportar seleccionados' {
        $infs = @($grid.SelectedRows | Where-Object { $_.DataBoundItem['Terceros'] } |
            ForEach-Object { [string]$_.DataBoundItem['INF'] } | Sort-Object -Unique)
        if (-not $infs) {
            Show-Aviso 'La selección no tiene drivers de terceros exportables (oemNN.inf).' 'Information'
            return
        }
        $r = [System.Windows.Forms.MessageBox]::Show("Se exportarán: $($infs -join ', ')", 'Exportar drivers', 'OKCancel', 'Question')
        if ($r -eq 'OK') { Export-Drivers $tabla $infs }
    }
    & $nuevoBoton 'Exportar TODOS los de terceros' {
        $r = [System.Windows.Forms.MessageBox]::Show(
            "Se exportarán los paquetes de terceros del almacén de drivers, incluidos los de dispositivos no conectados.`r`nPuede ocupar bastante espacio. ¿Continuar?",
            'Exportar drivers', 'OKCancel', 'Question')
        if ($r -eq 'OK') { Export-Drivers $tabla }
    }
    & $nuevoBoton 'Guardar inventario' {
        try {
            $c = New-CarpetaDrivers
            Save-Inventario $tabla $c
            Write-Registro "Inventario de drivers guardado en $c"
            Show-Aviso "Inventario guardado en:`r`n$c" 'Information'
        } catch { Show-Aviso $_.Exception.Message }
    }
    & $nuevoBoton 'Copiar Hardware ID' {
        if ($grid.CurrentRow) {
            $v = $grid.CurrentRow.DataBoundItem
            $texto = if ($v['HardwareID']) { $v['HardwareID'] -replace ' \| ', "`r`n" } else { $v['InstanciaID'] }
            if ($texto) { [System.Windows.Forms.Clipboard]::SetText($texto) }
        }
    }

    $dlg.Controls.Add($grid)
    $dlg.Controls.Add($arriba)
    $dlg.Controls.Add($abajo)

    $vista.Add_SelectedIndexChanged($filtrar)
    $caja.Add_TextChanged($filtrar)
    $dlg.Add_Shown({
        foreach ($c in 'Busqueda','Terceros','Problema','Serie','Tactil','InstanciaID') { $grid.Columns[$c].Visible = $false }
        $anchos = @{ Dispositivo = 280; Clase = 95; COM = 55; VID_PID = 115; Proveedor = 140; Version = 105; Fecha = 80; INF = 90; Estado = 75; HardwareID = 300 }
        foreach ($k in $anchos.Keys) { $grid.Columns[$k].Width = $anchos[$k] }
        $vista.SelectedIndex = 0
        & $filtrar
    })
    [void]$dlg.ShowDialog($form)
    $dlg.Dispose()
}
