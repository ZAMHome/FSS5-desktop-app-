@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Patch.ps1" -Mode Install
if errorlevel 1 echo Installation stopped. Check the message above.
pause

