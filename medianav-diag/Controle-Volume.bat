@echo off
title Controle du volume au demarrage
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0MediaNav-Diag.ps1" -Volume4
pause
