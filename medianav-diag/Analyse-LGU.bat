@echo off
title Analyse LGU
if not exist "%~dp0Analyse-LGU.ps1" (
  echo ERREUR : Analyse-LGU.ps1 manque. Extraire tout le ZIP, puis relancer.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Analyse-LGU.ps1" "%~1"
pause
