<#
  SisCMJ - ENSAIO da copia do backup na nuvem por periodo (etapa P02f6b), no notebook do Celso.
  Autor: Celso de Freitas / Refatorado: Claude
  v1.0 (07/12/2026) - Criacao. Usa o banco de ensaio SISTEMACMJ (.\SQL2025), com os parametros de teste
                      ja gravados pelo Claude (BACKUP_PASTA = C:\SisCMJ_TesteBackup\D,
                      BACKUP_PASTA_EXTERNA = C:\SisCMJ_TesteBackup\Nuvem, BACKUP_NUVEM_MANTER = 2,
                      BACKUP_NUVEM_LOGS = S, BACKUP_NUVEM_SUBPASTA = AAAA_MM).
  O que faz: cria backups "velhos" de mentira na pasta da nuvem, roda o backup_servidor.ps1 nos modos
  COMPLETO e LOG e confere: copia na subpasta do mes, retencao contando todas as subpastas, logs velhos
  apagados, subpasta vazia apagada e pasta que nao e do sistema preservada.
  Resultado: C:\SistemaCMJ\testes\saida\backup_nuvem.txt (o Claude le).
#>
$ErrorActionPreference = 'Stop'
$Raiz   = 'C:\SisCMJ_TesteBackup'
$Nuvem  = Join-Path $Raiz 'Nuvem'
$Script = Join-Path (Split-Path $PSScriptRoot -Parent) 'backup_servidor.ps1'
$Saida  = 'C:\SistemaCMJ\testes\saida\backup_nuvem.txt'
$B = 'SISTEMACMJ'
$Linhas = New-Object System.Collections.Generic.List[string]
$Falhas = 0
function Conferir([string]$Nome, [bool]$Ok) { if (-not $Ok) { $script:Falhas++ }; $Linhas.Add($(if ($Ok) { 'PASSOU ' } else { 'FALHOU ' }) + $Nome) }

try {
    New-Item -ItemType Directory -Force -Path (Split-Path $Saida -Parent) | Out-Null
    if (Test-Path $Nuvem) { Remove-Item $Nuvem -Recurse -Force }
    foreach ($d in '2026_10', '2026_11', 'Outros') { New-Item -ItemType Directory -Force -Path (Join-Path $Nuvem $d) | Out-Null }
    $Mentira = @(
        "2026_10\${B}_COMPLETO_20261015_230000.bak", "2026_10\${B}_LOG_20261015_2300.trn",
        "2026_11\${B}_COMPLETO_20261120_230000.bak", "2026_11\${B}_LOG_20261120_2200.trn", "2026_11\${B}_LOG_20261121_0100.trn",
        "${B}_COMPLETO_20260901_230000.bak")
    foreach ($m in $Mentira) { Set-Content -LiteralPath (Join-Path $Nuvem $m) -Value 'teste' }
    $Mes = (Get-Date).ToString('yyyy_MM')

    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $Script -Modo COMPLETO -Banco $B
    $Linhas.Add('backup COMPLETO: codigo ' + $LASTEXITCODE)
    Start-Sleep -Seconds 61   # o log precisa de outro minuto no nome
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $Script -Modo LOG -Banco $B
    $Linhas.Add('backup LOG: codigo ' + $LASTEXITCODE)

    $Todos = @(Get-ChildItem -LiteralPath $Nuvem -Recurse -File | ForEach-Object { $_.FullName.Substring($Nuvem.Length + 1) })
    $Linhas.Add('Arquivos na nuvem depois:'); foreach ($a in $Todos) { $Linhas.Add('   ' + $a) }
    $CompNovo = @($Todos | Where-Object { $_ -like "$Mes\${B}_COMPLETO_*.bak" -and $_ -notlike '*20261120*' })
    $LogNovo  = @($Todos | Where-Object { $_ -like "$Mes\${B}_LOG_*.trn" -and $_ -notlike '*202611*' })
    Conferir "completo novo copiado na subpasta $Mes" ($CompNovo.Count -eq 1)
    Conferir 'log novo copiado na subpasta do mes (BACKUP_NUVEM_LOGS = S)' ($LogNovo.Count -ge 1)
    Conferir 'guarda 2 completos (o novo e o de 20/11)' (@($Todos | Where-Object { $_ -like '*_COMPLETO_*' }).Count -eq 2 -and ($Todos -contains "2026_11\${B}_COMPLETO_20261120_230000.bak"))
    Conferir 'completos de 15/10 (subpasta) e 01/09 (raiz, jeito antigo) apagados' (-not ($Todos -match '20261015_230000|20260901'))
    Conferir 'logs mais velhos que o completo de 20/11 apagados (15/10 e 20/11 22h)' (-not ($Todos -match 'LOG_20261015|LOG_20261120_2200'))
    Conferir 'log depois do completo de 20/11 preservado (21/11 01h)' ($Todos -contains "2026_11\${B}_LOG_20261121_0100.trn")
    Conferir 'subpasta 2026_10 vazia apagada' (-not (Test-Path (Join-Path $Nuvem '2026_10')))
    Conferir 'pasta Outros (nao e do sistema) preservada' (Test-Path (Join-Path $Nuvem 'Outros'))
    $Principal = @(Get-ChildItem -LiteralPath (Join-Path $Raiz 'D') -File -Filter "${B}_*")
    Conferir 'principal (BACKUP_PASTA) com o completo e o log' (@($Principal | Where-Object { $_.Name -like '*_COMPLETO_*' }).Count -ge 1 -and @($Principal | Where-Object { $_.Name -like '*_LOG_*' }).Count -ge 1)
    $Log = Join-Path $Raiz 'D\backup.log'
    if (Test-Path $Log) { $Linhas.Add('Final do backup.log:'); Get-Content $Log -Tail 8 | ForEach-Object { $Linhas.Add('   ' + $_) } }
}
catch { $Falhas++; $Linhas.Add('ERRO: ' + $_.Exception.Message) }
$Linhas.Add(''); $Linhas.Add($(if ($Falhas -eq 0) { 'RESULTADO: OK' } else { 'RESULTADO: ' + $Falhas + ' FALHA(S)' }))
$Linhas | Set-Content -LiteralPath $Saida -Encoding UTF8
$Linhas | ForEach-Object { Write-Host $_ }
