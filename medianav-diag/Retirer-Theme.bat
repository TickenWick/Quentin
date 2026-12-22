@echo off
title Retour a l interface d origine
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0MediaNav-Diag.ps1" -SansTheme
pause
