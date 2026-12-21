@echo off
rem SisCMJ - prepara um computador de FORA da CMJ (NetBird, certificado e atalho). Rodar COMO ADMINISTRADOR.
rem Uso: preparar_computador_externo.cmd [-ChaveNetBird <chave>]
title SisCMJ - preparar computador de fora
net session >nul 2>&1
if errorlevel 1 (
  echo.
  echo  Rode como administrador: botao direito neste arquivo ^> Executar como administrador.
  echo.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0preparar_computador_externo.ps1" %*
echo.
echo Tire um print desta janela e mande para o Claude.
pause
