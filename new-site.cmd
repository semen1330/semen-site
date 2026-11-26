@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0new-site-core.ps1" %*
exit /b %ERRORLEVEL%
