@echo off
rem SisCMJ - ENSAIO da copia do backup na nuvem por periodo (P02f6b). Rodar COMO ADMINISTRADOR.
rem Usa so o banco de ensaio SISTEMACMJ e a pasta C:\SisCMJ_TesteBackup. Nao mexe no SISTEMACMJ_LOCAL.
title SisCMJ - ENSAIO backup na nuvem
net session >nul 2>&1
if errorlevel 1 (
  echo.
  echo  Rode como administrador: botao direito neste arquivo ^> Executar como administrador.
  echo.
  pause
  exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0testar_backup_nuvem.ps1"
echo.
echo Pronto. Pode fechar esta janela e avisar o Claude.
pause
