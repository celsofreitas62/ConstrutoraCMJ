# 04i3b - Importa de verdade os OFX reais da pasta CashBookCMJ\OFX_exemplo no banco LOCAL (notebook)
# e roda a conciliacao automatica, para testar a tela Bancos > Conciliacao. Nao mexe no banco da CMJ.
$ErrorActionPreference = 'Continue'
$raiz  = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$cfg   = Join-Path $raiz 'testes\telas\config.json'
$pasta = Join-Path $raiz 'CashBookCMJ\OFX_exemplo'
$saida = Join-Path $PSScriptRoot '04i3b_resultado.txt'
$jar   = Join-Path $env:TEMP 'siscmj_04i3b_cookie.txt'
$url   = 'https://localhost:5443'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
"04i3b - $(Get-Date -Format 'dd/MM/yyyy HH:mm:ss')" | Set-Content $saida -Encoding UTF8
function Chamar($titulo, [string[]]$a) {
    $r = & curl.exe -k -s -H 'X-CMJ: 1' -H 'X-Tela: teste-04i3b' -b $jar -c $jar @a 2>&1 | Out-String
    "`n===== $titulo =====`n$r" | Add-Content $saida -Encoding UTF8
    try { return ($r | ConvertFrom-Json) } catch { return $null }
}
$l = Chamar 'LOGIN' @('-H','Content-Type: application/json','--data-binary',"@$cfg","$url/api/login")
if (-not $l.sucesso) { Write-Host 'Nao consegui entrar. O rodar.cmd esta ligado?'; pause; exit 1 }
$contas = @{}
foreach ($f in Get-ChildItem $pasta -Filter *.ofx | Sort-Object Name) {
    $p = Chamar "PREVIA $($f.Name)" @('-F',"arquivo=@$($f.FullName)",'-F','conferir=1',"$url/api/banco/conciliacao/importar")
    if (-not $p) { continue }
    if ($p.tipo -ne 'PENDENTE' -and -not $p.sucesso) { Write-Host "$($f.Name): $($p.mensagem)"; continue }
    $avisos = (@($p.dados.avisos) | Where-Object { $_.nivel -eq 'AVISO' } | ForEach-Object { $_.codigo }) -join ','
    $g = Chamar "IMPORTAR $($f.Name) (avisos confirmados: $avisos)" @('-F',"arquivo=@$($f.FullName)",'-F','conferir=0','-F',"avisosConfirmados=$avisos","$url/api/banco/conciliacao/importar")
    if ($g.dados.idConta) { $contas[[string]$g.dados.idConta] = 1 }
    Write-Host "$($f.Name): $($g.mensagem)"
}
foreach ($id in $contas.Keys) {
    $tmp = Join-Path $env:TEMP 'siscmj_04i3b_body.json'; "{`"idConta`":$id}" | Set-Content $tmp -Encoding ASCII
    $a = Chamar "AUTOMATICA conta $id" @('-H','Content-Type: application/json','--data-binary',"@$tmp","$url/api/banco/conciliacao/automatica")
    Write-Host "Automatica conta ${id}: $($a.mensagem)"
    Chamar "RESUMO conta $id" @("$url/api/banco/conciliacao/resumo?idConta=$id&de=2026-08-01&ate=2026-10-31") | Out-Null
}
Chamar 'LOGOUT' @('-X','POST',"$url/api/logout") | Out-Null
Remove-Item $jar -ErrorAction SilentlyContinue
Write-Host "Pronto. Resultado em $saida"
