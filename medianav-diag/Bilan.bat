@echo off
title Bilan CarPlay et GPS Media Nav
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0MediaNav-Diag.ps1" -Bilan
pause
