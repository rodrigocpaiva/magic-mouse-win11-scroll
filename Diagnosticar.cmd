@echo off
REM Abre o PowerShell como Administrador e executa o script.
powershell -NoProfile -Command "Start-Process powershell -Verb RunAs -ArgumentList '-NoProfile -ExecutionPolicy Bypass -NoExit -File \"%~dp0scripts\Test-MagicMouseScroll.ps1\"'"
