param (
    [int]$Horas = 24,
    [string[]]$Registros = @('System', 'Application'),
    [string]$RutaCatalogo = "$PSScriptRoot\error_catalog.json",
    [int]$InspectarID,
    [string]$Provider,
    [switch]$AbrirDoc,
    [switch]$EjecutarFix,
    [switch]$CrearPlantillas
)

# Función auxiliar para normalizar el nombre del archivo <ID>_<Provider>.ps1
function Get-NombreScriptFix {
    param ([int]$Id, [string]$NombreProvider)
    $ProviderLimpio = $NombreProvider -replace '[^a-zA-Z0-9\-]', '_'
    return "fixes\${Id}_${ProviderLimpio}.ps1"
}

# Cargar catálogo JSON
$Catalogo = @()
if (Test-Path $RutaCatalogo) {
    $Catalogo = Get-Content -Path $RutaCatalogo -Raw -Encoding UTF8 | ConvertFrom-Json
}

# Opción: Generar automáticamente los ficheros .ps1 que falten en la carpeta fixes\
if ($CrearPlantillas) {
    $CarpetaFixes = Join-Path $PSScriptRoot "fixes"
    if (-not (Test-Path $CarpetaFixes)) { New-Item -ItemType Directory -Path $CarpetaFixes | Out-Null }

    foreach ($Item in $Catalogo) {
        $RelPath = if ($Item.FixFile) { $Item.FixFile } else { Get-NombreScriptFix -Id $Item.Id -NombreProvider $Item.Provider }
        $FullPath = Join-Path $PSScriptRoot $RelPath

        if (-not (Test-Path $FullPath)) {
            $Plantilla = @"
<#
.SYNOPSIS
    Remediation / Info script para Event ID $($Item.Id) ($($Item.Provider))
.DESCRIPTION
    $($Item.Descripcion)
.LINK
    $($Item.DocUrl)
#>

Write-Host "=== Ejecutando módulo para ID $($Item.Id) - $($Item.Provider) ===" -ForegroundColor Cyan
Write-Host "Descripción: $($Item.Descripcion)" -ForegroundColor Yellow

# TODO: Añadir aquí el código de diagnóstico, mensaje informativo o reparación.
"@
            Set-Content -Path $FullPath -Value $Plantilla -Encoding UTF8
            Write-Host "Plantilla creada: $RelPath" -ForegroundColor Green
        }
    }
    exit
}

# Modo Inspección / Ejecución de un ID concreto
if ($InspectarID) {
    $Coincidencias = $Catalogo | Where-Object { $_.Id -eq $InspectarID }
    if ($Provider) {
        $Coincidencias = $Coincidencias | Where-Object { $_.Provider -like "*$Provider*" }
    }

    $Ficha = $Coincidencias | Select-Object -First 1
    if (-not $Ficha) {
        Write-Warning "No se encontró el ID $InspectarID en el catálogo."
        exit
    }

    $RutaScript = Join-Path $PSScriptRoot $Ficha.FixFile
    $ExisteScript = Test-Path $RutaScript

    Write-Host "`n=== FICHA TÉCNICA EVENTO ID: $($Ficha.Id) ===" -ForegroundColor Yellow
    Write-Host "Origen:      $($Ficha.Provider)"
    Write-Host "Categoría:   $($Ficha.Categoria) [Prioridad: $($Ficha.SeveridadInterna)]"
    Write-Host "Descripción: $($Ficha.Descripcion)"
    Write-Host "Doc Oficial: $($Ficha.DocUrl)" -ForegroundColor Cyan
    Write-Host "Fichero PS1: $($Ficha.FixFile) $(if ($ExisteScript) {'[OK]'} else {'[NO EXISTE]'})" -ForegroundColor Green

    if ($AbrirDoc -and $Ficha.DocUrl) {
        Start-Process $Ficha.DocUrl
    }

    if ($EjecutarFix) {
        if (-not $ExisteScript) {
            Write-Error "No existe el fichero '$RutaScript'. Ejecuta '.\error_finder.ps1 -CrearPlantillas' para generarlo."
            exit
        }
        $Confirmacion = Read-Host "`n¿Ejecutar el script externo '$($Ficha.FixFile)'? (S/N)"
        if ($Confirmacion -eq 'S') {
            & $RutaScript
        }
    }
    exit
}

# Búsqueda habitual de eventos
$FechaInicio = (Get-Date).AddHours(-$Horas)
Write-Host "Buscando errores de las últimas $Horas horas..." -ForegroundColor Cyan

$Eventos = Get-WinEvent -FilterHashtable @{
    LogName   = $Registros
    Level     = @(1, 2)
    StartTime = $FechaInicio
} -ErrorAction SilentlyContinue

if (-not $Eventos) {
    Write-Host "No se encontraron errores en ese rango." -ForegroundColor Green
    exit
}

$Resumen = $Eventos | Group-Object Id, ProviderName | ForEach-Object {
    $PrimerEvento = $_.Group[0]
    $IdActual = $PrimerEvento.Id
    $OrigenActual = $PrimerEvento.ProviderName
    $Ficha = $Catalogo | Where-Object { $_.Id -eq $IdActual -and $_.Provider -eq $OrigenActual }

    $EstadoScript = "Sin catalogar"
    if ($Ficha) {
        $RutaScript = Join-Path $PSScriptRoot $Ficha.FixFile
        $EstadoScript = if (Test-Path $RutaScript) { "Listo (.ps1)" } else { "Falta .ps1" }
    }

    [PSCustomObject]@{
        ID          = $IdActual
        Cant        = $_.Count
        Origen      = $OrigenActual
        Prioridad   = if ($Ficha) { $Ficha.SeveridadInterna } else { "Revisar" }
        ScriptFix   = $EstadoScript
        Descripcion = if ($Ficha) { $Ficha.Descripcion } else { ($PrimerEvento.Message -split "`r?`n")[0] }
    }
}

$Resumen | Sort-Object ID | Format-Table -AutoSize
