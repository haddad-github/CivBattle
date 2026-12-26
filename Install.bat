@echo off
setlocal
title CivBattle installer
set "SCRIPT=%~dp0install.ps1"
if exist "%SCRIPT%" if exist "%~dp0dist\" goto install

rem Opened from inside the ZIP, or downloaded alone: fetch the rest from GitHub.
echo Downloading CivBattle...
set "WORK=%TEMP%\CivBattle-%RANDOM%%RANDOM%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $ProgressPreference='SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol='Tls12'; $zip=$env:WORK+'\mod.zip'; New-Item -ItemType Directory $env:WORK | Out-Null; Invoke-WebRequest -UseBasicParsing 'https://github.com/haddad-github/CivBattle/archive/refs/heads/main.zip' -OutFile $zip; Expand-Archive $zip $env:WORK"
if errorlevel 1 (
  echo.
  echo The download failed. Check your internet connection and try again.
  if exist "%WORK%\" rmdir /s /q "%WORK%"
  pause
  exit /b 1
)
set "SCRIPT=%WORK%\CivBattle-main\install.ps1"

:install
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
if defined WORK rmdir /s /q "%WORK%"
echo.
pause
