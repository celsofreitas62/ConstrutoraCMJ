@echo off
rem SisCMJ - prepara um computador de usuario (rodar como administrador, uma vez)
cd /d "%~dp0"
powershell -NoProfile -Command "Get-ChildItem Cert:\LocalMachine\Root | Where-Object { $_.Subject -eq 'CN=SisCMJ' } | Remove-Item"
certutil -addstore -f Root SisCMJ_certificado.cer
powershell -NoProfile -Command "$s=(New-Object -ComObject WScript.Shell).CreateShortcut([Environment]::GetFolderPath('CommonDesktopDirectory')+'\SisCMJ.lnk'); $s.TargetPath='https://192.168.1.50:5443/'; $s.Save()"
echo Pronto: abra o atalho SisCMJ na area de trabalho.
pause
