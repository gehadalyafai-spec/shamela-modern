@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Audit-Index.ps1" %*
exit /b %errorlevel%
