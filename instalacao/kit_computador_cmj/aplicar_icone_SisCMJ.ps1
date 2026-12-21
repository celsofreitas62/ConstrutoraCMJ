# SisCMJ - coloca o icone da CMJ no atalho SisCMJ da area de trabalho (v1.3, 20/12/2026: atalho .url vira .lnk; fundo branco; nome novo do .ico para o Windows nao usar o icone guardado)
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
        # atalho de internet (.url) nao guarda bem o icone no Windows: troca por um atalho .lnk com o mesmo endereco
        $Url = (Get-Content -LiteralPath $_.FullName | Where-Object { $_ -match "^URL=" } | Select-Object -First 1) -replace "^URL=", ""
        if ($Url) {
            $Novo = Join-Path $_.DirectoryName ($_.BaseName + ".lnk")
            $s = $Sh.CreateShortcut($Novo); $s.TargetPath = $Url; $s.IconLocation = $Ico + ",0"; $s.Save()
            Remove-Item -LiteralPath $_.FullName -Force
            $Achou++; Write-Host ("Atalho trocado e icone aplicado: " + $Novo + " -> " + $Url)
        }
    }
}
if ($Achou -eq 0) { Write-Host "Nenhum atalho SisCMJ na area de trabalho. Rode antes o preparar_computador_usuario.cmd." -ForegroundColor Yellow }
