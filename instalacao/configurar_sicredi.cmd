@echo off
rem SisCMJ - credenciais da API do Sicredi NESTE servidor (rodar COMO ADMINISTRADOR). B7b1, 23/12/2026.
rem O que for colado aparece como *** e fica cifrado pelo Windows em %ProgramData%\SisCMJ\sicredi.cofre.
rem Nao precisa reiniciar o sistema.
title SisCMJ - credenciais do Sicredi
net session >nul 2>&1
if errorlevel 1 (
  echo.
  echo  Rode como administrador: botao direito neste arquivo ^> Executar como administrador.
  echo.
  pause
  exit /b 1
)
set PASTA=C:\SisCMJ\programa
if not exist "%PASTA%\SistemaCMJ.Api.exe" (
  echo  O programa nao esta em %PASTA%. Rode no servidor do SisCMJ.
  pause
  exit /b 1
)
cd /d "%PASTA%"
SistemaCMJ.Api.exe credenciais-sicredi
echo.
pause
