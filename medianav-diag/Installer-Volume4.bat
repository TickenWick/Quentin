@echo off
title Volume 4 au demarrage
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0MediaNav-Diag.ps1" -VolumeFixe
pause
