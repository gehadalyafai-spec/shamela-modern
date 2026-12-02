@echo off
setlocal
set "SHAMELA_RELEASE=1"
set "SHAMELA_CHECK_ONLY="
call "%~dp0Run-Desktop.cmd" %*
exit /b %errorlevel%
