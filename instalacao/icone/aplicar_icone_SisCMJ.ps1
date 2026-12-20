# SisCMJ - coloca o icone da CMJ no atalho SisCMJ da area de trabalho (v1.2, 20/12/2026: fundo branco; nome novo do .ico para o Windows nao usar o icone guardado)
# Serve para o atalho .lnk (computadores da CMJ) e o .url (computadores de fora, pelo NetBird).
$ErrorActionPreference = "Stop"
$Pasta = Join-Path $env:ProgramData "SisCMJ"
if (-not (Test-Path -LiteralPath $Pasta)) { New-Item -ItemType Directory -Path $Pasta | Out-Null }
$Ico = Join-Path $Pasta "SisCMJ_v2.ico"
Copy-Item -LiteralPath (Join-Path $PSScriptRoot "SisCMJ.ico") -Destination $Ico -Force
$Achou = 0
$Sh = New-Object -ComObject WScript.Shell
$Areas = @([Environment]::GetFolderPath("CommonDesktopDirectory"), [Environment]::GetFolderPath("Desktop"))
foreach ($d in $Areas) {
    Get-ChildItem -LiteralPath $d -Filter "SisCMJ*.lnk" -ErrorAction SilentlyContinue | ForEach-Object {
        $s = $Sh.CreateShortcut($_.FullName); $s.IconLocation = $Ico + ",0"; $s.Save()
        $Achou++; Write-Host ("Icone aplicado: " + $_.FullName)
    }
    Get-ChildItem -LiteralPath $d -Filter "SisCMJ*.url" -ErrorAction SilentlyContinue | ForEach-Object {
        $l = @(Get-Content -LiteralPath $_.FullName | Where-Object { $_ -notmatch "^(IconFile|IconIndex)=" })
        $i = [Array]::IndexOf($l, "[InternetShortcut]")
        if ($i -lt 0) { $l = @("[InternetShortcut]") + $l; $i = 0 }
        $novo = @($l[0..$i]) + @("IconFile=" + $Ico, "IconIndex=0")
        if ($l.Count -gt $i + 1) { $novo += $l[($i + 1)..($l.Count - 1)] }
        Set-Content -LiteralPath $_.FullName -Value $novo -Encoding Ascii
        $Achou++; Write-Host ("Icone aplicado: " + $_.FullName)
    }
}
if ($Achou -eq 0) { Write-Host "Nenhum atalho SisCMJ na area de trabalho. Rode antes o preparar_computador_usuario.cmd." -ForegroundColor Yellow }
