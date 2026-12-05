@echo off
rem SistemaCMJ - sobe o sistema no notebook: https://localhost:5443 (fase 3b)
rem 05/12/2026 (P01b): "dotnet watch" no lugar de "dotnet run" (aprovado pelo Celso):
rem   o sistema se reinicia sozinho quando o codigo muda; o Claude testa sem pedir.
rem Para parar: feche esta janela ou aperte Ctrl+C.
title SistemaCMJ - servidor de desenvolvimento
cd /d "%~dp0SistemaCMJ.Api"
set DOTNET_WATCH_RESTART_ON_RUDE_EDIT=1
dotnet watch run --non-interactive
pause
