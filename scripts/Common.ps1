# Funções compartilhadas pelos scripts do MagicMouse-Win11-Scroll.

$script:FilterName   = 'applewirelessmouse'
$script:DataDir      = Join-Path $env:ProgramData 'MagicMouseScroll'
$script:BackupFile   = Join-Path $script:DataDir 'backup-lowerfilters.json'
$script:DriverPath   = Join-Path $env:SystemRoot "System32\drivers\$($script:FilterName).sys"
$script:BrigadierUrl = 'https://github.com/timsutton/brigadier/releases/download/0.2.6/brigadier.exe'

# PIDs conhecidos (Vendor Bluetooth Apple = 0x004C, USB = 0x05AC)
$script:KnownPids = @{
    '030D' = 'Magic Mouse (1ª geração, pilhas AA)'
    '0269' = 'Magic Mouse 2 (Lightning)'
    '0323' = 'Magic Mouse (USB-C, 2024)'
}

function Write-Step($msg)  { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Ok($msg)    { Write-Host "    [OK]  $msg" -ForegroundColor Green }
function Write-Warn2($msg) { Write-Host "    [!!]  $msg" -ForegroundColor Yellow }
function Write-Err($msg)   { Write-Host "    [ERRO] $msg" -ForegroundColor Red }

function Assert-Admin {
    $id = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not $id.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Execute este script como Administrador (ou use os arquivos .cmd, que pedem elevação).'
    }
}

function Get-MagicMouseDevices {
    param([switch]$IncludeDisconnected)
    <# Retorna os nós HID Bluetooth (BTHENUM ...1124...) de Magic Mouse conhecidos. #>
    Get-PnpDevice -PresentOnly:(-not $IncludeDisconnected) -ErrorAction SilentlyContinue | Where-Object {
        $_.InstanceId -match '^BTHENUM\\\{00001124-0000-1000-8000-00805F9B34FB\}' -and
        $_.InstanceId -match 'VID&0001004C_PID&([0-9A-F]{4})' -and
        $script:KnownPids.ContainsKey($Matches[1].ToUpper())
    } | ForEach-Object {
        $null = $_.InstanceId -match 'PID&([0-9A-F]{4})'
        $_ | Add-Member -NotePropertyName ModelPid  -NotePropertyValue $Matches[1].ToUpper() -PassThru -Force |
             Add-Member -NotePropertyName ModelName -NotePropertyValue $script:KnownPids[$Matches[1].ToUpper()] -PassThru -Force
    }
}

function Get-DeviceRegPath($instanceId) { "HKLM:\SYSTEM\CurrentControlSet\Enum\$instanceId" }

function Get-LowerFilters($instanceId) {
    $p = Get-ItemProperty -Path (Get-DeviceRegPath $instanceId) -Name LowerFilters -ErrorAction SilentlyContinue
    if ($p) { @($p.LowerFilters) } else { @() }
}

function Invoke-AsSystem {
    <#
      A chave Enum\ só é gravável pela conta SYSTEM. Quando a escrita direta
      falha por acesso negado, executa o bloco via tarefa agendada temporária
      como SYSTEM e aguarda o término.
    #>
    param([Parameter(Mandatory)][string]$ScriptText)
    $tmp = Join-Path $script:DataDir ("system-task-{0}.ps1" -f [guid]::NewGuid().ToString('N'))
    Set-Content -Path $tmp -Value $ScriptText -Encoding UTF8
    $name = 'MagicMouseScroll-Temp-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    try {
        $action    = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$tmp`""
        $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
        Register-ScheduledTask -TaskName $name -Action $action -Principal $principal -Force | Out-Null
        Start-ScheduledTask -TaskName $name
        $deadline = (Get-Date).AddSeconds(60)
        do { Start-Sleep -Milliseconds 500 } while ((Get-ScheduledTask -TaskName $name).State -eq 'Running' -and (Get-Date) -lt $deadline)
    } finally {
        Unregister-ScheduledTask -TaskName $name -Confirm:$false -ErrorAction SilentlyContinue
        Remove-Item $tmp -Force -ErrorAction SilentlyContinue
    }
}

function Set-LowerFilters {
    param([string]$InstanceId, [string[]]$Filters)
    $path = Get-DeviceRegPath $InstanceId
    try {
        if ($Filters -and $Filters.Count -gt 0) {
            Set-ItemProperty -Path $path -Name LowerFilters -Value $Filters -Type MultiString -ErrorAction Stop
        } else {
            Remove-ItemProperty -Path $path -Name LowerFilters -ErrorAction SilentlyContinue
        }
    } catch [System.Security.SecurityException], [System.UnauthorizedAccessException] {
        Write-Warn2 'Acesso negado na chave Enum; aplicando como SYSTEM...'
        $regPath = "HKLM\SYSTEM\CurrentControlSet\Enum\$InstanceId"
        if ($Filters -and $Filters.Count -gt 0) {
            $val = ($Filters -join '\0')
            $cmd = "& reg.exe add `"$regPath`" /v LowerFilters /t REG_MULTI_SZ /d `"$val`" /f"
        } else {
            $cmd = "& reg.exe delete `"$regPath`" /v LowerFilters /f"
        }
        Invoke-AsSystem -ScriptText $cmd
    }
}

function Restart-Device($instanceId) {
    try {
        Disable-PnpDevice -InstanceId $instanceId -Confirm:$false -ErrorAction Stop
        Start-Sleep -Seconds 2
        Enable-PnpDevice  -InstanceId $instanceId -Confirm:$false -ErrorAction Stop
        Write-Ok 'Dispositivo reiniciado.'
    } catch {
        & pnputil.exe /restart-device "$instanceId" | Out-Null
        if ($LASTEXITCODE -eq 0) { Write-Ok 'Dispositivo reiniciado (pnputil).' }
        else { Write-Warn2 'Não foi possível reiniciar o dispositivo. Reinicie o computador.' }
    }
}

function Show-ReconnectInstructions {
    Write-Host ''
    Write-Host '  >>> PASSO OBRIGATÓRIO: reconecte o mouse <<<' -ForegroundColor Yellow
    Write-Host '  O Windows só carrega o filtro quando o mouse se conecta de novo.'
    Write-Host '  1. Desligue o mouse no botão embaixo dele e ligue de novo (aguarde ~5 s).'
    Write-Host '  2. Se ele não se mexer: Configurações > Bluetooth e dispositivos >'
    Write-Host '     Magic Mouse > Remover dispositivo, e pareie novamente.'
    Write-Host '  A configuração continua valendo após remover e parear de novo.'
}