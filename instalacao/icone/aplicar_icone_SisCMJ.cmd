@echo off
rem SisCMJ - coloca o icone da CMJ no atalho SisCMJ da area de trabalho (v1.0, 20/12/2026)
rem Rodar como administrador, uma vez em cada computador, DEPOIS do preparar_computador_usuario.cmd.
rem Deixe o SisCMJ.ico na mesma pasta deste arquivo.
cd /d "%~dp0"
if not exist "SisCMJ.ico" (echo Falta o arquivo SisCMJ.ico nesta pasta. & pause & exit /b 1)
if not exist "%ProgramData%\SisCMJ" mkdir "%ProgramData%\SisCMJ"
copy /y "SisCMJ.ico" "%ProgramData%\SisCMJ\SisCMJ.ico" >nul
powershell -NoProfile -Command "$ico=Join-Path $env:ProgramData 'SisCMJ\SisCMJ.ico'; $sh=New-Object -ComObject WScript.Shell; $achou=0; foreach($d in @([Environment]::GetFolderPath('CommonDesktopDirectory'),[Environment]::GetFolderPath('Desktop'))){ Get-ChildItem -LiteralPath $d -Filter 'SisCMJ*.lnk' -ErrorAction SilentlyContinue | ForEach-Object { $s=$sh.CreateShortcut($_.FullName); $s.IconLocation=$ico+',0'; $s.Save(); $achou++; Write-Host ('Icone aplicado: '+$_.FullName) } }; if($achou -eq 0){ Write-Host 'Nenhum atalho SisCMJ encontrado. Rode antes o preparar_computador_usuario.cmd.' }"
ie4uinit.exe -show >nul 2>&1
echo Pronto. Se o icone antigo ainda aparecer, aperte F5 na area de trabalho.
pause
