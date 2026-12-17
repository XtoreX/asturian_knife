# Tweaks: arreglos conocidos de Windows. Cada uno es un script de la carpeta Tweaks (ver tweaks\_common.ps1)

$DirTweaks = Join-Path $Base 'tweaks'

function Get-Tweaks {
    $lista = @()
    $ficheros = @(Get-ChildItem -LiteralPath $DirTweaks -Filter '*.ps1' -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notlike '_*' } | Sort-Object Name)
    foreach ($f in $ficheros) {
        $meta = @{ Nombre = $f.BaseName; Grupo = 'Otros'; Descripcion = ''; Aviso = ''; Riesgo = 'Bajo'; Admin = 'SI'; Reinicio = 'NO' }
        foreach ($l in @(Get-Content -LiteralPath $f.FullName -TotalCount 30 -Encoding UTF8)) {
            if ($l -match '^#@\s*(\w+)\s*:\s*(.*)$') { $meta[$Matches[1]] = $Matches[2].Trim() }
        }
        $meta.Ruta = $f.FullName
        $lista += New-Object psobject -Property $meta
    }
    return @($lista)
}

function Get-TweakEstado {
    param($Tweak)
    try {
        $r = @(& $Tweak.Ruta -Accion Estado) | Select-Object -Last 1
        if ($r) { return [string]$r }
    } catch { }
    return '?'
}

function Show-Tweaks {
    $tweaks = @(Get-Tweaks)
    if ($tweaks.Count -eq 0) { Show-Aviso "No hay scripts en $DirTweaks" 'Information'; return }

    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = 'Tweaks y arreglos conocidos'
    $dlg.Size = New-Object System.Drawing.Size(1000, 600)
    $dlg.MinimumSize = New-Object System.Drawing.Size(800, 480)
    $dlg.StartPosition = 'CenterParent'
    $dlg.Font = $form.Font

    $lv = New-Object System.Windows.Forms.ListView
    $lv.Dock = 'Fill'; $lv.View = 'Details'; $lv.FullRowSelect = $true
    $lv.MultiSelect = $false; $lv.HideSelection = $false
    [void]$lv.Columns.Add('Tweak', 520)
    [void]$lv.Columns.Add('Estado', 110)
    [void]$lv.Columns.Add('Riesgo', 70)
    [void]$lv.Columns.Add('Admin', 55)
    [void]$lv.Columns.Add('Reinicio', 70)
    foreach ($t in $tweaks) {
        $grupo = $lv.Groups | Where-Object { $_.Header -eq $t.Grupo } | Select-Object -First 1
        if (-not $grupo) {
            $grupo = New-Object System.Windows.Forms.ListViewGroup([string]$t.Grupo)
            [void]$lv.Groups.Add($grupo)
        }
        $item = New-Object System.Windows.Forms.ListViewItem([string]$t.Nombre)
        [void]$item.SubItems.Add('...')
        [void]$item.SubItems.Add([string]$t.Riesgo)
        [void]$item.SubItems.Add($(if ($t.Admin -eq 'SI') { 'Sí' } else { '' }))
        [void]$item.SubItems.Add($(if ($t.Reinicio -eq 'SI') { 'Sí' } else { '' }))
        $item.Group = $grupo
        $item.Tag = $t
        [void]$lv.Items.Add($item)
    }

    $detalle = New-Object System.Windows.Forms.TextBox
    $detalle.Dock = 'Bottom'; $detalle.Height = 110
    $detalle.Multiline = $true; $detalle.ReadOnly = $true; $detalle.ScrollBars = 'Vertical'

    $botones = New-Object System.Windows.Forms.FlowLayoutPanel
    $botones.Dock = 'Bottom'; $botones.AutoSize = $true
    $botones.Padding = New-Object System.Windows.Forms.Padding(4)

    $st = New-Object System.Windows.Forms.StatusStrip
    $stTexto = New-Object System.Windows.Forms.ToolStripStatusLabel
    $stTexto.Text = 'El estado se actualiza solo cada pocos segundos.'
    [void]$st.Items.Add($stTexto)

    $dlg.Controls.Add($lv)
    $dlg.Controls.Add($detalle)
    $dlg.Controls.Add($botones)
    $dlg.Controls.Add($st)

    $refrescar = {
        foreach ($item in $lv.Items) {
            $e = Get-TweakEstado $item.Tag
            if ($item.SubItems[1].Text -ne $e) { $item.SubItems[1].Text = $e }
            switch ($e) {
                'Aplicado' { $item.SubItems[1].ForeColor = [System.Drawing.Color]::FromArgb(23, 105, 47) }
                'Parcial' { $item.SubItems[1].ForeColor = [System.Drawing.Color]::FromArgb(150, 90, 0) }
                default { $item.SubItems[1].ForeColor = [System.Drawing.Color]::Black }
            }
        }
    }

    $lanzar = {
        param([string]$Accion)
        if ($lv.SelectedItems.Count -eq 0) { return }
        $t = $lv.SelectedItems[0].Tag
        $verbo = if ($Accion -eq 'Aplicar') { 'APLICAR' } else { 'REVERTIR' }
        $texto = "${verbo}: $($t.Nombre)`r`n`r`n$($t.Descripcion)"
        if ($t.Aviso) { $texto += "`r`n`r`nAVISO: $($t.Aviso)" }
        if ($t.Reinicio -eq 'SI') { $texto += "`r`n`r`nPuede ser necesario reiniciar el equipo." }
        $texto += "`r`n`r`n¿Continuar en $env:COMPUTERNAME?"
        $r = [System.Windows.Forms.MessageBox]::Show($texto, 'Confirmar', 'YesNo', 'Warning', 'Button2')
        if ($r -eq 'Yes') {
            Start-Tarea -Nombre ("Tweak ($Accion): $($t.Nombre)") -Codigo ('& ' + (ConvertTo-Literal $t.Ruta) + " -Accion $Accion") -RequiereAdmin ($t.Admin -eq 'SI') -AutoCierre $true
        } else {
            Write-Registro "Cancelado: $Accion $($t.Nombre)"
        }
    }

    $nuevoBoton = {
        param([string]$Texto, [scriptblock]$Accion)
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $Texto; $b.AutoSize = $true; $b.Height = 30
        $b.Add_Click($Accion)
        $botones.Controls.Add($b)
    }
    & $nuevoBoton 'Aplicar...' { & $lanzar 'Aplicar' }
    & $nuevoBoton 'Revertir...' { & $lanzar 'Revertir' }
    & $nuevoBoton 'Actualizar estado' { & $refrescar }
    & $nuevoBoton 'Reiniciar el Explorador' {
        $r = [System.Windows.Forms.MessageBox]::Show('Se cerrarán un momento las ventanas del Explorador y la barra de tareas. ¿Continuar?', 'Reiniciar el Explorador', 'YesNo', 'Question')
        if ($r -ne 'Yes') { return }
        Get-Process -Name explorer -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        # Windows relanza el shell solo; si no lo hace, se arranca aquí
        Start-Sleep -Seconds 2
        if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) { Start-Process -FilePath 'explorer.exe' }
        Write-Registro 'Explorador reiniciado'
    }
    & $nuevoBoton 'Carpeta de Tweaks' { Start-Process -FilePath 'explorer.exe' -ArgumentList "`"$DirTweaks`"" }

    $lv.Add_SelectedIndexChanged({
        if ($lv.SelectedItems.Count -eq 0) { $detalle.Text = ''; return }
        $t = $lv.SelectedItems[0].Tag
        $texto = [string]$t.Descripcion
        if ($t.Aviso) { $texto += "`r`n`r`nAVISO: $($t.Aviso)" }
        $detalle.Text = $texto
    })
    $lv.Add_DoubleClick({ & $lanzar 'Aplicar' })

    # El estado se vuelve a leer solo, para ver el efecto de una tarea que termina en otra consola
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 5000
    $timer.Add_Tick({ & $refrescar })
    $dlg.Add_FormClosed({ $timer.Stop(); $timer.Dispose() })
    $dlg.Add_Shown({
        $dlg.Refresh()
        & $refrescar
        $timer.Start()
    })

    [void]$dlg.ShowDialog($form)
    $dlg.Dispose()
}
