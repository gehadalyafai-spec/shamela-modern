@echo off
setlocal
set "SHAMELA_RELEASE="
set "SHAMELA_CHECK_ONLY="
set "SHAMELA_OPTIMIZED=1"
call "%~dp0Run-Desktop.cmd" %*
exit /b %errorlevel%
