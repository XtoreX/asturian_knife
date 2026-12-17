# Limpieza de residuos: temporales, cachés, cookies, historiales y dispositivos fantasma

function Show-Limpieza {
    $opciones = @(
        @{ Id = 'TempSistema';       Def = $true;  Texto = 'Temporales del sistema (C:\Temp y Windows\Temp)' },
        @{ Id = 'TempUsuarios';      Def = $true;  Texto = 'Temporales de todos los usuarios' },
        @{ Id = 'CacheNavegadores';  Def = $true;  Texto = 'Caché de navegadores (Edge, Chrome, Chromium, Firefox, Internet Explorer / WebCache)' },
        @{ Id = 'Cookies';           Def = $false; Texto = 'Cookies de navegadores (cierra las sesiones web abiertas)' },
        @{ Id = 'Historial';         Def = $false; Texto = 'Historial de navegación (Edge, Chrome, Chromium, Internet Explorer)' },
        @{ Id = 'CacheWU';           Def = $true;  Texto = 'Caché de Windows Update (SoftwareDistribution\Download)' },
        @{ Id = 'HistoricoWU';       Def = $false; Texto = 'Histórico de Windows Update (SoftwareDistribution\DataStore)' },
        @{ Id = 'Fantasma';          Def = $true;  Texto = 'Dispositivos fantasma (no conectados)' }
    )

    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = 'Limpieza de residuos'
    $dlg.ClientSize = New-Object System.Drawing.Size(760, 470)
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.Font = $form.Font

    $clb = New-Object System.Windows.Forms.CheckedListBox
    $clb.Left = 12; $clb.Top = 12; $clb.Width = 736; $clb.Height = 190
    $clb.CheckOnClick = $true
    foreach ($o in $opciones) { [void]$clb.Items.Add($o.Texto, $o.Def) }

    $chkNav = New-Object System.Windows.Forms.CheckBox
    $chkNav.Text = 'Cerrar los navegadores abiertos antes de limpiar (se pueden perder pestañas sin guardar)'
    $chkNav.Left = 16; $chkNav.Top = 210; $chkNav.Width = 730
    $chkCom = New-Object System.Windows.Forms.CheckBox
    $chkCom.Text = 'Conservar los puertos COM y adaptadores serie al quitar dispositivos fantasma'
    $chkCom.Left = 16; $chkCom.Top = 236; $chkCom.Width = 730; $chkCom.Checked = $true

    $notas = New-Object System.Windows.Forms.TextBox
    $notas.Left = 12; $notas.Top = 270; $notas.Width = 736; $notas.Height = 140
    $notas.Multiline = $true; $notas.ReadOnly = $true; $notas.ScrollBars = 'Vertical'
    $notas.Text = (@(
        'NOTAS',
        '- Sin cerrar los navegadores, los ficheros que estén en uso se omiten y se cuentan en el resumen.',
        '- Las cookies y el historial se borran de todos los perfiles de los navegadores de todos los usuarios. El historial de Firefox no se toca: comparte base de datos con los marcadores.',
        '- Windows\Temp y C:\Temp se vacían por completo. Si guarda herramientas en C:\Temp, desmarque la primera opción.',
        '- Los dispositivos fantasma son drivers de hardware que ya no está conectado (pendrives, adaptadores...). Al quitarlos se pierde su configuración, por ejemplo la IP fija de un adaptador de red retirado o el número de COM asignado.',
        '- La limpieza se ejecuta con permisos de administrador y queda anotada en el registro.'
    ) -join "`r`n")

    $btnVer = New-Object System.Windows.Forms.Button
    $btnVer.Text = 'Ver dispositivos fantasma'; $btnVer.Left = 12; $btnVer.Top = 424; $btnVer.Width = 190; $btnVer.Height = 32
    $btnLimpiar = New-Object System.Windows.Forms.Button
    $btnLimpiar.Text = 'Limpiar...'; $btnLimpiar.Left = 568; $btnLimpiar.Top = 424; $btnLimpiar.Width = 100; $btnLimpiar.Height = 32
    $btnCerrar = New-Object System.Windows.Forms.Button
    $btnCerrar.Text = 'Cerrar'; $btnCerrar.Left = 674; $btnCerrar.Top = 424; $btnCerrar.Width = 74; $btnCerrar.Height = 32
    $btnCerrar.DialogResult = 'Cancel'
    $dlg.CancelButton = $btnCerrar

    foreach ($c in @($clb, $chkNav, $chkCom, $notas, $btnVer, $btnLimpiar, $btnCerrar)) { $dlg.Controls.Add($c) }

    $btnVer.Add_Click({
        if (-not (Get-Command Get-PnpDevice -ErrorAction SilentlyContinue)) {
            Show-Aviso 'Este Windows no dispone de Get-PnpDevice.' 'Information'
            return
        }
        $dlg.Cursor = 'WaitCursor'
        try {
            $fantasmas = @(Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object { Test-DispositivoFantasma $_ })
            $lineas = @($fantasmas | Sort-Object Class, FriendlyName | Select-Object -First 400 | ForEach-Object {
                '{0,-14} {1}' -f [string]$_.Class, $(if ($_.FriendlyName) { [string]$_.FriendlyName } else { [string]$_.InstanceId })
            })
            $texto = "$($fantasmas.Count) dispositivos fantasma encontrados."
            if ($fantasmas.Count -gt 400) { $texto += ' (se muestran 400)' }
            $texto += "`r`n`r`n" + ($lineas -join "`r`n")
        } catch { $texto = "No se ha podido obtener la lista.`r`n$($_.Exception.Message)" }
        finally { $dlg.Cursor = 'Default' }

        $v = New-Object System.Windows.Forms.Form
        $v.Text = 'Dispositivos fantasma'; $v.Size = New-Object System.Drawing.Size(760, 520)
        $v.StartPosition = 'CenterParent'; $v.Font = $form.Font
        $t = New-Object System.Windows.Forms.TextBox
        $t.Dock = 'Fill'; $t.Multiline = $true; $t.ReadOnly = $true; $t.ScrollBars = 'Both'; $t.WordWrap = $false
        $t.Font = New-Object System.Drawing.Font('Consolas', 9); $t.Text = $texto
        $v.Controls.Add($t)
        [void]$v.ShowDialog($dlg)
        $v.Dispose()
    })

    $btnLimpiar.Add_Click({
        $ids = @()
        for ($i = 0; $i -lt $opciones.Count; $i++) { if ($clb.GetItemChecked($i)) { $ids += $opciones[$i].Id } }
        if ($ids.Count -eq 0) { Show-Aviso 'Marque al menos una opción.' 'Information'; return }
        $resumen = ($ids | ForEach-Object { $id = $_; '- ' + ($opciones | Where-Object { $_.Id -eq $id }).Texto }) -join "`r`n"
        $extra = ''
        if ($chkNav.Checked) { $extra += "`r`n`r`nSe cerrarán los navegadores abiertos." }
        $texto = "Se va a limpiar en ${env:COMPUTERNAME}:`r`n`r`n$resumen$extra`r`n`r`nLo borrado no va a la papelera y no se puede recuperar. ¿Continuar?"
        $r = [System.Windows.Forms.MessageBox]::Show($texto, 'Confirmar limpieza', 'YesNo', 'Warning', 'Button2')
        if ($r -ne 'Yes') { Write-Registro 'Limpieza cancelada'; return }

        $script = Join-Path $Base 'cleanup\cleanup.ps1'
        $lista = ($ids | ForEach-Object { ConvertTo-Literal $_ }) -join ','
        $codigo = '& ' + (ConvertTo-Literal $script) + " -Opciones $lista"
        if ($chkNav.Checked) { $codigo += ' -CerrarNavegadores' }
        if ($chkCom.Checked) { $codigo += ' -ConservarCOM' }
        Write-Registro ("Limpieza solicitada: " + ($ids -join ', '))
        Start-Tarea -Nombre 'Limpieza de residuos' -Codigo $codigo -RequiereAdmin $true -AutoCierre $true
    })

    [void]$dlg.ShowDialog($form)
    $dlg.Dispose()
}
