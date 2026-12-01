# 04i3a - Teste ao vivo da API da conciliacao (so LOCAL, so consultas e previas: nao grava nada)
# Uso: com o rodar.cmd ligado, de dois cliques em 04i3a_Testar_API_Conciliacao.cmd
$ErrorActionPreference = 'Continue'
$raiz  = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$cfg   = Join-Path $raiz 'testes\telas\config.json'
$ofx   = Join-Path $raiz 'CashBookCMJ\OFX_exemplo\Orion - extrato 08-2026.ofx'
$saida = Join-Path $PSScriptRoot '04i3a_resultado.txt'
$jar   = Join-Path $env:TEMP 'siscmj_04i3a_cookie.txt'
$url   = 'https://localhost:5443'
"04i3a - $(Get-Date -Format 'dd/MM/yyyy HH:mm:ss')" | Set-Content $saida -Encoding UTF8
function Chamar($titulo, [string[]]$args2) {
    $r = & curl.exe -k -s -H 'X-CMJ: 1' -H 'X-Tela: teste-04i3a' -b $jar -c $jar -w "`nHTTP %{http_code}" @args2 2>&1 | Out-String
    "`n===== $titulo =====`n$r" | Add-Content $saida -Encoding UTF8
    return $r
}
Chamar 'LOGIN' @('-H','Content-Type: application/json','--data-binary',"@$cfg","$url/api/login") | Out-Null
$imp = Chamar 'IMPORTAR (previa, nao grava)' @('-F',"arquivo=@$ofx",'-F','conferir=1',"$url/api/banco/conciliacao/importar")
$id = if ($imp -match '"(?:idConta|ID_CONTA)"\s*:\s*(\d+)') { $Matches[1] } else { '' }
"`nidConta encontrado: [$id]" | Add-Content $saida -Encoding UTF8
if ($id) {
  $q = "idConta=$id&de=2026-08-01&ate=2026-10-31"
  Chamar 'RESUMO'     @("$url/api/banco/conciliacao/resumo?$q") | Out-Null
  Chamar 'LINHAS'     @("$url/api/banco/conciliacao/linhas?$q&situacao=TODAS") | Out-Null
  Chamar 'MOVIMENTOS' @("$url/api/banco/conciliacao/movimentos?$q") | Out-Null
  $b = "{`"idConta`":$id}"; $tmp = Join-Path $env:TEMP 'siscmj_04i3a_body.json'; $b | Set-Content $tmp -Encoding ASCII
  Chamar 'AUTOMATICA (previa)' @('-H','Content-Type: application/json','--data-binary',"@$tmp","$url/api/banco/conciliacao/automatica/conferir") | Out-Null
  Chamar 'ALTAS (previa)'      @('-H','Content-Type: application/json','--data-binary',"@$tmp","$url/api/banco/conciliacao/altas/conferir") | Out-Null
}
Chamar 'LOGOUT' @('-X','POST',"$url/api/logout") | Out-Null
Chamar 'SEM LOGIN (deve recusar)' @("$url/api/banco/conciliacao/resumo") | Out-Null
Remove-Item $jar -ErrorAction SilentlyContinue
Write-Host "Pronto. Resultado em $saida"
