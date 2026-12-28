@echo off
rem Os agentes e as skills moram em pastas visiveis (agentes e skills).
rem Aqui a .claude passa a apontar para elas, porque e la que o Claude Code procura.
setlocal
cd /d "%~dp0.."
if not exist ".claude" mkdir ".claude"
call :ligar agents agentes
call :ligar skills skills
exit /b 0

:ligar
if not exist "%~2" exit /b 0
if exist ".claude\novo-%~1" rmdir ".claude\novo-%~1"
mklink /J ".claude\novo-%~1" "%CD%\%~2" >nul 2>&1
if not exist ".claude\novo-%~1" goto :copiar
dir /AL /B ".claude" 2>nul | findstr /x /i "%~1" >nul && rmdir ".claude\%~1"
rem pasta comum, vinda de uma copia: guarda com outro nome, sem apagar
if exist ".claude\%~1" ren ".claude\%~1" "%~1-antiga-%RANDOM%"
ren ".claude\novo-%~1" "%~1"
exit /b 0

:copiar
rem o computador nao permite a ligacao: usa uma copia
robocopy "%~2" ".claude\%~1" /E >nul
exit /b 0
