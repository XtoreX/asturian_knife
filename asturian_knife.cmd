@echo off
setlocal
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"

if not exist "%PS%" goto sin_powershell

"%PS%" -NoProfile -Command "if ($PSVersionTable.PSVersion -ge [version]'5.1') { exit 0 } else { exit 10 }"
if errorlevel 10 goto version_antigua
if errorlevel 1 goto error_powershell

rem El script tiene el mismo nombre que este fichero: renombre ambos a la vez para cambiar el nombre de la herramienta
if not exist "%~dpn0.ps1" goto sin_script

start "" "%PS%" -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dpn0.ps1"
exit /b 0

:sin_powershell
echo No se ha encontrado Windows PowerShell en este equipo.
goto fin

:version_antigua
echo Este equipo no cumple el requisito: se necesita Windows PowerShell 5.1 o superior.
goto fin

:error_powershell
echo No se ha podido comprobar la version de PowerShell.
echo Revise el mensaje anterior o las directivas de seguridad del equipo.
goto fin

:sin_script
echo Falta el script %~n0.ps1. Extraiga la carpeta completa antes de ejecutar.

:fin
echo.
pause
exit /b 1
