@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Patch.ps1" -Mode Restore
if errorlevel 1 echo Restore stopped. Check the message above.
pause

