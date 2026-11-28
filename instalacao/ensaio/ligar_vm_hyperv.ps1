<#
  SistemaCMJ - liga a maquina virtual do ensaio (3d-C, 21/11/2026)
  v1.1 (28/11/2026) - P28d: grava tudo em ligar_vm_hyperv.log (erro completo, situacao da VM,
                      memoria livre do notebook, servico do Hyper-V), para o Claude ler.
  v1.2 (28/11/2026) - VM com 6 GB fixos nao ligava com 4,7 GB livres no notebook: passa uma vez
                      para memoria dinamica (liga com 3 GB, minimo 2 GB, maximo 6 GB).
#>
$VM = 'SisCMJ-Servidor-Ensaio'
$Log = Join-Path $PSScriptRoot 'ligar_vm_hyperv.log'
$L = New-Object System.Collections.Generic.List[string]
function E([string]$t) { $L.Add($t); Write-Host $t }
E ('ligar_vm_hyperv v1.2 - ' + (Get-Date -Format 'dd/MM/yyyy HH:mm:ss'))
try {
    $so = Get-CimInstance Win32_OperatingSystem
    E ('Memoria do notebook: livre ' + [math]::Round($so.FreePhysicalMemory / 1MB, 1) + ' GB de ' + [math]::Round($so.TotalVisibleMemorySize / 1MB, 1) + ' GB')
    $cs = Get-CimInstance Win32_ComputerSystem
    E ('Hypervisor ativo: ' + $cs.HypervisorPresent)
    Get-Service vmms, vmcompute -ErrorAction SilentlyContinue | ForEach-Object { E ('Servico ' + $_.Name + ': ' + $_.Status) }
    $v = Get-VM -Name $VM -ErrorAction Stop
    E ('VM: ' + $v.Name + ' | estado ' + $v.State + ' | memoria inicial ' + [math]::Round($v.MemoryStartup / 1GB, 1) + ' GB | dinamica ' + $v.DynamicMemoryEnabled + ' | status ' + $v.Status)
    Get-VMHardDiskDrive -VMName $VM | ForEach-Object { E ('Disco: ' + $_.Path + ' | existe ' + (Test-Path $_.Path)) }
    Get-VMSnapshot -VMName $VM -ErrorAction SilentlyContinue | ForEach-Object { E ('Ponto de verificacao: ' + $_.Name) }
    if ($v.State -eq 'Off' -and -not $v.DynamicMemoryEnabled) {
        Set-VMMemory -VMName $VM -DynamicMemoryEnabled $true -StartupBytes 3GB -MinimumBytes 2GB -MaximumBytes 6GB -ErrorAction Stop
        E 'Memoria da VM passada para dinamica: liga com 3 GB, minimo 2 GB, maximo 6 GB.'
    }
    if ($v.State -ne 'Running') {
        Start-VM -Name $VM -ErrorAction Stop
        E 'Maquina ligada. Clique na tela dela e aperte Enter varias vezes.'
    } else { E 'A maquina ja estava ligada.' }
} catch {
    E ('ERRO: ' + $_.Exception.Message)
    if ($_.Exception.InnerException) { E ('Detalhe: ' + $_.Exception.InnerException.Message) }
    E ($_ | Out-String)
}
Get-WinEvent -LogName 'Microsoft-Windows-Hyper-V-Worker-Admin', 'Microsoft-Windows-Hyper-V-VMMS-Admin' -MaxEvents 8 -ErrorAction SilentlyContinue |
    Where-Object { $_.TimeCreated -gt (Get-Date).AddHours(-2) -and $_.LevelDisplayName -match 'Erro|Error|Aviso|Warning' } |
    ForEach-Object { E ('Evento ' + $_.TimeCreated.ToString('HH:mm:ss') + ' [' + $_.Id + '] ' + ($_.Message -replace '\s+', ' ')) }
[System.IO.File]::WriteAllLines($Log, $L, [System.Text.UTF8Encoding]::new($true))
E ('Registro gravado em ' + $Log)
