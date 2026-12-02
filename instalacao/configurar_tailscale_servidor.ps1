<#
  SisCMJ - libera o acesso de fora pelo Tailscale no servidor (rodar COMO ADMINISTRADOR)
  Autor: Celso de Freitas / Refatorado: Claude
  v1.0 (02/12/2026) - Criacao (acesso externo pelo Tailscale, modulo 1). Roda pelo
                      configurar_tailscale_servidor.cmd, depois do Tailscale instalado e
                      conectado neste servidor com a conta da CMJ.
  Faz, nesta ordem (pode rodar de novo; nao para o sistema):
    1) confere administrador, o Tailscale instalado e conectado;
    2) confere no Tailscale: nome da maquina = nome do Windows (o certificado HTTPS ja
       tem esse nome), expiracao da chave desativada, "Run unattended" e MagicDNS;
    3) rede do Tailscale como Privada (com rede Publica o instalador para nas
       atualizacoes, se a instalacao nao usou -AceitarRedePublica);
    4) acrescenta 100.64.0.0/10 (rede do Tailscale) as redes permitidas, na regra do
       Firewall do SisCMJ e no %ProgramData%\SisCMJ\instalacao.json (o atualizar.cmd
       repete os mesmos parametros, entao a liberacao continua nas versoes novas);
    5) confere /api/saude pelo IP do Tailscale e mostra o endereco para a Renata.
  Opcoes: -SoConferir  so mostra a situacao, nao muda nada.
          -Desfazer    tira a rede do Tailscale da regra e do instalacao.json.
  Registro: tailscale_servidor_<data>.log ao lado deste script.
#>
param(
    [switch]$SoConferir,
    [switch]$Desfazer
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$RedeTailscale = '100.64.0.0/10'
$Marca = (Get-Date).ToString('yyyyMMdd_HHmmss')
$Log = Join-Path $PSScriptRoot ('tailscale_servidor_' + $Marca + '.log')
$PastaConfig = Join-Path $env:ProgramData 'SisCMJ'
$ArqCfg = Join-Path $PastaConfig 'instalacao.json'
$Avisos = New-Object System.Collections.Generic.List[string]

function Passo([string]$Texto) { Write-Host ''; Write-Host ('=== ' + $Texto) -ForegroundColor Cyan }
function Ok([string]$Texto) { Write-Host ('  [OK] ' + $Texto) -ForegroundColor Green }
function Aviso([string]$Texto) { Write-Host ('  [ATENCAO] ' + $Texto) -ForegroundColor Yellow; $Avisos.Add($Texto) }

Start-Transcript -Path $Log | Out-Null
try {
    Passo '1/5 Conferencias'
    $Admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $Admin) { throw 'Rode como administrador (botao direito no configurar_tailscale_servidor.cmd > Executar como administrador).' }
    $Ts = Join-Path $env:ProgramFiles 'Tailscale\tailscale.exe'
    if (-not (Test-Path -LiteralPath $Ts)) { throw ('Tailscale nao encontrado em ' + $Ts + '. Instale (https://tailscale.com/download/windows) e entre com a conta da CMJ antes.') }
    $St = (& $Ts status --json) -join "`n" | ConvertFrom-Json
    if ($St.BackendState -ne 'Running') { throw ('Tailscale nao esta conectado (situacao: ' + $St.BackendState + '). Clique no icone do Tailscale > Log in / Connect e rode de novo.') }
    $IpTs = @($St.Self.TailscaleIPs | Where-Object { $_ -match '^\d+\.\d+\.\d+\.\d+$' })[0]
    $NomeDns = ([string]$St.Self.DNSName).TrimEnd('.')
    $NomeTs = ($NomeDns -split '\.')[0]
    Ok ('Tailscale conectado. IP ' + $IpTs + ' | nome ' + $NomeDns + ' | conta ' + $St.CurrentTailnet.Name)
    if (-not (Test-Path -LiteralPath $ArqCfg)) { throw ('Nao achei ' + $ArqCfg + ': o SisCMJ nao foi instalado neste computador pelo instalar_servico.cmd (v1.7 ou mais nova).') }
    $Cfg = Get-Content -LiteralPath $ArqCfg -Raw -Encoding UTF8 | ConvertFrom-Json
    $Porta = [int]$Cfg.Porta
    $NomeRegra = 'SisCMJ (' + $Cfg.NomeServico + ') HTTPS ' + $Porta
    $Regra = Get-NetFirewallRule -DisplayName $NomeRegra -ErrorAction SilentlyContinue
    if (-not $Regra) { throw ('Regra do Firewall "' + $NomeRegra + '" nao existe. Rode antes o instalar_servico.cmd.') }
    Ok ('SisCMJ instalado: servico ' + $Cfg.NomeServico + ', porta ' + $Porta + ', redes hoje: ' + $Cfg.RedesPermitidas)

    Passo '2/5 Ajustes do Tailscale (feitos no painel login.tailscale.com)'
    if ($NomeTs -ieq $env:COMPUTERNAME) { Ok ('Nome no Tailscale = nome do Windows (' + $env:COMPUTERNAME + '): o certificado HTTPS ja serve.') }
    else { Aviso ('Nome no Tailscale "' + $NomeTs + '" diferente do Windows "' + $env:COMPUTERNAME + '". No painel: Machines > ... > Edit machine name > ' + $env:COMPUTERNAME.ToLower() + ' (sem isso o navegador da Renata acusa certificado).') }
    if ($St.Self.PSObject.Properties['KeyExpiry'] -and $St.Self.KeyExpiry) { Aviso ('A chave deste servidor expira em ' + $St.Self.KeyExpiry + '. No painel: Machines > ... > Disable key expiry.') }
    else { Ok 'Expiracao da chave desativada.' }
    try {
        $Prefs = (& $Ts debug prefs) -join "`n" | ConvertFrom-Json
        if ($Prefs.ForceDaemon) { Ok 'Run unattended ligado (funciona sem ninguem logado no Windows).' }
        else { Aviso 'Run unattended desligado: icone do Tailscale > Settings (ou Preferences) > Run unattended.' }
    } catch { Aviso 'Nao consegui conferir o Run unattended: confira no icone do Tailscale > Settings > Run unattended.' }
    if ($St.CurrentTailnet.MagicDNSEnabled) { Ok ('MagicDNS ligado (' + $St.CurrentTailnet.MagicDNSSuffix + ').') }
    else { Aviso 'MagicDNS desligado: no painel, pagina DNS > Enable MagicDNS (sem ele a Renata nao acha o servidor pelo nome).' }

    Passo '3/5 Perfil da rede do Tailscale'
    $Perfis = @(Get-NetConnectionProfile -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceAlias -like 'Tailscale*' })
    if ($Perfis.Count -eq 0) { Aviso 'Nao achei o perfil de rede do Tailscale no Windows (confira depois em Configuracoes > Rede e Internet).' }
    foreach ($P in $Perfis) {
        if ($P.NetworkCategory -eq 'Public' -and -not $SoConferir -and -not $Desfazer) {
            Set-NetConnectionProfile -InterfaceIndex $P.InterfaceIndex -NetworkCategory Private
            Ok ('Rede ' + $P.InterfaceAlias + ' mudada de Publica para Privada.')
        } else { Ok ('Rede ' + $P.InterfaceAlias + ' = ' + $P.NetworkCategory) }
    }

    Passo '4/5 Firewall e instalacao.json'
    $Atuais = @(([string]$Cfg.RedesPermitidas) -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($Desfazer) { $Novas = @($Atuais | Where-Object { $_ -ne $RedeTailscale }) }
    elseif ($Atuais -contains $RedeTailscale) { $Novas = $Atuais }
    else { $Novas = $Atuais + $RedeTailscale }
    if (-not $Novas) { $Novas = @('LocalSubnet') }
    $NaRegra = @(($Regra | Get-NetFirewallAddressFilter).RemoteAddress)
    Write-Host ('  Regra hoje: ' + ($NaRegra -join ', ') + ' | perfis ' + $Regra.Profile)
    if ($SoConferir) {
        if ($Atuais -contains $RedeTailscale) { Ok 'Rede do Tailscale ja liberada.' } else { Aviso 'Rede do Tailscale ainda NAO liberada (rode sem -SoConferir).' }
    } elseif (($Novas -join ',') -eq ($Atuais -join ',') -and (@($NaRegra | Where-Object { $_ -like '100.64.0.0*' }).Count -gt 0 -or $Desfazer)) {
        Ok 'Nada a mudar: a regra e o instalacao.json ja estao assim.'
    } else {
        Set-NetFirewallRule -DisplayName $NomeRegra -RemoteAddress $Novas
        Copy-Item -LiteralPath $ArqCfg -Destination ($ArqCfg + '.antes_tailscale_' + $Marca)
        $Cfg.RedesPermitidas = ($Novas -join ',')
        [System.IO.File]::WriteAllText($ArqCfg, ($Cfg | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
        Ok ('Porta ' + $Porta + ' liberada so para: ' + ($Novas -join ', ') + '. Copia do json anterior: instalacao.json.antes_tailscale_' + $Marca)
    }

    Passo '5/5 Conferencia'
    if ($IpTs -and -not $Desfazer) {
        $Resp = & curl.exe -sk --max-time 15 ('https://' + $IpTs + ':' + $Porta + '/api/saude')
        if ($Resp -match '"situacao"\s*:\s*"ok"') { Ok ('/api/saude pelo IP do Tailscale: ok') }
        else { Aviso ('/api/saude pelo IP do Tailscale nao respondeu ok: ' + $Resp) }
    }
    Write-Host ''
    Write-Host ('Endereco da Renata (com o Tailscale ligado no computador dela): https://' + $env:COMPUTERNAME.ToLower() + ':' + $Porta + '/') -ForegroundColor Cyan
    Write-Host ('Teste do lado de fora: no seu notebook com o Tailscale ligado, abrir o endereco acima (e https://' + $IpTs + ':' + $Porta + '/api/saude, que avisa do certificado: normal pelo IP).')
    if ($Avisos.Count -gt 0) { Write-Host ''; Write-Host ('Pendencias: ' + $Avisos.Count + ' (veja [ATENCAO] acima).') -ForegroundColor Yellow }
    else { Write-Host ''; Write-Host 'Tudo certo.' -ForegroundColor Green }
} catch {
    Write-Host ''
    Write-Host ('ERRO: ' + $_.Exception.Message) -ForegroundColor Red
    $global:LASTEXITCODE = 1
} finally {
    Stop-Transcript | Out-Null
    Write-Host ('Registro: ' + $Log)
}
