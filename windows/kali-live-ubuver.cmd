@echo off
rem Lanzador Windows para kali live ubuver (delega en el .ps1 de esta carpeta)
setlocal
powershell -ExecutionPolicy Bypass -File "%~dp0kali-live-ubuver.ps1" %*
exit /b %ERRORLEVEL%
