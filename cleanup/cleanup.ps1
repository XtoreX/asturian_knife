# Limpieza de residuos de Windows. Se lanza desde Navaja (consola con permisos de administrador).
# Opciones: TempSistema, TempUsuarios, CacheNavegadores, Cookies, Historial, CacheWU, HistoricoWU, Fantasma

param(
    [string[]]$Opciones = @('TempSistema', 'TempUsuarios', 'CacheNavegadores', 'CacheWU'),
    [switch]$CerrarNavegadores,
    [switch]$ConservarCOM
)

# Cada borrado va protegido; un fallo suelto no debe parar la limpieza
$ErrorActionPreference = 'Continue'
if (-not (Get-Command Vaciar-Carpeta -ErrorAction SilentlyContinue)) {
    . (Join-Path (Split-Path $PSScriptRoot -Parent) 'modules\_common.ps1')
}
if (-not (Test-Admin)) { throw 'La limpieza requiere ejecutarse como administrador.' }

$sel = @($Opciones)
function Tiene {
    param([string]$Opcion)
    return ($sel -contains $Opcion)
}
function Titulo {
    param([string]$Texto)
    Write-Host "`n== $Texto ==" -ForegroundColor Cyan
}
function Borrar-Fichero {
    param([string]$Ruta)
    if (-not (Test-Path -LiteralPath $Ruta -PathType Leaf)) { return }
    try {
        $tam = [long](Get-Item -LiteralPath $Ruta -Force).Length
        Remove-Item -LiteralPath $Ruta -Force -ErrorAction Stop
        $global:Nav.Borrados++
        $global:Nav.Liberado += $tam
    } catch { $global:Nav.Omitidos++ }
}

$b0 = $global:Nav.Borrados
$o0 = $global:Nav.Omitidos
$l0 = $global:Nav.Liberado
$perfiles = @(Get-PerfilesUsuario)
$cache = Tiene 'CacheNavegadores'
$cookies = Tiene 'Cookies'
$historial = Tiene 'Historial'

if ($CerrarNavegadores) {
    Titulo 'Cerrando navegadores'
    foreach ($n in 'msedge', 'chrome', 'chromium', 'firefox') {
        Get-Process -Name $n -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    }
    Start-Sleep -Seconds 2
}

if (Tiene 'TempSistema') {
    Titulo 'Temporales del sistema'
    Vaciar-Carpeta (Join-Path $env:SystemDrive 'Temp')
    Vaciar-Carpeta (Join-Path $env:SystemRoot 'Temp')
}

if (Tiene 'TempUsuarios') {
    Titulo 'Temporales de los usuarios'
    foreach ($p in $perfiles) {
        Write-Host "  $($p.Nombre)"
        Vaciar-Carpeta (Join-Path $p.Ruta 'AppData\Local\Temp')
    }
}

if ($cache -or $cookies -or $historial) {
    Titulo 'Navegadores'
    $chromium = @(
        @{ Nombre = 'Microsoft Edge'; Raiz = 'AppData\Local\Microsoft\Edge\User Data' },
        @{ Nombre = 'Google Chrome';  Raiz = 'AppData\Local\Google\Chrome\User Data' },
        @{ Nombre = 'Chromium';       Raiz = 'AppData\Local\Chromium\User Data' }
    )
    foreach ($p in $perfiles) {
        Write-Host "  $($p.Nombre)"
        # Navegadores basados en Chromium: perfiles Default y Profile N
        foreach ($c in $chromium) {
            $ud = Join-Path $p.Ruta $c.Raiz
            if (-not (Test-Path -LiteralPath $ud -PathType Container)) { continue }
            Write-Host "    $($c.Nombre)"
            $dirs = @(Get-ChildItem -LiteralPath $ud -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^(Default|Profile \d+)$' })
            foreach ($d in $dirs) {
                if ($cache) {
                    foreach ($sub in 'Cache', 'Code Cache', 'GPUCache', 'Media Cache', 'Service Worker\CacheStorage') {
                        Vaciar-Carpeta (Join-Path $d.FullName $sub)
                    }
                }
                if ($cookies) {
                    foreach ($f in 'Network\Cookies', 'Network\Cookies-journal', 'Cookies', 'Cookies-journal') { Borrar-Fichero (Join-Path $d.FullName $f) }
                }
                if ($historial) {
                    foreach ($f in 'History', 'History-journal', 'Top Sites', 'Top Sites-journal', 'Visited Links') { Borrar-Fichero (Join-Path $d.FullName $f) }
                }
            }
        }
        # Firefox: la caché está en AppData\Local y las cookies en AppData\Roaming
        if ($cache) {
            $ffl = Join-Path $p.Ruta 'AppData\Local\Mozilla\Firefox\Profiles'
            foreach ($d in @(Get-ChildItem -LiteralPath $ffl -Directory -ErrorAction SilentlyContinue)) {
                Write-Host "    Firefox ($($d.Name))"
                foreach ($sub in 'cache2', 'startupCache', 'thumbnails', 'jumpListCache') { Vaciar-Carpeta (Join-Path $d.FullName $sub) }
            }
        }
        if ($cookies) {
            $ffr = Join-Path $p.Ruta 'AppData\Roaming\Mozilla\Firefox\Profiles'
            foreach ($d in @(Get-ChildItem -LiteralPath $ffr -Directory -ErrorAction SilentlyContinue)) {
                foreach ($f in 'cookies.sqlite', 'cookies.sqlite-wal', 'cookies.sqlite-shm') { Borrar-Fichero (Join-Path $d.FullName $f) }
            }
        }
        # Internet Explorer / componentes heredados de Windows
        $win = Join-Path $p.Ruta 'AppData\Local\Microsoft\Windows'
        if ($cache) {
            foreach ($sub in 'INetCache', 'Temporary Internet Files', 'WebCache') { Vaciar-Carpeta (Join-Path $win $sub) }
        }
        if ($cookies) { Vaciar-Carpeta (Join-Path $win 'INetCookies') }
        if ($historial) { Vaciar-Carpeta (Join-Path $win 'History') }
    }
}

if ((Tiene 'CacheWU') -or (Tiene 'HistoricoWU')) {
    Titulo 'Windows Update'
    $estaban = @()
    foreach ($s in 'wuauserv', 'bits') {
        $sv = Get-Service -Name $s -ErrorAction SilentlyContinue
        if ($sv -and $sv.Status -eq 'Running') {
            $estaban += $s
            Stop-Service -Name $s -Force -ErrorAction SilentlyContinue
            try { $sv.WaitForStatus('Stopped', '00:00:30') } catch { }
        }
    }
    $sd = Join-Path $env:SystemRoot 'SoftwareDistribution'
    if (Tiene 'CacheWU') { Vaciar-Carpeta (Join-Path $sd 'Download') }
    if (Tiene 'HistoricoWU') { Vaciar-Carpeta (Join-Path $sd 'DataStore') }
    foreach ($s in $estaban) { Start-Service -Name $s -ErrorAction SilentlyContinue }
}

if (Tiene 'Fantasma') {
    Titulo 'Dispositivos fantasma'
    $build = [int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuildNumber
    if (-not (Get-Command Get-PnpDevice -ErrorAction SilentlyContinue)) {
        Write-Warning 'Get-PnpDevice no está disponible en este Windows.'
        $global:Nav.Fallos++
    } elseif ($build -lt 19041) {
        Write-Warning 'Quitar dispositivos requiere Windows 10 2004 (build 19041) o posterior.'
        $global:Nav.Fallos++
    } else {
        $fantasmas = @(Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object { Test-DispositivoFantasma $_ })
        $quitados = 0; $conservados = 0; $errores = 0
        foreach ($d in $fantasmas) {
            $nombre = if ($d.FriendlyName) { [string]$d.FriendlyName } else { [string]$d.InstanceId }
            if ($ConservarCOM -and ([string]$d.Class -eq 'Ports' -or [string]$d.InstanceId -match 'FTDIBUS')) { $conservados++; continue }
            & pnputil.exe /remove-device $d.InstanceId | Out-Null
            if ($LASTEXITCODE -eq 0 -or $LASTEXITCODE -eq 3010) { $quitados++; Write-Host "  quitado: $nombre" }
            else { $errores++ }
        }
        $global:LASTEXITCODE = 0
        Write-Host ("Fantasmas encontrados: {0}. Quitados: {1}. Conservados (COM/serie): {2}. Con error: {3}." -f $fantasmas.Count, $quitados, $conservados, $errores)
        if ($errores -gt 0) { $global:Nav.Fallos++ }
    }
}

$borrados = $global:Nav.Borrados - $b0
$omitidos = $global:Nav.Omitidos - $o0
$mb = ($global:Nav.Liberado - $l0) / 1MB
$resumen = ('Ficheros borrados: {0} | omitidos (en uso o sin permiso): {1} | espacio liberado: {2:N1} MB' -f $borrados, $omitidos, $mb)
Write-Host "`n$resumen" -ForegroundColor Green
Anotar "Limpieza: $resumen"
