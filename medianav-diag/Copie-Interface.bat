@echo off
title Copie de l interface Media Nav
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0MediaNav-Diag.ps1" -Interface
pause
