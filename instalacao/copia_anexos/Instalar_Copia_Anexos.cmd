@echo off
rem SisCMJ - liga a copia diaria dos anexos (rodar COMO ADMINISTRADOR, no servidor da CMJ)
title SisCMJ - copia diaria dos anexos
net session >nul 2>&1
if errorlevel 1 (
  echo.
  echo  Rode como administrador: botao direito neste arquivo ^> Executar como administrador.
  echo.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Instalar_Copia_Anexos.ps1"
echo.
echo Tire um print desta janela e mande para o Claude.
pause
