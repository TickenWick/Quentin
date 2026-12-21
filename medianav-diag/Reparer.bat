@echo off
title Reparation Media Nav
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0MediaNav-Diag.ps1" -Reparer
pause
