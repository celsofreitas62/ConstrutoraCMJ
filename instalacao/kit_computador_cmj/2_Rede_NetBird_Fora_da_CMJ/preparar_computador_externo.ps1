<#
  SisCMJ - prepara um computador de FORA da CMJ (casa da Renata, proprietarios) - COMO ADMINISTRADOR
  Autor: Celso de Freitas / Refatorado: Claude
  v1.0 (05/12/2026) - Criacao (acesso externo pelo NetBird, modulo 2). Roda pelo
                      preparar_computador_externo.cmd, na mesma pasta do SisCMJ_certificado.cer
                      (o da pasta instalacao do pacote, gerado pelo instalador).
  Faz (pode rodar de novo):
    1) confere o NetBird instalado; se for passada -ChaveNetBird e ele ainda nao estiver
       conectado, registra este computador com a chave (sem login de pessoa);
    2) confere o NetBird conectado (servico com inicio automatico);
    3) instala o certificado do SisCMJ (tira o antigo) - o navegador nao da aviso;
    4) cria o atalho "SisCMJ" na area de trabalho com o endereco de fora;
    5) confere /api/saude pelo endereco de fora (com o certificado conferido).
  Uso: preparar_computador_externo.cmd [-ChaveNetBird <chave>] [-Endereco servidor.netbird.cloud] [-Porta 5443]
  Registro: preparar_externo_<computador>_<data>.log ao lado deste script.
#>
param(
    [string]$ChaveNetBird = '',
    [string]$Endereco = 'servidor.netbird.cloud',
    [int]$Porta = 5443
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$Marca = (Get-Date).ToString('yyyyMMdd_HHmmss')
$Log = Join-Path $PSScriptRoot ('preparar_externo_' + $env:COMPUTERNAME + '_' + $Marca + '.log')
$Url = 'https://' + $Endereco + ':' + $Porta + '/'
function Passo([string]$Texto) { Write-Host ''; Write-Host ('=== ' + $Texto) -ForegroundColor Cyan }
function Ok([string]$Texto) { Write-Host ('  [OK] ' + $Texto) -ForegroundColor Green }

Start-Transcript -Path $Log | Out-Null
try {
    Passo '1/5 NetBird'
    $Admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $Admin) { throw 'Rode como administrador (botao direito no preparar_computador_externo.cmd > Executar como administrador).' }
    $Nb = Join-Path $env:ProgramFiles 'NetBird\netbird.exe'
    if (-not (Test-Path -LiteralPath $Nb)) { throw ('NetBird nao instalado. Baixe e instale: https://pkgs.netbird.io/windows/x64 e rode de novo.') }
    $Txt = (& $Nb status) -join "`n"
    $Conectado = $Txt -match 'Management:\s*Connected'
    if (-not $Conectado -and $ChaveNetBird) {
        Write-Host '  Registrando este computador com a chave...'
        & $Nb up --setup-key $ChaveNetBird | Out-Host
        Start-Sleep -Seconds 5
        $Txt = (& $Nb status) -join "`n"
        $Conectado = $Txt -match 'Management:\s*Connected'
    }
    if (-not $Conectado) { throw 'NetBird nao esta conectado. Rode com -ChaveNetBird <chave> (chave criada no painel) ou clique no icone do NetBird > Connect.' }
    $Ip = if ($Txt -match 'NetBird IP:\s*([\d\.]+)') { $Matches[1] } else { '?' }
    Ok ('NetBird conectado. IP ' + $Ip)

    Passo '2/5 Servico do NetBird'
    $Svc = Get-Service -Name 'Netbird' -ErrorAction SilentlyContinue
    if ($Svc -and $Svc.StartType -ne 'Automatic') { Set-Service -Name 'Netbird' -StartupType Automatic; Ok 'Servico do NetBird mudado para inicio automatico.' }
    elseif ($Svc) { Ok 'Servico do NetBird com inicio automatico (liga sozinho com o Windows).' }

    Passo '3/5 Certificado do SisCMJ'
    $Cer = Join-Path $PSScriptRoot 'SisCMJ_certificado.cer'
    if (-not (Test-Path -LiteralPath $Cer)) { throw ('Falta o SisCMJ_certificado.cer nesta pasta (copie o da pasta instalacao do pacote, no servidor).') }
    Get-ChildItem Cert:\LocalMachine\Root | Where-Object { $_.Subject -eq 'CN=SisCMJ' } | Remove-Item
    Import-Certificate -FilePath $Cer -CertStoreLocation Cert:\LocalMachine\Root | Out-Null
    $C = Get-ChildItem Cert:\LocalMachine\Root | Where-Object { $_.Subject -eq 'CN=SisCMJ' } | Select-Object -First 1
    Ok ('Certificado instalado (valido ate ' + $C.NotAfter.ToString('dd/MM/yyyy') + ').')

    Passo '4/5 Atalho'
    $Lnk = Join-Path ([Environment]::GetFolderPath('CommonDesktopDirectory')) 'SisCMJ.url'
    [System.IO.File]::WriteAllText($Lnk, ("[InternetShortcut]`r`nURL=" + $Url + "`r`n"), (New-Object System.Text.ASCIIEncoding))
    Ok ('Atalho SisCMJ na area de trabalho: ' + $Url)

    Passo '5/5 Conferencia'
    $Resp = (& curl.exe -s --max-time 20 ($Url + 'api/saude')) -join ''
    if ($Resp -match '"situacao"\s*:\s*"ok"') { Ok 'O SisCMJ respondeu pelo NetBird (certificado conferido).'; Write-Host ''; Write-Host 'Tudo certo: abra o atalho SisCMJ na area de trabalho.' -ForegroundColor Green }
    else { Write-Host ('  [ATENCAO] O SisCMJ nao respondeu ok em ' + $Url + 'api/saude : ' + $Resp) -ForegroundColor Yellow; Write-Host '  Mande o print para o Claude.' -ForegroundColor Yellow }
} catch {
    Write-Host ''
    Write-Host ('ERRO: ' + $_.Exception.Message) -ForegroundColor Red
    $global:LASTEXITCODE = 1
} finally {
    Stop-Transcript | Out-Null
    Write-Host ('Registro: ' + $Log)
}
