@echo off
rem SistemaCMJ - abre a tela da maquina virtual do ensaio e liga (3d-C, 21/11/2026)
rem v1.1 (28/11/2026): o resultado (e o erro, se houver) fica em ligar_vm_hyperv.log nesta pasta.
rem Clique com o botao direito e escolha "Executar como administrador".
set VM=SisCMJ-Servidor-Ensaio
start "" "%windir%\System32\vmconnect.exe" localhost "%VM%"
timeout /t 4 /nobreak >nul
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0ligar_vm_hyperv.ps1"
echo.
pause
