@echo off
title Retrait du volume 4 au demarrage
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0MediaNav-Diag.ps1" -SansVolumeFixe
pause
