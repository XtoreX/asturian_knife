# Asturian Knife - Remote launcher

$ErrorActionPreference = "Stop"

$repo = "https://github.com/XtoreX/asturian_knife/archive/refs/heads/main.zip"
$workDir = Join-Path $env:LOCALAPPDATA "Asturian_Knife"
$zipFile = Join-Path $env:TEMP "asturian_knife.zip"

Write-Host "Descargando Navaja Asturiana..." -ForegroundColor Cyan

Invoke-WebRequest -Uri $repo -OutFile $zipFile

if (Test-Path $workDir) {
    Remove-Item $workDir -Recurse -Force
}

Expand-Archive -Path $zipFile -DestinationPath $workDir -Force

Remove-Item $zipFile -Force

$repoDir = Get-ChildItem $workDir -Directory |
    Select-Object -First 1

if (-not $repoDir) {
    throw "No se ha podido localizar el repositorio descargado."
}

# TODO: Ajustar al entrypoint real de Navaja Asturiana
$entryPoint = Join-Path $repoDir.FullName "asturian_knife.ps1"

if (-not (Test-Path $entryPoint)) {
    throw "No se encuentra el punto de entrada: $entryPoint"
}

Write-Host "Iniciando Navaja Asturiana..." -ForegroundColor Green

& $entryPoint
