@echo off
title Analyse LGU
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Analyse-LGU.ps1" "%~1"
pause
