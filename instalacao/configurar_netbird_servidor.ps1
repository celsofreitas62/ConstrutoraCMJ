<#
  SisCMJ - libera o acesso de fora pelo NetBird no servidor (rodar COMO ADMINISTRADOR)
  Autor: Celso de Freitas / Refatorado: Claude
  v1.2 (05/12/2026) - Correcao: lista com um item so virava texto e gravava
                      "LocalSubnet100.64.0.0/10" (o Firewall recusou); agora separa certo e
                      conserta o instalacao.json gravado assim.
  v1.1 (05/12/2026) - Antes de refazer o certificado, confere que o pacote desta pasta e da
                      mesma versao do programa instalado (o instalador copia o programa do
                      pacote: na pasta da 2.8 ele voltaria o programa com o banco na 2.9).
  v1.0 (02/12/2026) - Criacao (acesso externo pelo NetBird, modulo 1). Roda pelo
                      configurar_netbird_servidor.cmd, depois do NetBird instalado e o servidor
                      registrado com a chave de instalacao (setup key) da conta da CMJ.
  Faz, nesta ordem (pode rodar de novo):
    1) confere administrador, o NetBird instalado, o servico ligado e conectado;
    2) rede do NetBird como Privada;
    3) acrescenta 100.64.0.0/10 (rede do NetBird) as redes permitidas e o nome do servidor
       no NetBird (ex.: servidor.netbird.cloud) aos nomes extras, na regra do Firewall e no
       %ProgramData%\SisCMJ\instalacao.json (o atualizar.cmd repete os mesmos parametros);
    4) se o certificado HTTPS ainda nao tem esse nome: roda o instalar_servico.ps1 desta pasta
       com os parametros do instalacao.json (sem backup agora). O SISTEMA FICA FORA DO AR
       1 a 2 minutos e o certificado muda (rodar de novo o preparar_computador_usuario.cmd
       nos computadores que ja tinham o atalho);
    5) confere /api/saude pelo nome do NetBird e mostra o endereco para a Renata.
  Opcoes: -SoConferir  so mostra a situacao, nao muda nada.
          -Sim         nao pergunta antes de refazer o certificado.
          -Desfazer    tira a rede e o nome do NetBird da regra e do instalacao.json
                       (o certificado continua valendo; o nome a mais nao atrapalha).
  Registro: netbird_servidor_<data>.log ao lado deste script.
#>
param(
    [switch]$SoConferir,
    [switch]$Sim,
    [switch]$Desfazer
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$RedeNetBird = '100.64.0.0/10'
$Marca = (Get-Date).ToString('yyyyMMdd_HHmmss')
$Log = Join-Path $PSScriptRoot ('netbird_servidor_' + $Marca + '.log')
$PastaConfig = Join-Path $env:ProgramData 'SisCMJ'
$ArqCfg = Join-Path $PastaConfig 'instalacao.json'
$Avisos = New-Object System.Collections.Generic.List[string]

function Passo([string]$Texto) { Write-Host ''; Write-Host ('=== ' + $Texto) -ForegroundColor Cyan }
function Ok([string]$Texto) { Write-Host ('  [OK] ' + $Texto) -ForegroundColor Green }
function Aviso([string]$Texto) { Write-Host ('  [ATENCAO] ' + $Texto) -ForegroundColor Yellow; $Avisos.Add($Texto) }
# Separa por virgula e conserta "LocalSubnet100.64.0.0/10" (gravado assim pela v1.1)
function Lista([string]$Texto) {
    $Itens = New-Object System.Collections.Generic.List[string]
    foreach ($T in (([string]$Texto) -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })) {
        if ($T -match '^(LocalSubnet|Internet|Intranet|DNS|DHCP|WINS|DefaultGateway)(\d.+)$') { $Itens.Add($Matches[1]); $Itens.Add($Matches[2]) } else { $Itens.Add($T) }
    }
    $Itens.ToArray()
}
function Gravar-Cfg($Cfg) {
    Copy-Item -LiteralPath $ArqCfg -Destination ($ArqCfg + '.antes_netbird_' + $Marca) -ErrorAction SilentlyContinue
    [System.IO.File]::WriteAllText($ArqCfg, ($Cfg | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
}

Start-Transcript -Path $Log | Out-Null
try {
    Passo '1/5 Conferencias'
    $Admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $Admin) { throw 'Rode como administrador (botao direito no configurar_netbird_servidor.cmd > Executar como administrador).' }
    $Nb = Join-Path $env:ProgramFiles 'NetBird\netbird.exe'
    if (-not (Test-Path -LiteralPath $Nb)) { throw ('NetBird nao encontrado em ' + $Nb + '. Instale (https://pkgs.netbird.io/windows/x64) e registre com a chave de instalacao antes.') }
    $Svc = Get-Service -Name 'Netbird' -ErrorAction SilentlyContinue
    if (-not $Svc) { throw 'Servico do NetBird nao existe. Reinstale o NetBird.' }
    if ($Svc.Status -ne 'Running') { throw 'Servico do NetBird parado: services.msc > Netbird > Iniciar, e rode de novo.' }
    if ($Svc.StartType -ne 'Automatic') { Aviso ('Servico do NetBird com inicio ' + $Svc.StartType + ': deixe Automatico em services.msc.') } else { Ok 'Servico do NetBird ligado, inicio automatico (funciona sem ninguem logado).' }
    $Ip = ''; $Fqdn = ''; $Conectado = $false
    try {
        $St = (& $Nb status --json) -join "`n" | ConvertFrom-Json
        $Ip = ([string]$St.netbirdIp -split '/')[0]; $Fqdn = ([string]$St.fqdn).TrimEnd('.'); $Conectado = [bool]$St.management.connected
    } catch {
        $Txt = (& $Nb status) -join "`n"
        if ($Txt -match 'NetBird IP:\s*([\d\.]+)') { $Ip = $Matches[1] }
        if ($Txt -match 'FQDN:\s*(\S+)') { $Fqdn = $Matches[1].TrimEnd('.') }
        $Conectado = $Txt -match 'Management:\s*Connected'
    }
    if (-not $Conectado -or -not $Ip -or -not $Fqdn) { throw ('NetBird nao esta conectado (IP "' + $Ip + '", nome "' + $Fqdn + '"). Rode: netbird up --setup-key <chave> numa janela como administrador.') }
    Ok ('NetBird conectado. IP ' + $Ip + ' | nome ' + $Fqdn)
    if (-not $Fqdn.ToLower().StartsWith($env:COMPUTERNAME.ToLower() + '.')) { Aviso ('Nome no NetBird "' + $Fqdn + '" nao comeca com o nome do Windows (' + $env:COMPUTERNAME + '). Se quiser, troque no painel (Peers > servidor > nome) e rode de novo; funciona assim mesmo.') }
    if (-not (Test-Path -LiteralPath $ArqCfg)) { throw ('Nao achei ' + $ArqCfg + ': o SisCMJ nao foi instalado neste computador pelo instalar_servico.cmd (v1.7 ou mais nova).') }
    $Cfg = Get-Content -LiteralPath $ArqCfg -Raw -Encoding UTF8 | ConvertFrom-Json
    $Porta = [int]$Cfg.Porta
    $NomeRegra = 'SisCMJ (' + $Cfg.NomeServico + ') HTTPS ' + $Porta
    $Regra = Get-NetFirewallRule -DisplayName $NomeRegra -ErrorAction SilentlyContinue
    if (-not $Regra) { throw ('Regra do Firewall "' + $NomeRegra + '" nao existe. Rode antes o instalar_servico.cmd.') }
    Ok ('SisCMJ instalado: servico ' + $Cfg.NomeServico + ', porta ' + $Porta + ', redes ' + $Cfg.RedesPermitidas + ', nomes extras "' + $Cfg.NomesExtras + '"')

    Passo '2/5 Perfil da rede do NetBird'
    $IfNb = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -eq $Ip } | Select-Object -First 1
    $Perfil = if ($IfNb) { Get-NetConnectionProfile -InterfaceIndex $IfNb.InterfaceIndex -ErrorAction SilentlyContinue } else { $null }
    if (-not $Perfil) { Ok 'A rede do NetBird nao tem perfil no Windows (normal: a regra do firewall vale assim mesmo).' }
    elseif ($Perfil.NetworkCategory -eq 'Public' -and -not $SoConferir -and -not $Desfazer) {
        Set-NetConnectionProfile -InterfaceIndex $Perfil.InterfaceIndex -NetworkCategory Private
        Ok ('Rede ' + $Perfil.InterfaceAlias + ' mudada de Publica para Privada.')
    } else { Ok ('Rede ' + $Perfil.InterfaceAlias + ' = ' + $Perfil.NetworkCategory) }

    Passo '3/5 Firewall e instalacao.json'
    $Redes = @(Lista $Cfg.RedesPermitidas); $Nomes = @(Lista $Cfg.NomesExtras)
    $Redes = @($Redes | Select-Object -Unique); $Nomes = @($Nomes | Select-Object -Unique)
    if ($Desfazer) {
        $RedesN = @($Redes | Where-Object { $_ -ne $RedeNetBird }); if (-not $RedesN) { $RedesN = @('LocalSubnet') }
        $NomesN = @($Nomes | Where-Object { $_ -ne $Fqdn })
    } else {
        $RedesN = @($Redes + $(if ($Redes -contains $RedeNetBird) { @() } else { @($RedeNetBird) }))
        $NomesN = @($Nomes + $(if ($Nomes -contains $Fqdn) { @() } else { @($Fqdn) }))
    }
    $MudaJson = (($RedesN -join ',') -ne [string]$Cfg.RedesPermitidas) -or (($NomesN -join ',') -ne [string]$Cfg.NomesExtras)
    $NaRegra = @(($Regra | Get-NetFirewallAddressFilter).RemoteAddress)
    $RegraTem = @($NaRegra | Where-Object { $_ -like '100.64.0.0*' }).Count -gt 0
    if ($SoConferir) {
        if ($RegraTem) { Ok ('Regra do firewall libera a rede do NetBird: ' + ($NaRegra -join ', ')) } else { Aviso 'Rede do NetBird ainda NAO liberada no firewall (rode sem -SoConferir).' }
        if ($Nomes -contains $Fqdn) { Ok ('instalacao.json ja tem ' + $Fqdn) } else { Aviso ('instalacao.json ainda nao tem ' + $Fqdn) }
    } else {
        if ($MudaJson) { $Cfg.RedesPermitidas = ($RedesN -join ','); $Cfg.NomesExtras = ($NomesN -join ','); Gravar-Cfg $Cfg; Ok ('instalacao.json: redes ' + $Cfg.RedesPermitidas + ' | nomes extras ' + $Cfg.NomesExtras + ' (copia anterior: instalacao.json.antes_netbird_' + $Marca + ')') }
        else { Ok 'instalacao.json ja esta certo.' }
        if ($RegraTem -eq $Desfazer -or $MudaJson) { Set-NetFirewallRule -DisplayName $NomeRegra -RemoteAddress $RedesN; Ok ('Porta ' + $Porta + ' liberada so para: ' + ($RedesN -join ', ')) }
        else { Ok ('Regra do firewall ja esta certa: ' + ($NaRegra -join ', ')) }
    }

    Passo '4/5 Certificado HTTPS'
    $Cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Subject -eq 'CN=SisCMJ' -and $_.NotAfter -gt (Get-Date).AddDays(30) } | Sort-Object NotAfter -Descending | Select-Object -First 1
    $San = if ($Cert) { [string](($Cert.Extensions | Where-Object { $_.Oid.Value -eq '2.5.29.17' }) | ForEach-Object { $_.Format($false) }) } else { '' }
    $CertTem = $San -match ('(=|\s)' + [regex]::Escape($Fqdn) + '(,|$)')
    if ($Desfazer -or $CertTem) { Ok ('Certificado ' + $(if ($CertTem) { 'ja tem ' + $Fqdn } else { 'mantido' }) + ' (valido ate ' + $(if ($Cert) { $Cert.NotAfter.ToString('dd/MM/yyyy') } else { '?' }) + ').') }
    elseif ($SoConferir) { Aviso ('Certificado ainda nao tem ' + $Fqdn + ' (rode sem -SoConferir).') }
    else {
        $Instalador = Join-Path $PSScriptRoot 'instalar_servico.ps1'
        if (-not (Test-Path -LiteralPath $Instalador)) { throw ('Para refazer o certificado, este script precisa estar na pasta instalacao do pacote instalado (falta ' + $Instalador + ').') }
        # O instalador copia o programa DESTE pacote: so pode ser o pacote da versao instalada
        $Pacote = Split-Path $PSScriptRoot -Parent
        $ArqVersao = Join-Path $Pacote 'versao.txt'
        $PkgProg = ''
        if (Test-Path -LiteralPath $ArqVersao) { foreach ($L in (Get-Content -LiteralPath $ArqVersao)) { if ($L -match '^PROGRAMA=(.+)$') { $PkgProg = $Matches[1].Trim() } } }
        $ExeInst = Join-Path $Cfg.PastaPrograma 'SistemaCMJ.Api.exe'
        $ProgInst = if (Test-Path -LiteralPath $ExeInst) { ([string](Get-Item -LiteralPath $ExeInst).VersionInfo.ProductVersion).Split('+')[0] } else { '' }
        if (-not $PkgProg -or $PkgProg -ne $ProgInst) { throw ('Este pacote e da versao ' + $(if ($PkgProg) { $PkgProg } else { '?' }) + ' e o programa instalado e ' + $ProgInst + '. Copie este script para a pasta instalacao do pacote da versao instalada (ex.: C:\SisCMJ_Instalacao\SisCMJ_' + $ProgInst + '_...\instalacao) e rode de la.') }
        Ok ('Pacote da mesma versao do programa instalado (' + $ProgInst + ').')
        Write-Host ('  O certificado precisa do nome ' + $Fqdn + '. Vou rodar o instalador com os parametros desta instalacao:') -ForegroundColor Yellow
        Write-Host '  o SisCMJ fica FORA DO AR de 1 a 2 minutos e o certificado muda (atalhos ja feitos: rodar de novo o preparar_computador_usuario.cmd).' -ForegroundColor Yellow
        if (-not $Sim) { $R = Read-Host '  Continuar agora? (S/N)'; if ($R -notmatch '^[sS]') { throw 'Parado a pedido. Rode de novo quando ninguem estiver usando o sistema.' } }
        $ArgsInst = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $Instalador,
                  '-NomeServico', $Cfg.NomeServico, '-PastaPrograma', $Cfg.PastaPrograma, '-PastaArquivos', $Cfg.PastaArquivos, '-Instancia', $Cfg.Instancia,
                  '-Banco', $Cfg.Banco, '-Porta', [string]$Cfg.Porta, '-RedesPermitidas', [string]$Cfg.RedesPermitidas, '-HoraBackupCompleto', $Cfg.HoraBackupCompleto,
                  '-EnderecoUsuarios', $Cfg.EnderecoUsuarios, '-NomesExtras', [string]$Cfg.NomesExtras, '-SemBackupAgora')
        if ($Cfg.PSObject.Properties['AceitarRedePublica'] -and $Cfg.AceitarRedePublica) { $ArgsInst += '-AceitarRedePublica' }
        & powershell.exe @ArgsInst
        if ($LASTEXITCODE -ne 0) { throw ('O instalador deu erro (codigo ' + $LASTEXITCODE + '); veja o instalacao_*.log desta pasta.') }
        Ok 'Certificado refeito pelo instalador.'
        Aviso 'Certificado NOVO: copie o SisCMJ_certificado.cer e o preparar_computador_usuario.cmd desta pasta para os computadores que ja tinham o atalho e rode de novo como administrador.'
    }

    Passo '5/5 Conferencia'
    if (-not $Desfazer) {
        $Resp = & curl.exe -s --max-time 20 ('https://' + $Fqdn + ':' + $Porta + '/api/saude')
        if ($Resp -match '"situacao"\s*:\s*"ok"') { Ok ('/api/saude pelo nome do NetBird (com certificado conferido): ok') }
        else {
            $Resp2 = & curl.exe -sk --max-time 20 ('https://' + $Ip + ':' + $Porta + '/api/saude')
            if ($Resp2 -match '"situacao"\s*:\s*"ok"') { Aviso ('Pelo IP ' + $Ip + ' responde ok, mas pelo nome ' + $Fqdn + ' nao (DNS do NetBird ou certificado). Mande o print para o Claude.') }
            else { Aviso ('/api/saude nao respondeu ok pelo NetBird: ' + $Resp2) }
        }
        Write-Host ''
        Write-Host ('Endereco da Renata e dos proprietarios (com o NetBird ligado no computador deles): https://' + $Fqdn + ':' + $Porta + '/') -ForegroundColor Cyan
    }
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
