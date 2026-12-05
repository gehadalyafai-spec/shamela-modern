@echo off
setlocal DisableDelayedExpansion
cd /d "%~dp0"
if not exist "shamela_modern.exe" (echo Run this installer from a built portable release folder. & pause & exit /b 1)
if not exist "flutter_windows.dll" (echo Incomplete portable release. & pause & exit /b 1)
if not exist "data\flutter_assets" (echo Incomplete portable release assets. & pause & exit /b 1)
if not defined LOCALAPPDATA (echo LOCALAPPDATA is not available. & pause & exit /b 1)
if not exist "release-version.txt" (echo Missing release version marker. & pause & exit /b 1)
findstr /L /X /C:"0.99.5" "release-version.txt" >nul
if errorlevel 1 (echo This installer does not match the release version. & pause & exit /b 1)
if not exist "Release-Integrity.ps1" (echo Missing package integrity verifier. & pause & exit /b 1)
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0Release-Integrity.ps1" -Mode Verify -Root "%CD%"
if errorlevel 1 (echo Package verification failed. Nothing installed. & pause & exit /b 1)
set "SHAMELA_INSTALL=%LOCALAPPDATA%\Programs\ShamelaStudio\0.99.5"
set "SHAMELA_INSTALL_ROOT=%~1"
if defined SHAMELA_INSTALL_ROOT if not exist "%SHAMELA_INSTALL_ROOT%\database\master.db" (echo Library folder not found. & pause & exit /b 1)
if exist "%SHAMELA_INSTALL%" (echo This version is already installed, or the folder exists. No files replaced. & pause & exit /b 1)
powershell -NoProfile -Command "$ErrorActionPreference='Stop'; $link=Join-Path ([Environment]::GetFolderPath('Programs')) 'Shamela Studio 0.99.5.lnk'; if(Test-Path -LiteralPath $link){throw 'Shortcut already exists; no shortcut replaced'}"
if errorlevel 1 (echo Installation stopped before copying any files. & pause & exit /b 1)
echo Install this release to "%SHAMELA_INSTALL%"?
choice /C YN /M "Install for this user"
if errorlevel 2 exit /b 0
if not errorlevel 1 exit /b 1
mkdir "%SHAMELA_INSTALL%"
if errorlevel 1 goto failed
xcopy "%~dp0*" "%SHAMELA_INSTALL%\" /E /I /Y /Q /H >nul
if errorlevel 1 goto failed
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0Release-Integrity.ps1" -Mode Verify -Root "%SHAMELA_INSTALL%"
if errorlevel 1 goto failed
powershell -NoProfile -Command "$ErrorActionPreference='Stop'; $link=Join-Path ([Environment]::GetFolderPath('Programs')) 'Shamela Studio 0.99.5.lnk'; if(Test-Path -LiteralPath $link){throw 'Shortcut already exists; no shortcut replaced'}; $shell=New-Object -ComObject WScript.Shell; $item=$shell.CreateShortcut($link); $item.TargetPath=Join-Path $env:SHAMELA_INSTALL 'Launch-Studio.cmd'; $item.WorkingDirectory=$env:SHAMELA_INSTALL; $item.IconLocation=(Join-Path $env:SHAMELA_INSTALL 'shamela_modern.exe')+',0'; if($env:SHAMELA_INSTALL_ROOT){$item.Arguments=([string][char]34)+$env:SHAMELA_INSTALL_ROOT+([string][char]34)}; $item.Save()"
if errorlevel 1 goto failed
echo Installed in "%SHAMELA_INSTALL%"
echo Open Shamela Studio 0.99.5 from Start Menu.
pause
exit /b 0
:failed
echo Install incomplete. No existing version was overwritten.
echo Check the folder "%SHAMELA_INSTALL%" and the terminal output.
pause
exit /b 1
