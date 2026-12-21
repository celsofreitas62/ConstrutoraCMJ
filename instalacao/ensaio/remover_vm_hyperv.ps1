<#
  SisCMJ - remove a maquina virtual de ensaio do Hyper-V (notebook do Celso) - COMO ADMINISTRADOR
  v1.0 (21/12/2026) - pedido P51 (limpeza). Apaga a VM SisCMJ-Servidor-Ensaio e os discos dela
  (C:\HyperV\SisCMJ-Servidor-Ensaio\: disco C de 80 GB e disco D de backup de 30 GB).
  Nao desliga o Hyper-V do Windows. Pede confirmacao (digitar SIM) antes de apagar.
#>
$ErrorActionPreference = "Stop"
$Nome = "SisCMJ-Servidor-Ensaio"
$Pasta = "C:\HyperV\" + $Nome
try {
    $Vm = Get-VM -Name $Nome -ErrorAction SilentlyContinue
    $Tam = 0
    if (Test-Path -LiteralPath $Pasta) { $Tam = (Get-ChildItem -LiteralPath $Pasta -Recurse -File | Measure-Object Length -Sum).Sum }
    $Discos = @()
    if ($Vm) { $Discos = @(Get-VMHardDiskDrive -VMName $Nome | ForEach-Object { $_.Path }) }
    foreach ($d in $Discos) { if ((Test-Path -LiteralPath $d) -and ($d -notlike ($Pasta + "*"))) { $Tam += (Get-Item -LiteralPath $d).Length } }
    Write-Host ""
    Write-Host ("VM: " + $(if ($Vm) { $Nome + " (" + $Vm.State + ")" } else { "nao encontrada no Hyper-V" }))
    Write-Host ("Discos: " + $(if ($Discos) { $Discos -join " ; " } else { "-" }))
    Write-Host ("Pasta: " + $Pasta + " | espaco a liberar: " + [math]::Round($Tam / 1GB, 1) + " GB")
    if (-not $Vm -and -not (Test-Path -LiteralPath $Pasta)) { Write-Host "Nada a remover." -ForegroundColor Green; return }
    Write-Host ""
    $R = Read-Host "Isto APAGA a VM e os discos dela, sem volta. Digite SIM para continuar"
    if ($R -ne "SIM") { Write-Host "Cancelado. Nada foi apagado." -ForegroundColor Yellow; return }
    if ($Vm) {
        if ($Vm.State -ne "Off") { Stop-VM -Name $Nome -TurnOff -Force }
        Get-VMSnapshot -VMName $Nome -ErrorAction SilentlyContinue | Remove-VMSnapshot -ErrorAction SilentlyContinue
        Remove-VM -Name $Nome -Force
        Write-Host "[OK] VM removida do Hyper-V." -ForegroundColor Green
    }
    foreach ($d in $Discos) { if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Force } }
    if (Test-Path -LiteralPath $Pasta) { Remove-Item -LiteralPath $Pasta -Recurse -Force }
    Write-Host ("[OK] Discos e pasta apagados. Liberados cerca de " + [math]::Round($Tam / 1GB, 1) + " GB.") -ForegroundColor Green
} catch {
    Write-Host ("[ERRO] " + $_.Exception.Message) -ForegroundColor Red
}
