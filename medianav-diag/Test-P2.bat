@echo off
title Test du systeme de secours Media Nav
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0MediaNav-Diag.ps1" -TestP2
pause
