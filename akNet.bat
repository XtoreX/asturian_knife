@echo off
title Asturian Knife iNet Launcher
color 0B

powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; $ErrorActionPreference = 'Continue'; irm https://raw.githubusercontent.com/XtoreX/asturian_knife/main/launcher.ps1 | iex"

exit /b
