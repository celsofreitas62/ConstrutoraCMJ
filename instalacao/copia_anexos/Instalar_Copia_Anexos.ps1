<#
  SisCMJ - liga a copia diaria dos anexos no servidor (25/12/2026), sem versao nova do sistema
  Autor: Celso de Freitas / Refatorado: Claude
  O que faz: troca SO o script do backup (<pasta do SisCMJ>\scripts\backup_servidor.ps1) da v1.2 para a
             v1.3, guardando o antigo, e roda uma vez a tarefa do backup completo para conferir.
             Nao para o sistema, nao mexe no banco nem no programa. Se der erro, volta o script antigo.
  Rodar pelo Instalar_Copia_Anexos.cmd, como administrador, no servidor da CMJ.
#>
$ErrorActionPreference = 'Stop'
$Trocou = $false
try {
    $Cfg = [ordered]@{ NomeServico = 'SisCMJ'; PastaPrograma = 'C:\SisCMJ\programa'; Instancia = '.\SQL2025'; Banco = 'SISTEMACMJ' }
    $ArqCfg = Join-Path $env:ProgramData 'SisCMJ\instalacao.json'
    if (Test-Path -LiteralPath $ArqCfg) {
        $J = Get-Content -LiteralPath $ArqCfg -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($k in @($Cfg.Keys)) { if ($J.$k) { $Cfg[$k] = [string]$J.$k } }
    }
    $Novo  = Join-Path $PSScriptRoot 'backup_servidor.ps1'
    $Atual = Join-Path (Join-Path (Split-Path $Cfg.PastaPrograma -Parent) 'scripts') 'backup_servidor.ps1'
    $Tarefa = 'SisCMJ (' + $Cfg.NomeServico + ') - Backup completo'
    if (-not (Test-Path -LiteralPath $Novo))  { throw 'Falta o backup_servidor.ps1 nesta pasta. Copie a pasta inteira.' }
    if (-not (Test-Path -LiteralPath $Atual)) { throw ('Nao achei ' + $Atual + '. Este computador e o servidor da CMJ?') }
    [void](Get-ScheduledTask -TaskName $Tarefa)
    $TextoNovo = Get-Content -LiteralPath $Novo -Raw
    $TextoAtual = Get-Content -LiteralPath $Atual -Raw
    if ($TextoNovo -notmatch 'function Copiar-Anexos') { throw 'O backup_servidor.ps1 desta pasta nao e o novo.' }
    $Erros = $null
    [void][System.Management.Automation.Language.Parser]::ParseInput($TextoNovo, [ref]$null, [ref]$Erros)
    if ($Erros.Count) { throw 'O backup_servidor.ps1 chegou com defeito. Copie a pasta de novo.' }

    $Con = New-Object System.Data.SqlClient.SqlConnection('Server=' + $Cfg.Instancia + ';Database=' + $Cfg.Banco + ';Integrated Security=SSPI')
    $Con.Open(); $C = $Con.CreateCommand(); $C.CommandText = "SELECT SIS.fn_SIS_Parametro('BACKUP_PASTA')"
    $PastaBackup = [string]$C.ExecuteScalar(); $Con.Close()
    if (-not $PastaBackup) { throw 'O parametro BACKUP_PASTA esta vazio.' }
    $Registro = Join-Path $PastaBackup 'backup.log'

    if ((Get-ScheduledTask -TaskName $Tarefa).State -eq 'Running') { throw 'O backup completo esta rodando agora. Tente de novo em alguns minutos.' }
    if ($TextoAtual -match 'function Copiar-Anexos') { Write-Host '1/3 O script novo ja estava instalado.' }
    elseif ($TextoAtual -notmatch 'v1\.2 \(07/12/2026\)') { throw 'O script do servidor nao e o v1.2 esperado. Nada foi trocado.' }
    else {
        $Guardado = Join-Path (Split-Path $Atual -Parent) 'backup_servidor_v1.2.ps1'
        Copy-Item -LiteralPath $Atual -Destination $Guardado -Force
        Copy-Item -LiteralPath $Novo -Destination $Atual -Force
        $Trocou = $true
        Write-Host ('1/3 Script trocado. O antigo ficou em ' + $Guardado)
    }

    Write-Host '2/3 Fazendo um backup completo agora, com os anexos. Aguarde, pode levar alguns minutos...'
    $Desde = Get-Date
    Start-ScheduledTask -TaskName $Tarefa
    Start-Sleep -Seconds 3
    for ($i = 0; $i -lt 900 -and (Get-ScheduledTask -TaskName $Tarefa).State -ne 'Ready'; $i++) { Start-Sleep -Seconds 2 }
    $Estado = (Get-ScheduledTask -TaskName $Tarefa).State
    $Res = (Get-ScheduledTaskInfo -TaskName $Tarefa).LastTaskResult

    Write-Host '3/3 Registro do backup:'
    $Marca = $Desde.AddSeconds(-1).ToString('yyyy-MM-dd HH:mm:ss')
    $Linhas = @(Get-Content -LiteralPath $Registro -Encoding UTF8 -Tail 60 | Where-Object { $_ -match '^\d{4}-' -and $_.Substring(0, 19) -ge $Marca -and $_ -match '\[COMPLETO\]' })
    $Linhas | ForEach-Object { Write-Host ('   ' + $_) }
    if ($Estado -ne 'Ready') { throw 'O backup passou de 30 minutos e ainda esta rodando.' }
    if ($Res -ne 0) { throw ('O backup terminou com erro (codigo ' + $Res + ').') }
    if (-not ($Linhas -match 'Anexos: .* registrado')) { throw 'O registro nao mostra a copia dos anexos.' }
    Write-Host ''
    Write-Host 'RESULTADO: OK. Os anexos passam a ser copiados todo dia, junto com o backup das 23h.' -ForegroundColor Green
    exit 0
}
catch {
    Write-Host ''
    Write-Host ('RESULTADO: ERRO. ' + $_.Exception.Message) -ForegroundColor Red
    if ($Trocou) {
        Copy-Item -LiteralPath $Guardado -Destination $Atual -Force
        Write-Host 'O script antigo voltou: o backup das 23h continua como era antes.' -ForegroundColor Yellow
    }
    exit 1
}
