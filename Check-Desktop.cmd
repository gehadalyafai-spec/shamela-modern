@echo off
setlocal
set "SHAMELA_CHECK_ONLY=1"
call "%~dp0Run-Desktop.cmd" %*
exit /b %errorlevel%
