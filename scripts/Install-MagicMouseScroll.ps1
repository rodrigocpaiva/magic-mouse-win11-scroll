#Requires -Version 5.1
<#
.SYNOPSIS
    Habilita a rolagem (vertical e horizontal) do Apple Magic Mouse no Windows 11.

.DESCRIPTION
    1. Detecta o Magic Mouse pareado via Bluetooth (PIDs 030D, 0269, 0323).
    2. Se o driver applewirelessmouse.sys não estiver instalado, baixa o
       Brigadier (github.com/timsutton/brigadier), que baixa o pacote Boot Camp
       oficial da Apple, e instala SOMENTE o driver do mouse (nunca o Setup.exe
       completo do Boot Camp).
    3. Faz backup do valor LowerFilters do dispositivo e registra
       applewirelessmouse como filtro, apenas nesse dispositivo.
    4. Reinicia o dispositivo para ativar o driver.

    Tudo é reversível com Uninstall-MagicMouseScroll.ps1.

.PARAMETER BootCampModel
    Modelo de Mac usado para escolher o pacote Boot Camp. Padrão: MacBookPro14,1.

.PARAMETER BootCampPath
    Pasta BootCamp já extraída (pula o download).

.PARAMETER SkipDriverInstall
    Não instala o driver; só registra o filtro (driver já presente).

.PARAMETER RestartDevice
    Tenta reiniciar o dispositivo por software (desativar/ativar). Desligado por
    padrão: em Bluetooth isso costuma deixar o mouse conectado mas sem mover.
#>
[CmdletBinding()]
param(
    [string]$BootCampModel = 'MacBookPro14,1',
    [string]$BootCampPath,
    [switch]$SkipDriverInstall,
    [switch]$RestartDevice
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Common.ps1')
Assert-Admin
New-Item -ItemType Directory -Force -Path $DataDir | Out-Null

Write-Host '============================================' -ForegroundColor Cyan
Write-Host '  Magic Mouse Scroll para Windows 11'         -ForegroundColor Cyan
Write-Host '============================================' -ForegroundColor Cyan

# --- 1. Detectar o mouse ---------------------------------------------------
Write-Step 'Procurando o Magic Mouse...'
$mice = @(Get-MagicMouseDevices)
if ($mice.Count -eq 0) {
    $mice = @(Get-MagicMouseDevices -IncludeDisconnected)
    if ($mice.Count -gt 0) { Write-Warn2 'Mouse pareado, mas desconectado agora. Ligue-o para testar (o filtro pode ser registrado mesmo assim).' }
}
if ($mice.Count -eq 0) {
    Write-Err 'Nenhum Magic Mouse conectado foi encontrado.'
    Write-Host '    Pareie o mouse em Configurações > Bluetooth e dispositivos e rode de novo.'
    exit 1
}
foreach ($m in $mice) { Write-Ok "$($m.ModelName)  [$($m.InstanceId)]" }

# --- 2. Driver Apple -------------------------------------------------------
function Install-AppleMouseDriver {
    if (-not $BootCampPath) {
        $work = Join-Path $DataDir 'bootcamp'
        New-Item -ItemType Directory -Force -Path $work | Out-Null
        $existing = Get-ChildItem $work -Directory -Filter 'BootCamp*' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($existing) {
            Write-Ok "Usando download anterior: $($existing.FullName)"
            $script:BootCampPath = $existing.FullName
        } else {
            $brig = Join-Path $DataDir 'brigadier.exe'
            if (-not (Test-Path $brig)) {
                Write-Host "    Baixando Brigadier de $BrigadierUrl"
                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
                Invoke-WebRequest -Uri $BrigadierUrl -OutFile $brig -UseBasicParsing
            }
            Write-Host "    Baixando drivers Boot Camp ($BootCampModel). Pode levar vários minutos (~500 MB)..."
            Write-Host '    (O Brigadier instala o 7-Zip temporariamente se ele não existir.)'
            & $brig -m $BootCampModel -o $work
            if ($LASTEXITCODE -ne 0) { throw "Brigadier terminou com código $LASTEXITCODE." }
            $existing = Get-ChildItem $work -Directory -Filter 'BootCamp*' | Select-Object -First 1
            if (-not $existing) { throw 'Pasta BootCamp não encontrada após o download.' }
            $script:BootCampPath = $existing.FullName
        }
    }

    # Preferência: INF do AppleWirelessMouse (pnputil, sem interface)
    $inf = Get-ChildItem $BootCampPath -Recurse -Filter '*.inf' -ErrorAction SilentlyContinue |
           Where-Object { $_.DirectoryName -match 'AppleWirelessMouse' -or $_.Name -match 'AppleWirelessMouse' } |
           Select-Object -First 1
    if ($inf) {
        Write-Host "    Instalando INF: $($inf.FullName)"
        & pnputil.exe /add-driver "$($inf.FullName)" /install | Out-Host
    }

    if (-not (Test-Path $DriverPath)) {
        $exe = Get-ChildItem $BootCampPath -Recurse -Filter 'AppleWirelessMouse64.exe' | Select-Object -First 1
        if (-not $exe) { throw 'AppleWirelessMouse64.exe não encontrado no pacote Boot Camp.' }
        Write-Host "    Executando instalador: $($exe.FullName)"
        Start-Process -FilePath $exe.FullName -Wait
    }

    if (-not (Test-Path $DriverPath)) {
        # Último recurso: copiar o .sys do pacote/DriverStore
        $sys = Get-ChildItem $BootCampPath, "$env:SystemRoot\System32\DriverStore\FileRepository" -Recurse `
                 -Filter "$FilterName.sys" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($sys) { Copy-Item $sys.FullName $DriverPath -Force }
    }
    if (-not (Test-Path $DriverPath)) { throw "Driver $DriverPath não foi instalado." }
}

Write-Step 'Verificando o driver Apple (applewirelessmouse.sys)...'
if (Test-Path $DriverPath) {
    Write-Ok "Driver já presente: $DriverPath"
} elseif ($SkipDriverInstall) {
    Write-Err 'Driver ausente e -SkipDriverInstall foi usado.'; exit 1
} else {
    Install-AppleMouseDriver
    Write-Ok 'Driver instalado.'
}

$sig = Get-AuthenticodeSignature $DriverPath
if ($sig.Status -eq 'Valid') { Write-Ok "Assinatura: $($sig.SignerCertificate.Subject)" }
else { Write-Warn2 "Assinatura do driver: $($sig.Status)" }

if (-not (Get-Service -Name $FilterName -ErrorAction SilentlyContinue)) {
    Write-Host '    Criando serviço de kernel...'
    & sc.exe create $FilterName type= kernel start= demand error= normal `
        binPath= "System32\drivers\$FilterName.sys" DisplayName= "Apple Wireless Mouse" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Falha ao criar o serviço do driver.' }
    $createdService = $true
} else { $createdService = $false }

# --- 3. Backup + LowerFilters ---------------------------------------------
Write-Step 'Registrando o filtro no(s) dispositivo(s)...'
$backup = @{}
if (Test-Path $BackupFile) {
    (Get-Content $BackupFile -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $backup[$_.Name] = $_.Value }
}
foreach ($m in $mice) {
    $current = Get-LowerFilters $m.InstanceId
    if (-not $backup.ContainsKey($m.InstanceId)) {
        $backup[$m.InstanceId] = [pscustomobject]@{ LowerFilters = $current; CreatedService = $createdService; Date = (Get-Date).ToString('s') }
    }
    if ($current -contains $FilterName) {
        Write-Ok "Filtro já registrado em $($m.ModelPid)."
    } else {
        Set-LowerFilters -InstanceId $m.InstanceId -Filters (@($current) + $FilterName)
        if ((Get-LowerFilters $m.InstanceId) -contains $FilterName) { Write-Ok "Filtro adicionado em $($m.ModelPid)." }
        else { Write-Err "Não foi possível gravar LowerFilters em $($m.InstanceId)." }
    }
}
$backup | ConvertTo-Json -Depth 4 | Set-Content $BackupFile -Encoding UTF8
Write-Ok "Backup salvo em $BackupFile"

# --- 4. Reiniciar ----------------------------------------------------------
if ($RestartDevice) {
    Write-Step 'Reiniciando o dispositivo...'
    foreach ($m in $mice) { Restart-Device $m.InstanceId }
}

Write-Host "`nFiltro registrado!" -ForegroundColor Green
Show-ReconnectInstructions
Write-Host ''
Write-Host 'Obs.: a rolagem horizontal só funciona em aplicativos que a suportam (navegadores, Excel, etc.).'
Write-Host 'Diagnóstico: scripts\Test-MagicMouseScroll.ps1  |  Reverter: scripts\Uninstall-MagicMouseScroll.ps1'
