@echo off
setlocal
cd /d "%~dp0"
where flutter >nul 2>&1 || (echo Flutter was not found in PATH. Open VS Code terminal and run flutter doctor. & pause & exit /b 1)
if not "%~1"=="" set "SHAMELA_ROOT=%~1"
if not defined SHAMELA_ROOT set "SHAMELA_ROOT=D:\shamela"
if not exist "%SHAMELA_ROOT%\database\master.db" (echo Shamela database not found. Supply the Shamela folder as the first argument. & pause & exit /b 1)
if not exist "desktop\windows\CMakeLists.txt" (
  call flutter create --platforms=windows --project-name shamela_modern desktop
  if errorlevel 1 goto failed
)
copy /Y "pubspec.yaml" "desktop\pubspec.yaml" >nul
if errorlevel 1 goto failed
copy /Y "lib\main.dart" "desktop\lib\main.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\workspace.dart" "desktop\lib\workspace.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\research_tools.dart" "desktop\lib\research_tools.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\advanced_search.dart" "desktop\lib\advanced_search.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\scanned_reader.dart" "desktop\lib\scanned_reader.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\manuscript.dart" "desktop\lib\manuscript.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\navigation_tools.dart" "desktop\lib\navigation_tools.dart" >nul
if errorlevel 1 goto failed
if not exist "desktop\bridge" mkdir "desktop\bridge"
copy /Y "bridge\PageReader.class" "desktop\bridge\PageReader.class" >nul
if errorlevel 1 goto failed
copy /Y "bridge\ResearchReader.class.gz.b64" "desktop\bridge\ResearchReader.class.gz.b64" >nul
if errorlevel 1 goto failed
copy /Y "bridge\ScopedReader.class.gz.b64" "desktop\bridge\ScopedReader.class.gz.b64" >nul
if errorlevel 1 goto failed
cd desktop
call flutter pub get
if errorlevel 1 goto failed
if "%SHAMELA_CHECK_ONLY%"=="1" goto checks
call flutter run -d windows "--dart-define=SHAMELA_ROOT=%SHAMELA_ROOT%"
if errorlevel 1 goto failed
exit /b 0
:checks
if not exist "test" mkdir "test"
copy /Y "..\checks\manuscript_test.dart" "test\manuscript_test.dart" >nul
if errorlevel 1 goto failed
call flutter analyze --no-fatal-infos --no-fatal-warnings lib test\manuscript_test.dart
if errorlevel 1 goto failed
call flutter test test\manuscript_test.dart
if errorlevel 1 goto failed
echo Source analysis and manuscript tests passed.
exit /b 0
:failed
echo Build or launch failed. Copy the terminal error and send it for diagnosis.
pause
exit /b 1
