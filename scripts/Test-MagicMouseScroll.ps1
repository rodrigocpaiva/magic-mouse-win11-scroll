#Requires -Version 5.1
<#
.SYNOPSIS
    Diagnóstico somente leitura: mostra mouse, driver, serviço e filtros.
#>
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'Common.ps1')

Write-Step 'Magic Mouse conectado'
$mice = @(Get-MagicMouseDevices)
if ($mice.Count -eq 0) {
    $mice = @(Get-MagicMouseDevices -IncludeDisconnected)
    if ($mice.Count -gt 0) { Write-Warn2 'Mouse pareado, mas desconectado agora. Ligue-o para testar (o filtro pode ser registrado mesmo assim).' }
}
if ($mice.Count -eq 0) { Write-Err 'Nenhum Magic Mouse (030D/0269/0323) conectado via Bluetooth.' }
foreach ($m in $mice) {
    Write-Ok "$($m.ModelName) - status $($m.Status)"
    Write-Host "         $($m.InstanceId)" -ForegroundColor DarkGray
    $lf = Get-LowerFilters $m.InstanceId
    if ($lf -contains $FilterName) { Write-Ok "LowerFilters: $($lf -join ', ')" }
    else { Write-Warn2 "LowerFilters sem '$FilterName': [$($lf -join ', ')]" }
    $inf = (Get-PnpDeviceProperty -InstanceId $m.InstanceId -KeyName DEVPKEY_Device_DriverInfPath -ErrorAction SilentlyContinue).Data
    Write-Host "         INF do dispositivo: $inf" -ForegroundColor DarkGray
}

Write-Step 'Driver Apple'
if (Test-Path $DriverPath) {
    $sig = Get-AuthenticodeSignature $DriverPath
    $ver = (Get-Item $DriverPath).VersionInfo.FileVersion
    Write-Ok "$DriverPath (versão $ver, assinatura $($sig.Status))"
} else { Write-Warn2 "$DriverPath ausente" }

$svc = Get-Service -Name $FilterName -ErrorAction SilentlyContinue
if ($svc) { Write-Ok "Serviço $FilterName : $($svc.Status)" } else { Write-Warn2 "Serviço $FilterName não existe" }

Write-Step 'Backup do instalador'
if (Test-Path $BackupFile) { Write-Ok $BackupFile } else { Write-Host '    (nenhum)' }
