@echo off
rem SisCMJ - remove a VM de ensaio do Hyper-V (v1.0). Rodar COMO ADMINISTRADOR.
title SisCMJ - remover VM de ensaio
net session >nul 2>&1
if errorlevel 1 (echo. & echo  Rode como administrador: botao direito neste arquivo ^> Executar como administrador. & echo. & pause & exit /b 1)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0remover_vm_hyperv.ps1"
echo.
echo Tire um print desta janela e mande para o Claude.
pause
