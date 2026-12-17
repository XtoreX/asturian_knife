# Utilidades para los scripts de Tweaks (se cargan con:  . (Join-Path $PSScriptRoot '_common.ps1') )
# Convención de cada tweak:  cabecera "#@ Clave: valor" (Nombre, Grupo, Descripcion, Aviso, Riesgo, Admin, Reinicio)
# y parámetro  -Accion Estado | Aplicar | Revertir.  Estado devuelve: Aplicado, Parcial o No aplicado.

. (Join-Path (Split-Path $PSScriptRoot -Parent) 'modules\_common.ps1')

$script:DirDatos = Join-Path (Split-Path $PSScriptRoot -Parent) 'data'
$script:FicheroPrevios = Join-Path $script:DirDatos ('previos_{0}.json' -f [System.Net.Dns]::GetHostName())

function Exigir-Admin {
    if (-not (Test-Admin)) { throw 'Esta acción requiere ejecutarse como administrador.' }
}

# Lee un valor del Registro; $null si no existe. Conserva el tipo (p. ej. byte[] en valores binarios)
function Get-ValorRegistro {
    param([string]$Ruta, [string]$Nombre)
    $valor = $null
    try {
        $k = Get-Item -LiteralPath $Ruta -ErrorAction Stop
        if (@($k.GetValueNames()) -contains $Nombre) {
            $valor = $k.GetValue($Nombre, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        }
    } catch { }
    return ,$valor
}

function Get-Previos {
    $lista = @()
    if (Test-Path -LiteralPath $script:FicheroPrevios) {
        try {
            $datos = Get-Content -LiteralPath $script:FicheroPrevios -Raw -Encoding UTF8 | ConvertFrom-Json
            $lista = @($datos | ForEach-Object { $_ })
        } catch { }
    }
    return @($lista)
}

function Save-Previos {
    param($Lista)
    if (-not (Test-Path -LiteralPath $script:DirDatos)) { [void](New-Item -ItemType Directory -Path $script:DirDatos -Force) }
    Set-Content -LiteralPath $script:FicheroPrevios -Value (ConvertTo-Json -InputObject @($Lista) -Depth 3) -Encoding UTF8
}

# Guarda el valor original la primera vez que se toca (para poder revertir)
function Save-ValorPrevio {
    param([string]$Etiqueta, [string]$Ruta, [string]$Nombre)
    $clave = "$Etiqueta|$Ruta|$Nombre"
    $lista = @(Get-Previos)
    if (@($lista | Where-Object { $_.Clave -eq $clave }).Count -gt 0) { return }
    $existe = $false; $tipo = ''; $datos = ''
    try {
        $k = Get-Item -LiteralPath $Ruta -ErrorAction Stop
        if (@($k.GetValueNames()) -contains $Nombre) {
            $existe = $true
            $tipo = [string]$k.GetValueKind($Nombre)
            $v = $k.GetValue($Nombre, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            if ($tipo -eq 'Binary') { $datos = [Convert]::ToBase64String([byte[]]$v) }
            elseif ($tipo -eq 'MultiString') { $datos = (@($v) -join "`n") }
            else { $datos = [string]$v }
        }
    } catch { }
    $lista += New-Object psobject -Property ([ordered]@{ Clave = $clave; Existia = $existe; Tipo = $tipo; Datos = $datos })
    Save-Previos $lista
}

function Set-ValorRegistro {
    param([string]$Ruta, [string]$Nombre, $Valor, [string]$Tipo, [string]$Etiqueta = '')
    if (-not (Test-Path -LiteralPath $Ruta)) { [void](New-Item -Path $Ruta -Force) }
    Save-ValorPrevio -Etiqueta $Etiqueta -Ruta $Ruta -Nombre $Nombre
    Set-ItemProperty -LiteralPath $Ruta -Name $Nombre -Value $Valor -Type $Tipo -Force
}

# Devuelve $true si había un valor anterior guardado y lo ha restaurado (o eliminado, si no existía)
function Restore-ValorRegistro {
    param([string]$Ruta, [string]$Nombre, [string]$Etiqueta = '')
    $clave = "$Etiqueta|$Ruta|$Nombre"
    $lista = @(Get-Previos)
    $p = @($lista | Where-Object { $_.Clave -eq $clave }) | Select-Object -First 1
    if (-not $p) { return $false }
    if ($p.Existia) {
        if (-not (Test-Path -LiteralPath $Ruta)) { [void](New-Item -Path $Ruta -Force) }
        $valor = [string]$p.Datos
        switch ([string]$p.Tipo) {
            'DWord'       { $valor = [int]$p.Datos }
            'QWord'       { $valor = [long]$p.Datos }
            'Binary'      { $valor = [byte[]][Convert]::FromBase64String([string]$p.Datos) }
            'MultiString' { $valor = [string[]]([string]$p.Datos -split "`n") }
        }
        Set-ItemProperty -LiteralPath $Ruta -Name $Nombre -Value $valor -Type ([string]$p.Tipo) -Force
    } else {
        Remove-ItemProperty -LiteralPath $Ruta -Name $Nombre -ErrorAction SilentlyContinue
    }
    Save-Previos @($lista | Where-Object { $_.Clave -ne $clave })
    return $true
}

# Ejecuta un bloque sobre el registro de cada perfil de usuario y del perfil por defecto.
# El bloque recibe: $Raiz (ruta del proveedor), $Etiqueta (SID o DEFAULT) y $NombrePerfil.
function Invoke-EnPerfiles {
    param([scriptblock]$Accion)
    $ErrorActionPreference = 'Continue'
    $perfiles = New-Object System.Collections.ArrayList
    foreach ($u in @(Get-PerfilesUsuario)) {
        [void]$perfiles.Add(@{ Etiqueta = $u.Sid; Nombre = $u.Nombre; Hive = $u.Hive; Sid = $u.Sid })
    }
    [void]$perfiles.Add(@{ Etiqueta = 'DEFAULT'; Nombre = 'Perfil por defecto (nuevos usuarios)'; Hive = (Join-Path $env:SystemDrive 'Users\Default\NTUSER.DAT'); Sid = '' })

    foreach ($p in $perfiles) {
        $raiz = $null
        $cargado = $false
        if ($p.Sid -and (Test-Path -LiteralPath ('Registry::HKEY_USERS\' + $p.Sid))) {
            # Perfil con sesión abierta: ya está cargado
            $raiz = 'Registry::HKEY_USERS\' + $p.Sid
        } elseif (Test-Path -LiteralPath $p.Hive) {
            & reg.exe load 'HKU\Navaja_tmp' $p.Hive 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) { $raiz = 'Registry::HKEY_USERS\Navaja_tmp'; $cargado = $true }
        }
        if (-not $raiz) {
            Write-Warning "No se puede acceder al perfil: $($p.Nombre)"
            $global:Nav.Fallos++
            continue
        }
        try {
            & $Accion $raiz $p.Etiqueta $p.Nombre
        } catch {
            Write-Warning "Error en el perfil $($p.Nombre): $($_.Exception.Message)"
            $global:Nav.Fallos++
        } finally {
            if ($cargado) {
                $ok = $false
                for ($i = 0; $i -lt 5 -and -not $ok; $i++) {
                    [gc]::Collect()
                    [gc]::WaitForPendingFinalizers()
                    & reg.exe unload 'HKU\Navaja_tmp' 2>&1 | Out-Null
                    if ($LASTEXITCODE -eq 0) { $ok = $true } else { Start-Sleep -Milliseconds 400 }
                }
                if (-not $ok) {
                    Write-Warning "No se ha podido descargar el perfil temporal de $($p.Nombre)."
                    $global:Nav.Fallos++
                }
            }
        }
    }
}
