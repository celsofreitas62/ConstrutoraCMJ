@echo off
rem SisCMJ - libera o acesso de fora pelo NetBird neste servidor (rodar COMO ADMINISTRADOR).
rem Opcoes: configurar_netbird_servidor.cmd -SoConferir   (so mostra a situacao); -Sim (nao pergunta)
rem         configurar_netbird_servidor.cmd -Desfazer     (tira a liberacao do NetBird)
title SisCMJ - NetBird no servidor
net session >nul 2>&1
if errorlevel 1 (
  echo.
  echo  Rode como administrador: botao direito neste arquivo ^> Executar como administrador.
  echo.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0configurar_netbird_servidor.ps1" %*
echo.
echo Tire um print desta janela e mande para o Claude.
pause
