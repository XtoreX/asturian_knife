# Funciones comunes: las usan el programa principal, las consolas de tareas y los scripts de Tweaks y Limpieza.
# Variables que pueden existir: $FicheroLog, $DirBase, $FormatoNombre

# Contadores compartidos entre la consola de la tarea y los scripts que ésta lanza
if (-not $global:Nav) { $global:Nav = @{ Fallos = 0; Borrados = 0; Omitidos = 0; Liberado = [long]0 } }

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# Nombre base de informes y carpetas. Variables: {FECHAHORA} {FECHA} {HORA} {HOST} (en mayúsculas)
function Get-NombreBase {
    param([string]$Formato)
    $ahora = Get-Date
    $equipo = [System.Net.Dns]::GetHostName()
    if ([string]::IsNullOrWhiteSpace($Formato)) { $Formato = '{FECHAHORA}_{HOST}' }
    $n = $Formato.Replace('{FECHAHORA}', $ahora.ToString('yyyyMMddHHmmss'))
    $n = $n.Replace('{FECHA}', $ahora.ToString('yyyyMMdd')).Replace('{HORA}', $ahora.ToString('HHmmss'))
    $n = $n.Replace('{HOST}', $equipo)
    $n = ($n -replace '[\\/:*?"<>|\x00-\x1F]', '_').Trim().TrimEnd('.')
    if (-not $n) { $n = '{0}_{1}' -f $ahora.ToString('yyyyMMddHHmmss'), $equipo }
    return $n
}

# Ruta de un informe: <nombre base>_<Tipo>.<extensión>, dentro de Informes\
function Ruta-Informe {
    param([string]$Tipo, [string]$Extension)
    $d = Join-Path $DirBase 'reports'
    [void](New-Item -ItemType Directory -Path $d -Force)
    return (Join-Path $d ('{0}_{1}.{2}' -f (Get-NombreBase $FormatoNombre), $Tipo, $Extension))
}

function Anotar {
    param([string]$Texto)
    if (-not $FicheroLog) { return }
    try {
        $linea = '{0}  [{1}\{2}]  {3}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $env:USERDOMAIN, $env:USERNAME, $Texto
        Add-Content -LiteralPath $FicheroLog -Value $linea -Encoding UTF8
    } catch { Write-Warning "No se puede escribir en el registro: $($_.Exception.Message)" }
}

# Ejecuta un paso y comprueba errores y códigos de salida
function Paso {
    param([string]$Titulo, [scriptblock]$Bloque)
    Write-Host "`n>> $Titulo" -ForegroundColor Cyan
    $global:LASTEXITCODE = 0
    try {
        & $Bloque
        if ($global:LASTEXITCODE -ne 0) {
            $global:Nav.Fallos++
            Anotar "  $Titulo : código de salida $($global:LASTEXITCODE)"
            Write-Warning "Código de salida: $($global:LASTEXITCODE)"
        } else { Anotar "  $Titulo : código de salida 0 / sin errores" }
    } catch {
        $global:Nav.Fallos++
        Anotar "  $Titulo : ERROR $($_.Exception.Message)"
        Write-Host $_.Exception.Message -ForegroundColor Red
    }
}

# Cuenta atrás; cualquier tecla mantiene la ventana abierta
function Cerrar-Consola {
    param([int]$Segundos)
    if ($Segundos -gt 0) {
        try {
            $Host.UI.RawUI.FlushInputBuffer()
            Write-Host 'Pulse una tecla para mantener la ventana abierta.'
            $fin = (Get-Date).AddSeconds($Segundos)
            while ((Get-Date) -lt $fin) {
                if ([Console]::KeyAvailable) {
                    [void][Console]::ReadKey($true)
                    Write-Host ''
                    [void](Read-Host 'Ventana retenida. Pulse Intro para cerrar')
                    return
                }
                $resto = [int][Math]::Ceiling(($fin - (Get-Date)).TotalSeconds)
                Write-Host "`rCierre automático en $resto s   " -NoNewline
                Start-Sleep -Milliseconds 100
            }
            return
        } catch { Write-Warning 'No se puede usar la cuenta atrás en esta consola.' }
    }
    [void](Read-Host 'Pulse Intro para cerrar')
}

# Convierte un texto en un nombre de carpeta válido y no demasiado largo
function Limpiar-Nombre {
    param([string]$Texto, [int]$Maximo)
    $t = $Texto -replace '\((R|TM|C)\)', '' -replace '[\\/:*?"<>|\x00-\x1F]', '-'
    $t = ($t.Replace('[', '(').Replace(']', ')') -replace '\s+', ' ').Trim()
    if ($t.Length -gt $Maximo) { $t = $t.Substring(0, $Maximo) }
    return $t.TrimEnd(' ', '.')
}

# Exporta cada paquete a una carpeta "Dispositivo - Versión" y crea indice.csv
function Exportar-Paquetes {
    param([string]$Destino, [hashtable]$Mapa, [string[]]$Solo)
    $paquetes = @(Get-WindowsDriver -Online | Where-Object { -not $Solo -or $Solo -contains $_.Driver })
    if (-not $paquetes) { throw 'No se han encontrado paquetes de drivers para exportar.' }
    foreach ($s in $Solo) {
        if (@($paquetes | ForEach-Object { $_.Driver }) -notcontains $s) {
            $global:Nav.Fallos++
            Anotar "  No encontrado en el almacén: $s"
            Write-Warning "No encontrado en el almacén: $s"
        }
    }
    $indice = foreach ($pq in ($paquetes | Sort-Object ClassName, ProviderName, Driver)) {
        $oem = [string]$pq.Driver
        $original = [IO.Path]::GetFileNameWithoutExtension([string]$pq.OriginalFileName)
        $dispositivos = @($Mapa[$oem] | Where-Object { $_ })
        if ($dispositivos) {
            $titulo = $dispositivos[0]
            $extra = if ($dispositivos.Count -gt 1) { " (+$($dispositivos.Count - 1))" } else { '' }
        } else {
            $titulo = "$($pq.ClassName) - $($pq.ProviderName) - $original"
            $extra = ''
        }
        $raiz = "$(Limpiar-Nombre $titulo 70)$extra - $(Limpiar-Nombre ([string]$pq.Version) 30)"
        $carpeta = $raiz
        $n = 2
        while (Test-Path -LiteralPath (Join-Path $Destino $carpeta)) { $carpeta = "$raiz ($n)"; $n++ }
        $ruta = Join-Path $Destino $carpeta

        $antes = $global:Nav.Fallos
        Paso "$carpeta [$oem]" {
            [void][IO.Directory]::CreateDirectory($ruta)
            pnputil.exe /export-driver $oem $ruta
        } | Out-Host
        New-Object psobject -Property ([ordered]@{
            Carpeta      = $carpeta
            INF          = $oem
            INFOriginal  = $original
            Clase        = $pq.ClassName
            Proveedor    = $pq.ProviderName
            Version      = $pq.Version
            Dispositivos = $dispositivos -join ' | '
            Resultado    = if ($global:Nav.Fallos -gt $antes) { 'ERROR' } else { 'OK' }
        })
    }
    $indice | Export-Csv -LiteralPath (Join-Path $Destino 'indice.csv') -Delimiter ';' -NoTypeInformation -Encoding UTF8
    Write-Host "`nPaquetes procesados: $(@($indice).Count). Carpeta: $Destino"
}

# Perfiles de usuario existentes (cuentas locales, de dominio y de Azure AD)
function Get-PerfilesUsuario {
    $lista = @()
    $raiz = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'
    foreach ($k in @(Get-ChildItem -LiteralPath $raiz -ErrorAction SilentlyContinue)) {
        $sid = $k.PSChildName
        if ($sid -notmatch '^S-1-(5-21|12-1)-[\d-]+$') { continue }
        $ruta = [Environment]::ExpandEnvironmentVariables([string]$k.GetValue('ProfileImagePath'))
        if (-not $ruta -or -not (Test-Path -LiteralPath $ruta -PathType Container)) { continue }
        $lista += New-Object psobject -Property ([ordered]@{
            Sid    = $sid
            Nombre = (Split-Path $ruta -Leaf)
            Ruta   = $ruta
            Hive   = (Join-Path $ruta 'NTUSER.DAT')
        })
    }
    return @($lista)
}

# Borra el contenido de una carpeta sin seguir enlaces ni uniones; con DiasMinimos solo ficheros más antiguos
function Vaciar-Carpeta {
    param([string]$Ruta, [int]$DiasMinimos = 0)
    if (-not $Ruta -or -not (Test-Path -LiteralPath $Ruta -PathType Container)) { return }
    $raiz = Get-Item -LiteralPath $Ruta -Force
    if ($raiz.Attributes -band [IO.FileAttributes]::ReparsePoint) { return }
    $limite = (Get-Date).AddDays(-$DiasMinimos)
    $pendientes = New-Object System.Collections.Stack
    $carpetas = New-Object System.Collections.ArrayList
    $pendientes.Push($Ruta)
    while ($pendientes.Count -gt 0) {
        $actual = $pendientes.Pop()
        foreach ($e in @(Get-ChildItem -LiteralPath $actual -Force -ErrorAction SilentlyContinue)) {
            if ($e.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($e.PSIsContainer) { $pendientes.Push($e.FullName); [void]$carpetas.Add($e.FullName); continue }
            if ($DiasMinimos -gt 0 -and ($e.LastWriteTime -ge $limite -or $e.CreationTime -ge $limite)) { continue }
            try {
                $tam = [long]$e.Length
                Remove-Item -LiteralPath $e.FullName -Force -ErrorAction Stop
                $global:Nav.Borrados++
                $global:Nav.Liberado += $tam
            } catch { $global:Nav.Omitidos++ }
        }
    }
    # Subcarpetas que hayan quedado vacías, las más profundas primero
    foreach ($c in @($carpetas | Sort-Object { $_.Length } -Descending)) {
        try { [IO.Directory]::Delete($c) } catch { }
    }
}

# Borra ficheros con más de 2 días e informa
function Limpiar-Carpeta {
    param([string]$Ruta)
    $b0 = $global:Nav.Borrados
    $o0 = $global:Nav.Omitidos
    Vaciar-Carpeta -Ruta $Ruta -DiasMinimos 2
    Write-Host "$Ruta : $($global:Nav.Borrados - $b0) ficheros borrados, $($global:Nav.Omitidos - $o0) omitidos (en uso o sin permiso)"
}

# ¿Es un dispositivo fantasma (no conectado)? Recibe un objeto de Get-PnpDevice
function Test-DispositivoFantasma {
    param($Dispositivo)
    $p = [string]$Dispositivo.Problem
    $c = [string]$Dispositivo.ConfigManagerErrorCode
    return ($p -eq 'CM_PROB_PHANTOM' -or $c -eq 'CM_PROB_PHANTOM' -or $c -eq '45')
}
