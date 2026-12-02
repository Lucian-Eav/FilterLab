@echo off
setlocal EnableExtensions DisableDelayedExpansion
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0runtime_check.ps1" %*
set "checkExit=%errorlevel%"
if "%~1"=="" pause
exit /b %checkExit%
