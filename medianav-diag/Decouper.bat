@echo off
title Decouper les fichiers trop lourds
if "%~1"=="" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Decouper.ps1"
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Decouper.ps1" -Fichiers "%~1"
)
pause
