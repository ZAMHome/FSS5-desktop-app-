#requires -Version 7.0
<#
.SYNOPSIS
  Disables only Electron's embedded ASAR integrity validation for Flydigi Space Station.
.DESCRIPTION
  Run after installing/updating Flydigi Space Station and before replacing app.asar
  resources. Keeps OnlyLoadAppFromAsar enabled and verifies all relevant fuse states.
  The original executable is backed up once as "<exe>.original".
#>
[CmdletBinding()]
param(
    [string]$ExePath = "C:\Program Files\Flydigi Space Station\Flydigi Space Station.exe"
)

$ErrorActionPreference = "Stop"

function Stop-WithError([string]$Message) {
    Write-Host ([Environment]::NewLine + "ОШИБКА: $Message") -ForegroundColor Red
    exit 1
}

function Get-FuseState([string]$Output, [string]$FuseName) {
    $escaped = [regex]::Escape($FuseName)
    $pattern = "(?im)^\s*(?:\[FuseV1Options\.)?$escaped(?:\])?\s*(?:is\s+|[:=]\s*)(Enabled|Disabled|true|false)\b"
    $match = [regex]::Match($Output, $pattern)
    if (-not $match.Success) {
        throw "Не удалось определить состояние Fuse '$FuseName'. Вывод @electron/fuses:" + [Environment]::NewLine + $Output
    }
    $value = $match.Groups[1].Value.ToLowerInvariant()
    if ($value -in @("enabled", "true")) { return "Enabled" }
    if ($value -in @("disabled", "false")) { return "Disabled" }
    throw "Неизвестное состояние Fuse '$FuseName': $value"
}

function Invoke-FuseCli([string[]]$Arguments) {
    $output = & npx --yes "@electron/fuses" @Arguments 2>&1
    $exitCode = $LASTEXITCODE
    $text = ($output | ForEach-Object { "$_" }) -join [Environment]::NewLine
    if ($exitCode -ne 0) {
        throw "Команда @electron/fuses завершилась с кодом $exitCode." + [Environment]::NewLine + $text
    }
    return $text
}

if ($PSVersionTable.PSVersion.Major -lt 7) {
    Stop-WithError "Требуется PowerShell 7 или новее."
}

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Stop-WithError "Запустите PowerShell 7 от имени администратора."
}

if (-not (Test-Path -LiteralPath $ExePath -PathType Leaf)) {
    Stop-WithError "Не найден EXE: $ExePath"
}
$ExePath = (Resolve-Path -LiteralPath $ExePath).Path

$processName = [IO.Path]::GetFileNameWithoutExtension($ExePath)
$running = Get-Process -Name $processName -ErrorAction SilentlyContinue
if ($running) {
    Stop-WithError "Сначала полностью закройте Flydigi Space Station (процесс $processName)."
}

if (-not (Get-Command npx -ErrorAction SilentlyContinue)) {
    Stop-WithError "Не найден npx. Установите Node.js с npm и повторите запуск."
}

try {
    Write-Host "Проверка Electron Fuses: $ExePath" -ForegroundColor Cyan
    $before = Invoke-FuseCli -Arguments @("read", "--app", $ExePath)
    Write-Host $before

    $integrity = Get-FuseState -Output $before -FuseName "EnableEmbeddedAsarIntegrityValidation"
    $onlyAsar = Get-FuseState -Output $before -FuseName "OnlyLoadAppFromAsar"

    if ($onlyAsar -ne "Enabled") {
        throw "OnlyLoadAppFromAsar должен оставаться Enabled. EXE не изменён."
    }

    if ($integrity -eq "Disabled") {
        Write-Host ([Environment]::NewLine + "Проверка пройдена: ASAR integrity уже отключён; остальные Fuse не изменялись.") -ForegroundColor Green
        exit 0
    }

    $backupPath = "$ExePath.original"
    if (-not (Test-Path -LiteralPath $backupPath)) {
        Copy-Item -LiteralPath $ExePath -Destination $backupPath
        Write-Host "Создана резервная копия: $backupPath" -ForegroundColor Yellow
    } else {
        Write-Host "Резервная копия уже существует — не перезаписываю: $backupPath" -ForegroundColor Yellow
    }

    Write-Host ([Environment]::NewLine + "Отключение только EnableEmbeddedAsarIntegrityValidation...") -ForegroundColor Cyan
    $writeOutput = Invoke-FuseCli -Arguments @(
        "write", "--app", $ExePath,
        "EnableEmbeddedAsarIntegrityValidation=off"
    )
    if ($writeOutput) { Write-Host $writeOutput }

    $after = Invoke-FuseCli -Arguments @("read", "--app", $ExePath)
    Write-Host ([Environment]::NewLine + "Проверка результата:") -ForegroundColor Cyan
    Write-Host $after

    $integrityAfter = Get-FuseState -Output $after -FuseName "EnableEmbeddedAsarIntegrityValidation"
    $onlyAsarAfter = Get-FuseState -Output $after -FuseName "OnlyLoadAppFromAsar"

    if ($integrityAfter -ne "Disabled") {
        throw "Проверка не пройдена: EnableEmbeddedAsarIntegrityValidation не отключён."
    }
    if ($onlyAsarAfter -ne "Enabled") {
        throw "Проверка не пройдена: OnlyLoadAppFromAsar изменился. Проверьте EXE и резервную копию."
    }

    Write-Host ([Environment]::NewLine + "Готово. Отключён только EnableEmbeddedAsarIntegrityValidation.") -ForegroundColor Green
    Write-Host "OnlyLoadAppFromAsar остался Enabled. Резервная копия: $backupPath"
}
catch {
    Stop-WithError $_.Exception.Message
}
