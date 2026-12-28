@echo off
rem Liga a ponte da Bancada escondida. Pode colocar um atalho deste arquivo na pasta Inicializar do Windows.
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0ponte.ps1"
