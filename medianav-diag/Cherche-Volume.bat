@echo off
title Recherche du volume Media Nav
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0MediaNav-Diag.ps1" -Volume
pause
