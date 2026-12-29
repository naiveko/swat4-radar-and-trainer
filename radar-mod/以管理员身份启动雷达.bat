@echo off
setlocal
set "RADAR_EXE=%~dp0Swat4Radar.exe"
if exist "%RADAR_EXE%" goto run
set "RADAR_EXE=%~dp0bin\Swat4Radar.exe"
if exist "%RADAR_EXE%" goto run
echo Swat4Radar.exe not found.
pause
exit /b 1
:run
powershell -NoProfile -Command "Start-Process -FilePath '%RADAR_EXE%' -Verb RunAs"
