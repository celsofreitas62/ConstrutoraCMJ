@echo off
rem SisCMJ - icone da CMJ no atalho SisCMJ (v1.3). Rodar como administrador, uma vez, depois do
rem preparar_computador_usuario.cmd (ou _externo). Deixe nesta mesma pasta: SisCMJ.ico e aplicar_icone_SisCMJ.ps1.
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0aplicar_icone_SisCMJ.ps1"
ie4uinit.exe -show >nul 2>&1
echo Pronto. Se o icone antigo ainda aparecer, aperte F5 na area de trabalho.
pause
