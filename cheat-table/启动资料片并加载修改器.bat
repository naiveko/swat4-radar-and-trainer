@echo off
setlocal
set "GAME_DIR=G:\SWAT 4\ContentExpansion\System"
set "GAME=%GAME_DIR%\Swat4X.exe"
set "CE=C:\Program Files (x86)\PORTABLE\Cheat Engine\cheatengine-x86_64-SSE4-AVX2.exe"
set "TABLE="
for %%F in ("%~dp0*.CT") do set "TABLE=%%~fF"
if not defined TABLE (
  echo [ERROR] No .CT table found next to this script.
  pause
  exit /b 1
)
if not exist "%CE%" (
  echo [ERROR] Cheat Engine not found: "%CE%"
  pause
  exit /b 1
)
if not exist "%GAME%" (
  echo [ERROR] Game not found: "%GAME%"
  pause
  exit /b 1
)
tasklist /FI "IMAGENAME eq Swat4X.exe" 2>nul | find /I "Swat4X.exe" >nul
if errorlevel 1 (
  echo Starting SWAT 4 - The Stetchkov Syndicate ...
  set "__COMPAT_LAYER=RunAsInvoker"
  start "" /D "%GAME_DIR%" "%GAME%"
  timeout /t 25 /nobreak >nul
)
echo In the main menu choose CAREER (not TRAINING) and start a mission first.
echo Loading Cheat Engine table: "%TABLE%"
start "" "%CE%" "%TABLE%"
endlocal
