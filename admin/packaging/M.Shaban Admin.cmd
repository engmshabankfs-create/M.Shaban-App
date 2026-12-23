@echo off
title M.Shaban Admin
set "APPDIR=%~dp0"
set "PROFILE=%APPDIR%data\profile"
if not exist "%PROFILE%" mkdir "%PROFILE%" >nul 2>&1
set "EDGE=%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe"
if not exist "%EDGE%" set "EDGE=%ProgramFiles%\Microsoft\Edge\Application\msedge.exe"
set "CHROME=%ProgramFiles%\Google\Chrome\Application\chrome.exe"
if not exist "%CHROME%" set "CHROME=%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe"
set "BROWSER="
if exist "%EDGE%" set "BROWSER=%EDGE%"
if not defined BROWSER if exist "%CHROME%" set "BROWSER=%CHROME%"
set "URL=file:///%APPDIR:\=/%index.html"
if defined BROWSER (
  start "" "%BROWSER%" --app="%URL%" --user-data-dir="%PROFILE%" --no-first-run --no-default-browser-check
) else (
  start "" "%APPDIR%index.html"
)
exit /b
