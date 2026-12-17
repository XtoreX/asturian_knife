# Informes HTML: equipo (con datos de cliente y orden) y red (adaptadores, IP, GW, DNS, pruebas...)

$script:CssInforme = @'
:root{--azul:#1f4e79;--gris:#5b6770;--borde:#d5dbe1;--fondo:#f4f6f8}
*{box-sizing:border-box}
body{font-family:"Segoe UI",Arial,sans-serif;color:#1d2a35;background:var(--fondo);margin:0;font-size:14px;line-height:1.4}
.pagina{max-width:980px;margin:0 auto;padding:24px 20px 40px;background:#fff}
.cab{display:flex;align-items:center;gap:16px;border-bottom:3px solid var(--azul);padding-bottom:12px;margin-bottom:16px}
.cab .logo{max-height:64px;max-width:200px}
.cab h1{margin:0;font-size:22px;color:var(--azul)}
.cab .sub{color:var(--gris);font-size:13px}
h2{font-size:16px;color:var(--azul);border-bottom:1px solid var(--borde);padding-bottom:4px;margin:22px 0 8px}
h3{font-size:14px;margin:14px 0 4px}
table{border-collapse:collapse;width:100%;margin:6px 0 10px}
th,td{border:1px solid var(--borde);padding:5px 8px;text-align:left;vertical-align:top}
thead th{background:#e8eef4}
table.pares th{width:210px;background:#f0f4f8;font-weight:600}
.ok{color:#17692f;font-weight:600}
.mal{color:#a31515;font-weight:600}
.aviso{color:#8a5a00;font-weight:600}
.cajaavisos{border:1px solid #e0b34a;background:#fff8e6;padding:8px 12px;border-radius:4px}
.cajaavisos.bien{border-color:#8fcf9f;background:#effaf1}
.cajaavisos ul{margin:4px 0 0 18px;padding:0}
.obs{white-space:pre-wrap;border:1px solid var(--borde);padding:8px 10px;min-height:48px;background:#fcfcfd}
pre{background:#f4f6f8;border:1px solid var(--borde);padding:8px;overflow:auto;font-size:12px;white-space:pre-wrap}
.barra{background:#e3e8ed;border-radius:3px;height:10px;width:120px;display:inline-block;vertical-align:middle;overflow:hidden}
.barra i{display:block;height:100%;background:var(--azul)}
.barra i.lleno{background:#c0392b}
.pie{margin-top:26px;color:var(--gris);font-size:12px;border-top:1px solid var(--borde);padding-top:8px}
.noprint{margin:0 0 12px;text-align:right}
button.imp{font-size:13px;padding:6px 14px}
@media print{body{background:#fff}.pagina{max-width:none;padding:0}.noprint{display:none}table,.cajaavisos{page-break-inside:avoid}h2{page-break-after:avoid}*{-webkit-print-color-adjust:exact;print-color-adjust:exact}}
@page{margin:12mm}
'@

# ---------- Utilidades HTML ----------

function Esc-Html {
    param($Texto)
    return [System.Net.WebUtility]::HtmlEncode([string]$Texto)
}

# Celdas: texto, o hashtable @{ T = texto; C = clase } o @{ H = html propio }
function New-TablaHtml {
    param([string[]]$Columnas, $Filas)
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('<table><thead><tr>')
    foreach ($c in $Columnas) { [void]$sb.Append('<th>' + (Esc-Html $c) + '</th>') }
    [void]$sb.Append('</tr></thead><tbody>')
    foreach ($f in @($Filas)) {
        [void]$sb.Append('<tr>')
        foreach ($celda in @($f)) {
            if ($celda -is [hashtable] -and $celda.ContainsKey('H')) {
                [void]$sb.Append('<td>' + $celda.H + '</td>')
            } elseif ($celda -is [hashtable]) {
                [void]$sb.Append("<td class='" + (Esc-Html $celda.C) + "'>" + (Esc-Html $celda.T) + '</td>')
            } else {
                [void]$sb.Append('<td>' + (Esc-Html $celda) + '</td>')
            }
        }
        [void]$sb.Append('</tr>')
    }
    [void]$sb.Append('</tbody></table>')
    return $sb.ToString()
}

# Tabla de pares nombre / valor; Pares es una lista de arrays @('Nombre', 'Valor')
function New-ParesHtml {
    param($Pares)
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append("<table class='pares'><tbody>")
    foreach ($p in @($Pares)) {
        $v = $p[1]
        if ($v -is [hashtable]) {
            $celda = "<td class='" + (Esc-Html $v.C) + "'>" + (Esc-Html $v.T) + '</td>'
        } else {
            $celda = '<td>' + (Esc-Html $v) + '</td>'
        }
        [void]$sb.Append('<tr><th>' + (Esc-Html $p[0]) + '</th>' + $celda + '</tr>')
    }
    [void]$sb.Append('</tbody></table>')
    return $sb.ToString()
}

function New-CabeceraHtml {
    param([string]$Titulo)
    $logo = ''
    if ($Config.Logo) {
        $rl = Join-Path $Base ([string]$Config.Logo)
        if (Test-Path -LiteralPath $rl -PathType Leaf) {
            $ext = [IO.Path]::GetExtension($rl).TrimStart('.').ToLower()
            $mime = ''
            switch ($ext) {
                'png'  { $mime = 'image/png' }
                'jpg'  { $mime = 'image/jpeg' }
                'jpeg' { $mime = 'image/jpeg' }
                'gif'  { $mime = 'image/gif' }
                'svg'  { $mime = 'image/svg+xml' }
            }
            if ($mime) {
                $b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($rl))
                $logo = "<img class='logo' alt='Logotipo' src='data:$mime;base64,$b64'>"
            }
        }
    }
    $contacto = @($Config.Telefono, $Config.Direccion | Where-Object { $_ }) -join ' · '
    $sub = if ($contacto) { "<div class='sub'>" + (Esc-Html $contacto) + '</div>' } else { '' }
    return "<div class='noprint'><button class='imp' onclick='window.print()'>Imprimir / Guardar como PDF</button></div>" +
        "<div class='cab'>$logo<div><h1>" + (Esc-Html $Titulo) + "</h1><div class='sub'>" + (Esc-Html $Config.NombreTaller) + "</div>$sub</div></div>"
}

function New-PaginaHtml {
    param([string]$Titulo, [string]$Cuerpo)
    $css = $script:CssInforme
    $generado = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    $tituloH = Esc-Html $Titulo
    $equipoH = Esc-Html $env:COMPUTERNAME
    return @"
<!DOCTYPE html>
<html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>$tituloH</title><style>$css</style></head><body>
<div class="pagina">
$Cuerpo
<div class="pie">Generado el $generado en $equipoH por Navaja.</div>
</div></body></html>
"@
}

function Open-Informe {
    param([string]$Ruta)
    try { Start-Process -FilePath $Ruta }
    catch { Show-Aviso "Informe guardado en:`r`n$Ruta`r`n`r`nNo se ha podido abrir automáticamente: $($_.Exception.Message)" 'Information' }
}

function Save-Informe {
    param([string]$Tipo, [string]$Html)
    $ruta = Ruta-Informe $Tipo 'html'
    [IO.File]::WriteAllText($ruta, $Html, (New-Object System.Text.UTF8Encoding($true)))
    return $ruta
}

function Format-Tamano {
    param($Bytes)
    if ($null -eq $Bytes -or [double]$Bytes -le 0) { return 'N/D' }
    $b = [double]$Bytes
    if ($b -ge 1TB) { return ('{0:N2} TB' -f ($b / 1TB)) }
    if ($b -ge 1GB) { return ('{0:N1} GB' -f ($b / 1GB)) }
    return ('{0:N0} MB' -f ($b / 1MB))
}

function Format-Fecha {
    param($Fecha)
    if ($null -eq $Fecha) { return 'N/D' }
    try { return ([datetime]$Fecha).ToString('yyyy-MM-dd HH:mm') } catch { return 'N/D' }
}

function Join-Texto {
    param($Valores, [string]$Vacio = '-')
    $v = @($Valores | Where-Object { $_ -and ([string]$_).Trim() })
    if ($v.Count -eq 0) { return $Vacio }
    return ($v -join ', ')
}

# ---------- Datos de red ----------

function Get-InfoWifi {
    $ErrorActionPreference = 'Continue'
    $res = @{}
    try {
        $salida = @(& netsh.exe wlan show interfaces 2>$null)
        $primera = $null
        $actual = $null
        foreach ($l in $salida) {
            if ($l -match '^\s+(\S.*?)\s+:\s?(.*)$') {
                $k = $Matches[1]
                $v = $Matches[2].Trim()
                if (-not $primera) { $primera = $k }
                if ($k -eq $primera) {
                    $actual = @{ SSID = ''; Senal = '' }
                    $res[$v] = $actual
                } elseif ($actual) {
                    if ($k -eq 'SSID') { $actual.SSID = $v }
                    elseif ($k -match '^(Signal|Se.al)') { $actual.Senal = $v }
                }
            }
        }
    } catch { }
    return $res
}

function Get-DatosRed {
    $estados = @{ 0 = 'Desconectado'; 1 = 'Conectando'; 2 = 'Conectado'; 3 = 'Desconectando'; 4 = 'Hardware no presente';
        5 = 'Hardware deshabilitado'; 6 = 'Hardware con fallo'; 7 = 'Medio desconectado'; 8 = 'Autenticando';
        9 = 'Autenticación correcta'; 10 = 'Autenticación fallida'; 11 = 'Dirección no válida'; 12 = 'Credenciales necesarias' }
    $cfg = @{}
    foreach ($c in @(Get-CimInstance Win32_NetworkAdapterConfiguration)) { $cfg[[int]$c.Index] = $c }
    $wifi = Get-InfoWifi
    $lista = @()
    foreach ($a in @(Get-CimInstance Win32_NetworkAdapter | Where-Object { $_.NetConnectionID })) {
        $c = $cfg[[int]$a.Index]
        $texto = "$($a.NetConnectionID) $($a.Name)"
        $tipo = 'Otro'
        if ($texto -match 'Bluetooth') { $tipo = 'Bluetooth' }
        elseif ($texto -match 'VMware|VirtualBox|Hyper-V|vEthernet|TAP-|WireGuard|OpenVPN|VPN|Loopback|Miniport|TeamViewer|Npcap|Tunnel') { $tipo = 'Virtual / VPN' }
        elseif ($texto -match 'Wireless|Wi-?Fi|WLAN|802\.11|Inal[aá]mbric') { $tipo = 'Wi-Fi' }
        elseif ($a.PhysicalAdapter) { $tipo = 'Ethernet' }

        $ipv4 = @(); $ipv6 = @()
        if ($c -and $c.IPAddress) {
            $ips = @($c.IPAddress)
            $mascaras = @($c.IPSubnet)
            for ($i = 0; $i -lt $ips.Count; $i++) {
                $m = if ($mascaras.Count -gt $i) { [string]$mascaras[$i] } else { '' }
                if ([string]$ips[$i] -match ':') { $ipv6 += "$($ips[$i])/$m" } else { $ipv4 += "$($ips[$i]) ($m)" }
            }
        }
        $gw = @()
        if ($c -and $c.DefaultIPGateway) { $gw = @($c.DefaultIPGateway | Where-Object { $_ -and $_ -ne '0.0.0.0' }) }
        $dns = @()
        if ($c -and $c.DNSServerSearchOrder) { $dns = @($c.DNSServerSearchOrder) }
        $velocidad = '-'
        if ($a.Speed -and [double]$a.Speed -gt 0 -and [double]$a.Speed -lt 1e13) { $velocidad = '{0:N0} Mb/s' -f ([double]$a.Speed / 1e6) }
        $est = 'Desconocido'
        if ($null -ne $a.NetConnectionStatus -and $estados.ContainsKey([int]$a.NetConnectionStatus)) { $est = $estados[[int]$a.NetConnectionStatus] }
        $w = $wifi[[string]$a.NetConnectionID]

        $lista += New-Object psobject -Property ([ordered]@{
            Nombre      = [string]$a.NetConnectionID
            Descripcion = [string]$a.Name
            Tipo        = $tipo
            Estado      = $est
            Conectado   = ($a.NetConnectionStatus -eq 2)
            MAC         = [string]$a.MACAddress
            Velocidad   = $velocidad
            IndiceIf    = [int]$a.InterfaceIndex
            DHCP        = $(if ($c) { [bool]$c.DHCPEnabled } else { $false })
            ServidorDHCP = $(if ($c) { [string]$c.DHCPServer } else { '' })
            ConcesionDesde = $(if ($c) { $c.DHCPLeaseObtained } else { $null })
            ConcesionHasta = $(if ($c) { $c.DHCPLeaseExpires } else { $null })
            IPv4        = $ipv4
            IPv6        = $ipv6
            GW          = $gw
            DNS         = $dns
            Sufijo      = $(if ($c) { [string]$c.DNSDomain } else { '' })
            Metrica     = $(if ($c) { $c.IPConnectionMetric } else { $null })
            SSID        = $(if ($w) { $w.SSID } else { '' })
            Senal       = $(if ($w) { $w.Senal } else { '' })
        })
    }
    # Conectadas con puerta de enlace primero, luego el resto; cada bloque por nombre
    $orden = @{ Expression = { if ($_.Conectado -and $_.GW.Count -gt 0) { 0 } elseif ($_.Conectado) { 1 } else { 2 } } }
    return @($lista | Sort-Object $orden, Nombre)
}

function Test-Ping {
    param([string]$Destino, [int]$Tiempo = 800)
    $p = New-Object System.Net.NetworkInformation.Ping
    try {
        $r = $p.Send($Destino, $Tiempo)
        if ($r.Status -eq 'Success') { return @{ Ok = $true; Texto = ('Responde ({0} ms)' -f $r.RoundtripTime) } }
        $t = [string]$r.Status
        if ($t -eq 'TimedOut') { $t = 'Sin respuesta' }
        return @{ Ok = $false; Texto = $t }
    } catch { return @{ Ok = $false; Texto = 'Error al enviar' } }
    finally { $p.Dispose() }
}

function Test-Dns {
    param([string]$Nombre)
    try {
        if (Get-Command Resolve-DnsName -ErrorAction SilentlyContinue) {
            $r = @(Resolve-DnsName -Name $Nombre -Type A -DnsOnly -ErrorAction Stop | Where-Object { $_.IPAddress })
            if ($r.Count -gt 0) { return @{ Ok = $true; Texto = "Resuelve a $($r[0].IPAddress)" } }
            return @{ Ok = $false; Texto = 'Sin respuesta' }
        }
        $r = @([System.Net.Dns]::GetHostAddresses($Nombre))
        if ($r.Count -gt 0) { return @{ Ok = $true; Texto = "Resuelve a $($r[0])" } }
        return @{ Ok = $false; Texto = 'Sin respuesta' }
    } catch { return @{ Ok = $false; Texto = 'No resuelve' } }
}

function Get-InfoProxy {
    $ErrorActionPreference = 'Continue'
    $pares = New-Object System.Collections.ArrayList
    try {
        $ie = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction Stop
        $activo = if ($ie.ProxyEnable -eq 1) { [string]$ie.ProxyServer } else { 'Desactivado' }
        [void]$pares.Add(@('Proxy del usuario (Opciones de Internet)', $activo))
        $auto = if ($ie.AutoConfigURL) { [string]$ie.AutoConfigURL } else { '-' }
        [void]$pares.Add(@('Script de configuración automática', $auto))
    } catch { [void]$pares.Add(@('Proxy del usuario', 'No disponible')) }
    try {
        $wh = @(& netsh.exe winhttp show proxy 2>$null | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        [void]$pares.Add(@('Proxy WinHTTP (sistema)', ($wh -join ' / ')))
    } catch { }
    return $pares
}

# ---------- Informe de red ----------

function New-InformeRed {
    $redes = @(Get-DatosRed)
    $conectadas = @($redes | Where-Object { $_.Conectado })
    $otras = @($redes | Where-Object { -not $_.Conectado })
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append((New-CabeceraHtml 'Informe de red'))

    $cs = $null
    try { $cs = Get-CimInstance Win32_ComputerSystem } catch { }
    $dominio = 'N/D'
    if ($cs) { $dominio = if ($cs.PartOfDomain) { "Dominio: $($cs.Domain)" } else { "Grupo de trabajo: $($cs.Domain)" } }
    $pares = @(
        @('Equipo', $env:COMPUTERNAME),
        @('Pertenencia', $dominio),
        @('Fecha del informe', (Format-Fecha (Get-Date))),
        @('Adaptadores conectados', [string]$conectadas.Count)
    )
    [void]$sb.Append('<h2>Resumen</h2>' + (New-ParesHtml $pares))

    [void]$sb.Append('<h2>Adaptadores conectados</h2>')
    if ($conectadas.Count -eq 0) { [void]$sb.Append('<p>No hay adaptadores conectados.</p>') }
    foreach ($r in $conectadas) {
        $p = New-Object System.Collections.ArrayList
        [void]$p.Add(@('Descripción', $r.Descripcion))
        [void]$p.Add(@('Tipo', $r.Tipo))
        [void]$p.Add(@('Estado', @{ T = $r.Estado; C = 'ok' }))
        [void]$p.Add(@('Dirección MAC', $r.MAC))
        [void]$p.Add(@('Velocidad', $r.Velocidad))
        if ($r.SSID) { [void]$p.Add(@('Red Wi-Fi (SSID) y señal', ("$($r.SSID)  $($r.Senal)").Trim())) }
        [void]$p.Add(@('DHCP', $(if ($r.DHCP) { 'Activado' } else { 'Desactivado (IP fija)' })))
        if ($r.DHCP) {
            [void]$p.Add(@('Servidor DHCP', (Join-Texto $r.ServidorDHCP)))
            [void]$p.Add(@('Concesión', ("{0}  →  {1}" -f (Format-Fecha $r.ConcesionDesde), (Format-Fecha $r.ConcesionHasta))))
        }
        [void]$p.Add(@('IPv4 (máscara)', (Join-Texto $r.IPv4)))
        [void]$p.Add(@('IPv6', (Join-Texto $r.IPv6)))
        [void]$p.Add(@('Puerta de enlace', (Join-Texto $r.GW 'Sin puerta de enlace')))
        [void]$p.Add(@('Servidores DNS', (Join-Texto $r.DNS)))
        [void]$p.Add(@('Sufijo DNS', (Join-Texto $r.Sufijo)))
        [void]$p.Add(@('Métrica de la interfaz', (Join-Texto $r.Metrica)))
        [void]$sb.Append('<h3>' + (Esc-Html $r.Nombre) + '</h3>' + (New-ParesHtml $p))
    }

    if ($otras.Count -gt 0) {
        $filas = New-Object System.Collections.ArrayList
        foreach ($r in $otras) { [void]$filas.Add(@($r.Nombre, $r.Descripcion, $r.Tipo, $r.Estado, $r.MAC)) }
        [void]$sb.Append('<h2>Otros adaptadores (sin conexión o deshabilitados)</h2>' +
            (New-TablaHtml -Columnas @('Nombre', 'Descripción', 'Tipo', 'Estado', 'MAC') -Filas $filas))
    }

    # Pruebas de conectividad
    $pruebas = New-Object System.Collections.ArrayList
    $gws = @($conectadas | ForEach-Object { $_.GW } | Where-Object { $_ -and ([string]$_ -notmatch ':') } | Select-Object -Unique | Select-Object -First 3)
    $dnss = @($conectadas | ForEach-Object { $_.DNS } | Where-Object { $_ -and ([string]$_ -notmatch ':') } | Select-Object -Unique | Select-Object -First 4)
    $destinos = New-Object System.Collections.ArrayList
    foreach ($g in $gws) { [void]$destinos.Add(@('Puerta de enlace', [string]$g)) }
    foreach ($d in $dnss) { [void]$destinos.Add(@('Servidor DNS', [string]$d)) }
    [void]$destinos.Add(@('Internet (Cloudflare)', '1.1.1.1'))
    [void]$destinos.Add(@('Internet (Google)', '8.8.8.8'))
    foreach ($d in $destinos) {
        $t = Test-Ping $d[1]
        [void]$pruebas.Add(@("Ping: $($d[0])", $d[1], @{ T = $t.Texto; C = $(if ($t.Ok) { 'ok' } else { 'mal' }) }))
    }
    $td = Test-Dns 'www.microsoft.com'
    [void]$pruebas.Add(@('Resolución DNS', 'www.microsoft.com', @{ T = $td.Texto; C = $(if ($td.Ok) { 'ok' } else { 'mal' }) }))
    [void]$sb.Append('<h2>Pruebas de conectividad</h2>' + (New-TablaHtml -Columnas @('Prueba', 'Destino', 'Resultado') -Filas $pruebas))
    [void]$sb.Append('<p>Un fallo en las pruebas hacia Internet no indica avería si el cortafuegos o la red del cliente bloquea el ping.</p>')

    # Proxy
    [void]$sb.Append('<h2>Proxy</h2>' + (New-ParesHtml (Get-InfoProxy)))

    # Rutas IPv4
    try {
        $nombres = @{}
        foreach ($r in $redes) { $nombres[[int]$r.IndiceIf] = $r.Nombre }
        $rutas = @(Get-CimInstance Win32_IP4RouteTable | Where-Object {
            $_.Destination -notmatch '^(127|22[4-9]|23\d|24\d|25[0-5])\.' -and $_.Destination -notmatch '\.255$' } |
            Sort-Object Metric1 | Select-Object -First 40)
        $filas = New-Object System.Collections.ArrayList
        foreach ($rt in $rutas) {
            $nom = $nombres[[int]$rt.InterfaceIndex]
            if (-not $nom) { $nom = "Interfaz $($rt.InterfaceIndex)" }
            [void]$filas.Add(@([string]$rt.Destination, [string]$rt.Mask, [string]$rt.NextHop, $nom, [string]$rt.Metric1))
        }
        [void]$sb.Append('<h2>Tabla de rutas IPv4</h2>' + (New-TablaHtml -Columnas @('Destino', 'Máscara', 'Siguiente salto', 'Interfaz', 'Métrica') -Filas $filas))
    } catch { }

    # Salida literal de ipconfig /all
    try {
        $ErrorActionPreference = 'Continue'
        $ipc = (& ipconfig.exe /all 2>$null) -join "`r`n"
        [void]$sb.Append('<h2>Salida de ipconfig /all</h2><pre>' + (Esc-Html $ipc) + '</pre>')
    } catch { }

    return (New-PaginaHtml -Titulo "Informe de red - $env:COMPUTERNAME" -Cuerpo $sb.ToString())
}

function Show-InformeRed {
    $form.Cursor = 'WaitCursor'
    $textoEstado.Text = 'Generando informe de red (incluye pruebas de conectividad)...'
    $form.Refresh()
    try {
        $ruta = Save-Informe 'Red' (New-InformeRed)
        Write-Registro "Informe de red generado: $ruta"
        $textoEstado.Text = "Informe de red guardado: $ruta"
        Open-Informe $ruta
    } catch {
        Show-Aviso "No se ha podido generar el informe de red.`r`n$($_.Exception.Message)"
    } finally {
        $form.Cursor = 'Default'
    }
}

# ---------- Informe del equipo ----------

$script:TextoProblemaPnP = @{
    1 = 'Dispositivo mal configurado'; 3 = 'Controlador dañado o poca memoria'; 10 = 'El dispositivo no puede iniciarse';
    12 = 'Conflicto de recursos'; 14 = 'Requiere reiniciar'; 18 = 'Reinstalar los controladores'; 19 = 'Registro dañado';
    21 = 'Windows lo está quitando'; 22 = 'Dispositivo deshabilitado'; 24 = 'No presente o con fallo';
    28 = 'Controladores no instalados'; 29 = 'Deshabilitado por el firmware'; 31 = 'No funciona correctamente';
    32 = 'Controlador deshabilitado'; 37 = 'El controlador no ha podido inicializarse'; 39 = 'Controlador dañado o ausente';
    40 = 'Información de servicio dañada'; 41 = 'Cargado, pero no se encuentra el hardware'; 43 = 'Detenido por haber notificado problemas';
    45 = 'No conectado'; 48 = 'Software bloqueado por problemas conocidos'; 52 = 'Firma digital no verificable'
}

function New-InformeEquipo {
    param([hashtable]$Datos)
    $sb = New-Object System.Text.StringBuilder
    $avisos = New-Object System.Collections.ArrayList
    [void]$sb.Append((New-CabeceraHtml 'Informe técnico del equipo'))

    # Datos de la orden
    $obsHtml = (Esc-Html $Datos.Observaciones)
    $orden = @(
        @('Cliente', $Datos.Cliente), @('Nº de orden', $Datos.Orden), @('Técnico', $Datos.Tecnico),
        @('Fecha del informe', (Format-Fecha (Get-Date)))
    )
    [void]$sb.Append('<h2>Datos de la orden</h2>' + (New-ParesHtml $orden))

    # Equipo
    $eq = New-Object System.Collections.ArrayList
    [void]$eq.Add(@('Nombre del equipo', $env:COMPUTERNAME))
    [void]$eq.Add(@('Usuario actual', "$env:USERDOMAIN\$env:USERNAME"))
    try {
        $cs = Get-CimInstance Win32_ComputerSystem
        $bios = Get-CimInstance Win32_BIOS
        [void]$eq.Add(@('Dominio / grupo de trabajo', [string]$cs.Domain))
        [void]$eq.Add(@('Fabricante y modelo', "$($cs.Manufacturer) $($cs.Model)".Trim()))
        [void]$eq.Add(@('Nº de serie', [string]$bios.SerialNumber))
        [void]$eq.Add(@('BIOS', ("{0} ({1})" -f $bios.SMBIOSBIOSVersion, (Format-Fecha $bios.ReleaseDate))))
    } catch { [void]$eq.Add(@('Modelo y BIOS', 'No disponible')) }
    try {
        $pb = Get-CimInstance Win32_BaseBoard
        [void]$eq.Add(@('Placa base', "$($pb.Manufacturer) $($pb.Product)".Trim()))
    } catch { }
    try {
        $cpu = @(Get-CimInstance Win32_Processor)[0]
        [void]$eq.Add(@('Procesador', ("{0} ({1} núcleos, {2} hilos)" -f $cpu.Name.Trim(), $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors)))
    } catch { [void]$eq.Add(@('Procesador', 'No disponible')) }
    try {
        $so = Get-CimInstance Win32_OperatingSystem
        $version = if ($RegWin.PSObject.Properties['DisplayVersion']) { $RegWin.DisplayVersion } else { $RegWin.ReleaseId }
        $activo = (Get-Date) - $so.LastBootUpTime
        [void]$eq.Add(@('Sistema operativo', "$($so.Caption) $version (build $Build), $($so.OSArchitecture)"))
        [void]$eq.Add(@('Instalado el', (Format-Fecha $so.InstallDate)))
        [void]$eq.Add(@('Último arranque', ("{0} (hace {1} d {2} h)" -f (Format-Fecha $so.LastBootUpTime), $activo.Days, $activo.Hours)))
        if ($activo.Days -ge 30) { [void]$avisos.Add("El equipo lleva $($activo.Days) días sin reiniciarse.") }
    } catch { [void]$eq.Add(@('Sistema operativo', 'No disponible')) }
    try {
        $gpus = @(Get-CimInstance Win32_VideoController | ForEach-Object { "$($_.Name) (controlador $($_.DriverVersion))" })
        [void]$eq.Add(@('Gráficos', (Join-Texto $gpus 'N/D')))
    } catch { }
    try {
        $bat = @(Get-CimInstance Win32_Battery)
        if ($bat.Count -gt 0) { [void]$eq.Add(@('Batería', "Carga estimada $($bat[0].EstimatedChargeRemaining) %")) }
    } catch { }
    [void]$sb.Append('<h2>Equipo</h2>' + (New-ParesHtml $eq))

    # Memoria
    try {
        $mods = @(Get-CimInstance Win32_PhysicalMemory)
        if ($mods.Count -gt 0) {
            $filas = New-Object System.Collections.ArrayList
            foreach ($m in $mods) {
                $vel = if ($m.ConfiguredClockSpeed) { "$($m.ConfiguredClockSpeed) MHz" } elseif ($m.Speed) { "$($m.Speed) MHz" } else { 'N/D' }
                [void]$filas.Add(@([string]$m.DeviceLocator, (Format-Tamano $m.Capacity), $vel, ([string]$m.Manufacturer).Trim(), ([string]$m.PartNumber).Trim()))
            }
            $total = ($mods | Measure-Object -Property Capacity -Sum).Sum
            [void]$sb.Append("<h2>Memoria RAM (total $(Esc-Html (Format-Tamano $total)))</h2>" +
                (New-TablaHtml -Columnas @('Ranura', 'Capacidad', 'Velocidad', 'Fabricante', 'Referencia') -Filas $filas))
        }
    } catch { }

    # Discos físicos
    try {
        $smart = @{}
        try {
            foreach ($s in @(Get-CimInstance -Namespace 'root\wmi' -ClassName MSStorageDriver_FailurePredictStatus -ErrorAction Stop)) {
                $smart[([string]$s.InstanceName).ToUpper()] = [bool]$s.PredictFailure
            }
        } catch { }
        $filas = New-Object System.Collections.ArrayList
        foreach ($d in @(Get-CimInstance Win32_DiskDrive)) {
            $clave = ([string]$d.PNPDeviceID + '_0').ToUpper()
            $estSmart = @{ T = 'N/D'; C = '' }
            if ($smart.ContainsKey($clave)) {
                if ($smart[$clave]) {
                    $estSmart = @{ T = 'Fallo previsto'; C = 'mal' }
                    [void]$avisos.Add("El disco $($d.Model) informa de fallo previsto (SMART). Conviene copiar los datos y sustituirlo.")
                } else { $estSmart = @{ T = 'Correcto'; C = 'ok' } }
            }
            $estado = if ($d.Status -eq 'OK') { @{ T = 'OK'; C = 'ok' } } else { @{ T = [string]$d.Status; C = 'aviso' } }
            [void]$filas.Add(@([string]$d.Model, (Format-Tamano $d.Size), [string]$d.InterfaceType, ([string]$d.SerialNumber).Trim(), $estado, $estSmart))
        }
        [void]$sb.Append('<h2>Discos físicos</h2>' + (New-TablaHtml -Columnas @('Modelo', 'Tamaño', 'Interfaz', 'Nº de serie', 'Estado', 'SMART') -Filas $filas))
        [void]$sb.Append('<p>SMART solo se muestra cuando el controlador del disco lo expone; "N/D" no significa que el disco esté bien o mal.</p>')
    } catch { }

    # Volúmenes
    try {
        $filas = New-Object System.Collections.ArrayList
        foreach ($v in @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3')) {
            if (-not $v.Size) { continue }
            $usado = 100 - (100 * [double]$v.FreeSpace / [double]$v.Size)
            $libre = 100 - $usado
            $clase = if ($usado -ge 90) { 'lleno' } else { '' }
            $barra = "<div class='barra'><i class='$clase' style='width:{0}%'></i></div> {1:N0} % libre" -f [int][Math]::Round($usado), $libre
            [void]$filas.Add(@([string]$v.DeviceID, [string]$v.VolumeName, [string]$v.FileSystem, (Format-Tamano $v.Size), (Format-Tamano $v.FreeSpace), @{ H = $barra }))
            if ($libre -lt 10) { [void]$avisos.Add(("La unidad {0} tiene solo un {1:N0} % de espacio libre." -f $v.DeviceID, $libre)) }
        }
        [void]$sb.Append('<h2>Unidades</h2>' + (New-TablaHtml -Columnas @('Unidad', 'Etiqueta', 'Sistema', 'Tamaño', 'Libre', 'Ocupación') -Filas $filas))
    } catch { }

    # Red
    if ($Datos.IncluirRed) {
        try {
            $filas = New-Object System.Collections.ArrayList
            foreach ($r in @(Get-DatosRed | Where-Object { $_.Conectado })) {
                $nom = $r.Nombre
                if ($r.SSID) { $nom = "$($r.Nombre) ($($r.SSID))" }
                [void]$filas.Add(@($nom, $r.Tipo, $r.MAC, (Join-Texto $r.IPv4), (Join-Texto $r.GW), (Join-Texto $r.DNS), $(if ($r.DHCP) { 'DHCP' } else { 'IP fija' })))
            }
            [void]$sb.Append('<h2>Red</h2>' + (New-TablaHtml -Columnas @('Conexión', 'Tipo', 'MAC', 'IPv4', 'Puerta de enlace', 'DNS', 'Config.') -Filas $filas))
        } catch { }
    }

    # Dispositivos con problemas
    try {
        $probl = @(Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0')
        if ($probl.Count -gt 0) {
            $filas = New-Object System.Collections.ArrayList
            foreach ($p in ($probl | Sort-Object PNPClass, Name)) {
                $cod = [int]$p.ConfigManagerErrorCode
                $txt = $script:TextoProblemaPnP[$cod]
                if (-not $txt) { $txt = 'Problema sin descripción' }
                [void]$filas.Add(@([string]$p.Name, [string]$p.PNPClass, @{ T = "Código $cod"; C = 'mal' }, $txt))
            }
            [void]$sb.Append("<h2>Dispositivos con problemas ($($probl.Count))</h2>" + (New-TablaHtml -Columnas @('Dispositivo', 'Clase', 'Código', 'Descripción') -Filas $filas))
            [void]$avisos.Add("Hay $($probl.Count) dispositivo(s) con problemas en el Administrador de dispositivos.")
        } else {
            [void]$sb.Append("<h2>Dispositivos con problemas</h2><p class='ok'>No se han detectado dispositivos con errores.</p>")
        }
    } catch { }

    # Avisos (se insertan al principio, tras los datos de la orden)
    if ($avisos.Count -gt 0) {
        $li = ($avisos | ForEach-Object { '<li>' + (Esc-Html $_) + '</li>' }) -join ''
        $cajaAvisos = "<h2>Avisos automáticos</h2><div class='cajaavisos'><ul>$li</ul></div>"
    } else {
        $cajaAvisos = "<h2>Avisos automáticos</h2><div class='cajaavisos bien'>No se han detectado incidencias en esta revisión.</div>"
    }
    $texto = $sb.ToString()
    $marca = '<h2>Equipo</h2>'
    $i = $texto.IndexOf($marca)
    if ($i -ge 0) { $texto = $texto.Substring(0, $i) + $cajaAvisos + $texto.Substring($i) } else { $texto += $cajaAvisos }

    # Observaciones y actuaciones
    $texto += "<h2>Observaciones</h2><div class='obs'>$obsHtml</div>"
    if ($Datos.IncluirLog -and (Test-Path -LiteralPath $FicheroLog)) {
        $lineas = @(Get-Content -LiteralPath $FicheroLog -Tail 80 -Encoding UTF8)
        if ($lineas.Count -gt 0) {
            $texto += '<h2>Actuaciones registradas hoy por Navaja</h2><pre>' + (Esc-Html ($lineas -join "`r`n")) + '</pre>'
        }
    }
    return (New-PaginaHtml -Titulo "Informe del equipo - $env:COMPUTERNAME" -Cuerpo $texto)
}

function Show-InformeEquipo {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = 'Informe del equipo'
    $dlg.ClientSize = New-Object System.Drawing.Size(560, 360)
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.Font = $form.Font

    $campos = @{}
    $y = 14
    foreach ($def in @(@('Cliente', 'Cliente'), @('Orden', 'Nº de orden'), @('Tecnico', 'Técnico'))) {
        $l = New-Object System.Windows.Forms.Label
        $l.Text = $def[1]; $l.Left = 14; $l.Top = $y + 3; $l.Width = 110
        $t = New-Object System.Windows.Forms.TextBox
        $t.Left = 130; $t.Top = $y; $t.Width = 416
        $dlg.Controls.Add($l); $dlg.Controls.Add($t)
        $campos[$def[0]] = $t
        $y += 32
    }
    $campos.Tecnico.Text = if ($Sesion.Tecnico) { [string]$Sesion.Tecnico } else { [string]$Config.Tecnico }

    $lo = New-Object System.Windows.Forms.Label
    $lo.Text = 'Observaciones'; $lo.Left = 14; $lo.Top = $y + 3; $lo.Width = 110
    $obs = New-Object System.Windows.Forms.TextBox
    $obs.Left = 130; $obs.Top = $y; $obs.Width = 416; $obs.Height = 120
    $obs.Multiline = $true; $obs.ScrollBars = 'Vertical'; $obs.AcceptsReturn = $true
    $dlg.Controls.Add($lo); $dlg.Controls.Add($obs)
    $y += 130

    $chkRed = New-Object System.Windows.Forms.CheckBox
    $chkRed.Text = 'Incluir la configuración de red'; $chkRed.Left = 130; $chkRed.Top = $y; $chkRed.Width = 400; $chkRed.Checked = $true
    $chkLog = New-Object System.Windows.Forms.CheckBox
    $chkLog.Text = 'Incluir las actuaciones registradas hoy por Navaja'; $chkLog.Left = 130; $chkLog.Top = $y + 26; $chkLog.Width = 400; $chkLog.Checked = $true
    $dlg.Controls.Add($chkRed); $dlg.Controls.Add($chkLog)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'Generar informe'; $ok.Left = 330; $ok.Top = 322; $ok.Width = 130; $ok.DialogResult = 'OK'
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Cancelar'; $cancel.Left = 466; $cancel.Top = 322; $cancel.Width = 80; $cancel.DialogResult = 'Cancel'
    $dlg.Controls.Add($ok); $dlg.Controls.Add($cancel)
    $dlg.AcceptButton = $ok
    $dlg.CancelButton = $cancel

    $resultado = $dlg.ShowDialog($form)
    $datos = @{
        Cliente       = $campos.Cliente.Text.Trim()
        Orden         = $campos.Orden.Text.Trim()
        Tecnico       = $campos.Tecnico.Text.Trim()
        Observaciones = $obs.Text
        IncluirRed    = $chkRed.Checked
        IncluirLog    = $chkLog.Checked
    }
    $dlg.Dispose()
    if ($resultado -ne 'OK') { return }
    $Sesion.Tecnico = $datos.Tecnico

    $form.Cursor = 'WaitCursor'
    $textoEstado.Text = 'Generando informe del equipo...'
    $form.Refresh()
    try {
        $ruta = Save-Informe 'Equipo' (New-InformeEquipo $datos)
        Write-Registro "Informe del equipo generado: $ruta (cliente: $($datos.Cliente), orden: $($datos.Orden))"
        $textoEstado.Text = "Informe del equipo guardado: $ruta"
        Open-Informe $ruta
    } catch {
        Show-Aviso "No se ha podido generar el informe.`r`n$($_.Exception.Message)"
    } finally {
        $form.Cursor = 'Default'
    }
}
