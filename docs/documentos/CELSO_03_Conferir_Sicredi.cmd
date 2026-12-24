@echo off
rem SisCMJ - teste com o ambiente de TESTES do Sicredi, no notebook do Celso (B8a, 24/12/2026).
rem Nenhum boleto de verdade e feito. A chave colada aparece como *** e fica cifrada neste notebook.
title SisCMJ - teste com o Sicredi
echo.
echo  Preparando o teste (pode levar 1 minuto)...
echo.
dotnet run --project "C:\SistemaCMJ\testes\telas\TestesTelas.csproj" -c Release -- homologar-sicredi
echo.
echo  Terminou. Avise o Claude: "testei". O resultado ja esta na pasta do projeto.
echo.
pause
