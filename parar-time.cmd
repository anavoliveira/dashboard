@echo off
setlocal
set "GB="
for %%G in ("%ProgramFiles%\Git" "%LocalAppData%\Programs\Git" "%ProgramFiles(x86)%\Git") do if not defined GB if exist "%%~G\usr\bin\bash.exe" set "GB=%%~G"
if not defined GB for /f "delims=" %%G in ('where git 2^>nul') do if not defined GB if exist "%%~dpG..\usr\bin\bash.exe" set "GB=%%~dpG.."
if not defined GB (
  echo Nao achei o Git Bash neste computador.
  pause
  exit /b 1
)
cd /d "%~dp0ponte"
"%GB%\usr\bin\bash.exe" ./ponte-time.sh parar
