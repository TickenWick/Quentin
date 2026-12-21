@echo off
title Test CarPlay Media Nav
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0MediaNav-Diag.ps1" -CarPlay
pause
