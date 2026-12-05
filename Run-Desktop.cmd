@echo off
setlocal
cd /d "%~dp0"
where flutter >nul 2>&1 || (echo Flutter was not found in PATH. Open VS Code terminal and run flutter doctor. & pause & exit /b 1)
if not "%~1"=="" set "SHAMELA_ROOT=%~1"
rem Check the target before copying files or running Flutter. Never kill a running reader.
if "%SHAMELA_OPTIMIZED%"=="1" goto optimized_preflight
if "%SHAMELA_RELEASE%"=="1" (
  powershell -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0Check-BuildLock.ps1" -Root "%~dp0." -Configuration Release
  if errorlevel 1 goto locked
) else if not "%SHAMELA_CHECK_ONLY%"=="1" (
  powershell -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0Check-BuildLock.ps1" -Root "%~dp0." -Configuration Debug
  if errorlevel 1 goto locked
)
goto preflight_done
:optimized_preflight
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0Check-BuildLock.ps1" -Root "%~dp0." -Configuration Release
if errorlevel 1 goto locked
:preflight_done
if defined SHAMELA_ROOT if not exist "%SHAMELA_ROOT%\database\master.db" echo Shamela database not found. Select a folder in the app.
if not exist "desktop\windows\CMakeLists.txt" (
  call flutter create --platforms=windows --project-name shamela_modern desktop
  if errorlevel 1 goto failed
)
copy /Y "branding\app_icon.ico" "desktop\windows\runner\resources\app_icon.ico" >nul
if errorlevel 1 goto failed
copy /Y "pubspec.yaml" "desktop\pubspec.yaml" >nul
if errorlevel 1 goto failed
copy /Y "lib\main.dart" "desktop\lib\main.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\release_workspace.dart" "desktop\lib\release_workspace.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\studio_ai_connect.dart" "desktop\lib\studio_ai_connect.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\studio_ai.dart" "desktop\lib\studio_ai.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\integrity_review.dart" "desktop\lib\integrity_review.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\evidence_board.dart" "desktop\lib\evidence_board.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\science_workspace.dart" "desktop\lib\science_workspace.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\workspace.dart" "desktop\lib\workspace.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\research_tools.dart" "desktop\lib\research_tools.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\research_center.dart" "desktop\lib\research_center.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\advanced_search.dart" "desktop\lib\advanced_search.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\scanned_reader.dart" "desktop\lib\scanned_reader.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\manuscript.dart" "desktop\lib\manuscript.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\navigation_tools.dart" "desktop\lib\navigation_tools.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\science_hub.dart" "desktop\lib\science_hub.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\reader_enhancements.dart" "desktop\lib\reader_enhancements.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\continuous_reader.dart" "desktop\lib\continuous_reader.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\scientific_indexes.dart" "desktop\lib\scientific_indexes.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\integrity_audit.dart" "desktop\lib\integrity_audit.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\studio_design.dart" "desktop\lib\studio_design.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\library_atlas.dart" "desktop\lib\library_atlas.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\page_marks.dart" "desktop\lib\page_marks.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\personal_collections.dart" "desktop\lib\personal_collections.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\reading_sessions.dart" "desktop\lib\reading_sessions.dart" >nul
if errorlevel 1 goto failed
copy /Y "lib\reading_programs.dart" "desktop\lib\reading_programs.dart" >nul
if errorlevel 1 goto failed
if not exist "desktop\assets\fonts" mkdir "desktop\assets\fonts"
if errorlevel 1 goto failed
copy /Y "assets\fonts\*" "desktop\assets\fonts\" >nul
if errorlevel 1 goto failed
if not exist "desktop\bridge" mkdir "desktop\bridge"
copy /Y "bridge\PageReader.class.gz.b64" "desktop\bridge\PageReader.class.gz.b64" >nul
if errorlevel 1 goto failed
copy /Y "bridge\LivePageReader.class.gz.b64" "desktop\bridge\LivePageReader.class.gz.b64" >nul
if errorlevel 1 goto failed
copy /Y "bridge\ResearchReader.class.gz.b64" "desktop\bridge\ResearchReader.class.gz.b64" >nul
if errorlevel 1 goto failed
copy /Y "bridge\FieldSearchReader.class.gz.b64" "desktop\bridge\FieldSearchReader.class.gz.b64" >nul
if errorlevel 1 goto failed
copy /Y "bridge\CursorReader.class.gz.b64" "desktop\bridge\CursorReader.class.gz.b64" >nul
if errorlevel 1 goto failed
copy /Y "bridge\CursorSession.class.gz.b64" "desktop\bridge\CursorSession.class.gz.b64" >nul
if errorlevel 1 goto failed
copy /Y "bridge\AliasScopedReader.class.gz.b64" "desktop\bridge\AliasScopedReader.class.gz.b64" >nul
if errorlevel 1 goto failed
copy /Y "bridge\ScopedReader.class.gz.b64" "desktop\bridge\ScopedReader.class.gz.b64" >nul
if errorlevel 1 goto failed
copy /Y "bridge\IndexProbe.class.gz.b64" "desktop\bridge\IndexProbe.class.gz.b64" >nul
if errorlevel 1 goto failed
copy /Y "bridge\ScienceReader.class.gz.b64" "desktop\bridge\ScienceReader.class.gz.b64" >nul
if errorlevel 1 goto failed
rem Synchronize the project's own analyzer configuration and tests.
copy /Y "checks\analysis_options.yaml" "desktop\analysis_options.yaml" >nul
if errorlevel 1 goto failed
if not exist "desktop\test" mkdir "desktop\test"
rem Archive only the recognized, obsolete Flutter counter sample, not custom tests.
if exist "desktop\test\widget_test.dart" (
  findstr /L /C:"Counter increments smoke test" "desktop\test\widget_test.dart" >nul
  if not errorlevel 1 (
    findstr /L /C:"MyApp()" "desktop\test\widget_test.dart" >nul
    if not errorlevel 1 (
      if not exist "desktop\test\widget_test.dart.bak" (
        move "desktop\test\widget_test.dart" "desktop\test\widget_test.dart.bak" >nul
      ) else (
        echo An old widget_test.dart backup exists. Please move the obsolete counter test out of the test folder.
        goto failed
      )
      if errorlevel 1 goto failed
    )
  )
)
copy /Y "checks\manuscript_test.dart" "desktop\test\manuscript_test.dart" >nul
if errorlevel 1 goto failed
cd desktop
call flutter pub get
if errorlevel 1 goto failed
rem MSVC PDB writes can collide in native Flutter plugins (C1041).
rem Scope compiler options to this script and its child processes via setlocal.
set "_CL_=%_CL_% /FS"
rem Optional diagnostic mode for persistent native parallel-build contention.
if "%SHAMELA_SERIAL_BUILD%"=="1" set "CMAKE_BUILD_PARALLEL_LEVEL=1"
if "%SHAMELA_RELEASE%"=="1" goto release
if "%SHAMELA_CHECK_ONLY%"=="1" goto checks
if "%SHAMELA_OPTIMIZED%"=="1" (
  call flutter run -d windows --release
) else (
  call flutter run -d windows
)
if errorlevel 1 goto failed
exit /b 0
:checks
call flutter analyze --no-fatal-infos
if errorlevel 1 goto failed
call flutter test
if errorlevel 1 goto failed
echo Source analysis and manuscript tests passed.
exit /b 0
:release
call flutter analyze --no-fatal-infos
if errorlevel 1 goto failed
call flutter test
if errorlevel 1 goto failed
call flutter build windows --release
if errorlevel 1 goto failed
set "SHAMELA_BUILD_DIR=build\windows\x64\runner\Release"
if not exist "%SHAMELA_BUILD_DIR%\shamela_modern.exe" set "SHAMELA_BUILD_DIR=build\windows\runner\Release"
if not exist "%SHAMELA_BUILD_DIR%\shamela_modern.exe" goto failed
if not exist "%SHAMELA_BUILD_DIR%\flutter_windows.dll" goto failed
if not exist "%SHAMELA_BUILD_DIR%\data\flutter_assets" goto failed
set "SHAMELA_DIST=%~dp0dist\Shamela-Studio-0.99.9-%RANDOM%-%RANDOM%"
if exist "%SHAMELA_DIST%" goto failed
mkdir "%SHAMELA_DIST%"
if errorlevel 1 goto failed
xcopy "%SHAMELA_BUILD_DIR%\*" "%SHAMELA_DIST%\" /E /I /Y /Q /H >nul
if errorlevel 1 goto failed
copy /Y "%~dp0Launch-Studio.cmd" "%SHAMELA_DIST%\Launch-Studio.cmd" >nul
if errorlevel 1 goto failed
copy /Y "%~dp0PORTABLE-README.txt" "%SHAMELA_DIST%\PORTABLE-README.txt" >nul
if errorlevel 1 goto failed
copy /Y "%~dp0USER-GUIDE.ar.md" "%SHAMELA_DIST%\USER-GUIDE.ar.md" >nul
if errorlevel 1 goto failed
copy /Y "%~dp0Install-Studio.cmd" "%SHAMELA_DIST%\Install-Studio.cmd" >nul
if errorlevel 1 goto failed
copy /Y "%~dp0Release-Integrity.ps1" "%SHAMELA_DIST%\Release-Integrity.ps1" >nul
if errorlevel 1 goto failed
copy /Y "%~dp0Verify-Release.cmd" "%SHAMELA_DIST%\Verify-Release.cmd" >nul
if errorlevel 1 goto failed
> "%SHAMELA_DIST%\release-version.txt" echo 0.99.9
if errorlevel 1 goto failed
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0Release-Integrity.ps1" -Mode Create -Root "%SHAMELA_DIST%"
if errorlevel 1 goto failed
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0Release-Integrity.ps1" -Mode Verify -Root "%SHAMELA_DIST%"
if errorlevel 1 goto failed
echo Portable release built in "%SHAMELA_DIST%"
echo Keep all DLLs and the data folder next to the EXE. Original books are not included.
exit /b 0
:locked
echo Build preflight failed. Save your work and close the indicated application before retrying.
pause
exit /b 1
:failed
echo Build or launch failed. Copy the terminal error and send it for diagnosis.
pause
exit /b 1
