@echo off
setlocal
cd /d "%~dp0"
if not "%~1"=="" set "SHAMELA_ROOT=%~1"
if defined SHAMELA_ROOT if not exist "%SHAMELA_ROOT%\database\master.db" (
  echo Shamela database not found at the specified path.
  pause
  exit /b 1
)
if not exist "shamela_modern.exe" (
  echo Keep this launcher next to the built executable and data folder.
  pause
  exit /b 1
)
if not exist "flutter_windows.dll" (echo Missing Flutter runtime DLL. & pause & exit /b 1)
if not exist "data\flutter_assets" (echo Missing Flutter assets directory. & pause & exit /b 1)
start "" "%~dp0shamela_modern.exe"
if errorlevel 1 (echo Windows could not start the application. & pause & exit /b 1)
exit /b 0
