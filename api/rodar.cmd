@echo off
rem SistemaCMJ - sobe o sistema no notebook: https://localhost:5443 (fase 3b)
rem 05/12/2026 (P01b): "dotnet watch" no lugar de "dotnet run" (aprovado pelo Celso):
rem   o sistema se reinicia sozinho quando o codigo muda; o Claude testa sem pedir.
rem 05/12/2026 (P02d): --no-hot-reload (o recarregamento a quente do .NET 10 caiu com
rem   erro interno "HotReloadMSBuildWorkspace" ao entrar arquivo novo); a mudanca de
rem   codigo faz um reinicio completo. Se o watch cair, a janela sobe de novo em 5 s.
rem Para parar: feche esta janela.
title SistemaCMJ - servidor de desenvolvimento
cd /d "%~dp0SistemaCMJ.Api"
:inicio
dotnet watch --no-hot-reload --non-interactive run
echo.
echo O sistema parou. Subindo de novo em 5 segundos (para parar de vez, feche esta janela)...
timeout /t 5 /nobreak >nul
goto inicio
