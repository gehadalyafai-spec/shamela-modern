@echo off
setlocal
cd /d "%~dp0"
where flutter >nul 2>&1 || (echo Flutter was not found in PATH. Open VS Code terminal and run flutter doctor. & pause & exit /b 1)
if not exist "D:\shamela\database\master.db" (echo Shamela database not found at D:\shamela & pause & exit /b 1)
if not exist "desktop\windows\CMakeLists.txt" (
  call flutter create --platforms=windows --project-name shamela_modern desktop
  if errorlevel 1 goto failed
)
copy /Y "pubspec.yaml" "desktop\pubspec.yaml" >nul
copy /Y "lib\main.dart" "desktop\lib\main.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\workspace.dart" "desktop\lib\workspace.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\research_tools.dart" "desktop\lib\research_tools.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\advanced_search.dart" "desktop\lib\advanced_search.dart" >nul
if errorlevel 1 goto failed
if not exist "desktop\bridge" mkdir "desktop\bridge"
copy /Y "bridge\PageReader.class" "desktop\bridge\PageReader.class" >nul
copy /Y "bridge\ResearchReader.class.gz.b64" "desktop\bridge\ResearchReader.class.gz.b64" >nul
if errorlevel 1 goto failed
copy /Y "bridge\ScopedReader.class.gz.b64" "desktop\bridge\ScopedReader.class.gz.b64" >nul
if errorlevel 1 goto failed
cd desktop
call flutter pub get
if errorlevel 1 goto failed
call flutter run -d windows
if errorlevel 1 goto failed
exit /b 0
:failed
echo Build or launch failed. Copy the terminal error and send it for diagnosis.
pause
exit /b 1
