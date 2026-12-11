#Requires -Version 5.1
<#
.SYNOPSIS
    Reverte o que Install-MagicMouseScroll.ps1 fez.

.DESCRIPTION
    Restaura o LowerFilters original de cada Magic Mouse a partir do backup.
    Sem backup, apenas remove 'applewirelessmouse' da lista.
    Com -RemoveDriver, também remove o serviço e o arquivo .sys (somente se
    nenhum outro dispositivo ainda usar o filtro).
#>
[CmdletBinding()]
param([switch]$RemoveDriver, [switch]$RestartDevice)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Common.ps1')
Assert-Admin

$backup = @{}
if (Test-Path $BackupFile) {
    (Get-Content $BackupFile -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $backup[$_.Name] = $_.Value }
}

Write-Step 'Restaurando LowerFilters...'
$mice = @(Get-MagicMouseDevices)
$ids = @($mice.InstanceId) + @($backup.Keys) | Where-Object { $_ } | Select-Object -Unique
foreach ($id in $ids) {
    if (-not (Test-Path (Get-DeviceRegPath $id))) { continue }
    if ($backup.ContainsKey($id)) { $target = @($backup[$id].LowerFilters) | Where-Object { $_ } }
    else { $target = Get-LowerFilters $id | Where-Object { $_ -ne $FilterName } }
    Set-LowerFilters -InstanceId $id -Filters @($target)
    Write-Ok "$id -> [$(@($target) -join ', ')]"
    if ($RestartDevice -and ($mice.InstanceId -contains $id)) { Restart-Device $id }
}

if ($RemoveDriver) {
    Write-Step 'Removendo serviço e driver...'
    $stillUsed = Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\BTHENUM' -Recurse -ErrorAction SilentlyContinue |
        Where-Object { (Get-ItemProperty $_.PSPath -Name LowerFilters -ErrorAction SilentlyContinue).LowerFilters -contains $FilterName }
    if ($stillUsed) {
        Write-Warn2 'Outro dispositivo ainda usa o filtro; driver mantido.'
    } else {
        & sc.exe stop $FilterName | Out-Null
        & sc.exe delete $FilterName | Out-Null
        Write-Ok 'Serviço removido (o arquivo .sys será removido após reiniciar, se estiver em uso).'
        Remove-Item $DriverPath -Force -ErrorAction SilentlyContinue
    }
}

if (Test-Path $BackupFile) { Rename-Item $BackupFile ("backup-lowerfilters.{0:yyyyMMdd-HHmmss}.json" -f (Get-Date)) }
Write-Host "`nReversão concluída." -ForegroundColor Green
Show-ReconnectInstructions
