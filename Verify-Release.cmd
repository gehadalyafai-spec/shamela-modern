@echo off
setlocal DisableDelayedExpansion
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0Release-Integrity.ps1" -Mode Verify -Root "%CD%"
if errorlevel 1 (echo Package verification failed. Do not install or launch this package. & pause & exit /b 1)
pause
exit /b 0
