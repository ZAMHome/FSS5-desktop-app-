#requires -Version 7.0
<#
.SYNOPSIS
  Installs the complete Russian localization patch for Flydigi Space Station 5.1.0.13.
.DESCRIPTION
  Validates the version-specific resources, patches the executable's Electron Fuse,
  then backs up and replaces renderer resources and ru/translation.json.
  app.asar is expected to be an unpacked directory.
#>
[CmdletBinding()]
param(
    [string]$InstallRoot = "C:\Program Files\Flydigi Space Station",
    [string]$ResourceRoot = $PSScriptRoot
)

$ErrorActionPreference = "Stop"
function Fail([string]$Message) { throw $Message }

function Get-GitBlobSha([string]$Path) {
    $data = [IO.File]::ReadAllBytes($Path)
    $header = [Text.Encoding]::UTF8.GetBytes(("blob {0}" -f $data.Length) + [char]0)
    $payload = New-Object byte[] ($header.Length + $data.Length)
    [Buffer]::BlockCopy($header, 0, $payload, 0, $header.Length)
    [Buffer]::BlockCopy($data, 0, $payload, $header.Length, $data.Length)
    $sha = [Security.Cryptography.SHA1]::Create()
    try { return [Convert]::ToHexString($sha.ComputeHash($payload)).ToLowerInvariant() }
    finally { $sha.Dispose() }
}

$ExePath = Join-Path $InstallRoot "Flydigi Space Station.exe"
$AppDir = Join-Path $InstallRoot "resources\app.asar"
$AssetDir = Join-Path $AppDir ".vite\renderer\main_window\assets"
$RuDir = Join-Path $AppDir ".vite\renderer\main_window\locales\ru"
$VersionRoot = Join-Path $ResourceRoot "Version\5.1.0.13"
$SourceAssets = Join-Path $VersionRoot "assets"
$SourceRu = Join-Path $VersionRoot "locales\ru"
$FuseScript = Join-Path $ResourceRoot "tools\Disable-FSS5-AsarCheck.ps1"

$files = @(
    @{ Source = (Join-Path $SourceAssets "index-CLoJfle1.js"); Destination = (Join-Path $AssetDir "index-CLoJfle1.js") },
    @{ Source = (Join-Path $SourceAssets "XHapticsPage-CTJ4efRf.js"); Destination = (Join-Path $AssetDir "XHapticsPage-CTJ4efRf.js") },
    @{ Source = (Join-Path $SourceAssets "XHapticsPage-BAPphTTC.css"); Destination = (Join-Path $AssetDir "XHapticsPage-BAPphTTC.css") },
    @{ Source = (Join-Path $SourceRu "translation.json"); Destination = (Join-Path $RuDir "translation.json") }
)

try {
    if (-not (Test-Path -LiteralPath $InstallRoot -PathType Container)) { Fail "Не найден каталог установки: $InstallRoot" }
    if (-not (Test-Path -LiteralPath $ExePath -PathType Leaf)) { Fail "Не найден Flydigi Space Station.exe: $ExePath" }
    if (-not (Test-Path -LiteralPath $AppDir -PathType Container)) { Fail "resources\app.asar должен быть распакованным каталогом. Архив app.asar этим установщиком не изменяется." }
    if (-not (Test-Path -LiteralPath $AssetDir -PathType Container)) { Fail "Не найден каталог renderer assets: $AssetDir" }
    if (-not (Test-Path -LiteralPath $FuseScript -PathType Leaf)) { Fail "Не найден скрипт обработки EXE: $FuseScript" }

    foreach ($file in $files) {
        if (-not (Test-Path -LiteralPath $file.Source -PathType Leaf)) { Fail "Не найден исходный файл патча: $($file.Source)" }
    }
    $expectedGitBlobs = @{
        "index-CLoJfle1.js" = @("da71c13967da50070e4e8b103d152c955dce2dc3", "83bdc83721df01a12a30b7dc0f956c4c439f996c")
        "XHapticsPage-CTJ4efRf.js" = @("14f81f103da9cab6c8e02c0df9b1f0ba58047e83", "19ce7cdc02bda85a1064430b3c0f55a449fde461")
        "XHapticsPage-BAPphTTC.css" = @("bc33122ec272b9c11ae0b241a5eadc368074f41b", "b0735b0d84ca2a3e9171a9a074b3d43d2212185d")
    }
    foreach ($file in $files[0..2]) {
        if (-not (Test-Path -LiteralPath $file.Destination -PathType Leaf)) { Fail "Не найден целевой JS/CSS ресурс. Возможно, установлена другая версия или изменились имена файлов: $($file.Destination)" }
        $targetName = Split-Path -Leaf $file.Destination
        $actualBlob = Get-GitBlobSha -Path $file.Destination
        if ($actualBlob -notin $expectedGitBlobs[$targetName]) {
            Fail "Контрольный Git SHA не совпадает для $targetName. Это не исходный или уже пропатченный ресурс версии 5.1.0.13; файл не будет перезаписан."
        }
    }
    if (-not (Test-Path -LiteralPath $RuDir -PathType Container)) {
        New-Item -ItemType Directory -Path $RuDir -Force | Out-Null
    }

    $processName = [IO.Path]::GetFileNameWithoutExtension($ExePath)
    if (Get-Process -Name $processName -ErrorAction SilentlyContinue) { Fail "Полностью закройте Flydigi Space Station перед установкой патча." }

    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Fail "Запустите PowerShell 7 от имени администратора." }

    $pwsh = Get-Command pwsh.exe -ErrorAction SilentlyContinue
    if (-not $pwsh) { Fail "Не найден PowerShell 7 (pwsh.exe)." }

    $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $backupRoot = Join-Path $InstallRoot "FSS5-RU-backup-$stamp"
    New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null

    Write-Host "Подготовка полного патча FSS5 5.1.0.13" -ForegroundColor Cyan
    Write-Host "EXE: $ExePath"
    Write-Host "Ресурсы: $AppDir"
    Write-Host "Резервные копии: $backupRoot"

    Write-Host ([Environment]::NewLine + "Этап 1/2. Обработка Flydigi Space Station.exe...") -ForegroundColor Cyan
    & $pwsh.Source -NoProfile -ExecutionPolicy Bypass -File $FuseScript -ExePath $ExePath
    if ($LASTEXITCODE -ne 0) { Fail "Патч EXE завершился с кодом $LASTEXITCODE. Ресурсы приложения не изменялись." }

    Write-Host ([Environment]::NewLine + "Этап 2/2. Установка русифицированных ресурсов...") -ForegroundColor Cyan
    foreach ($file in $files) {
        $relative = $file.Destination.Substring($AppDir.Length).TrimStart('\')
        $backupPath = Join-Path $backupRoot $relative
        $backupParent = Split-Path -Parent $backupPath
        New-Item -ItemType Directory -Path $backupParent -Force | Out-Null
        if (Test-Path -LiteralPath $file.Destination -PathType Leaf) {
            Copy-Item -LiteralPath $file.Destination -Destination $backupPath -Force
        }
        Copy-Item -LiteralPath $file.Source -Destination $file.Destination -Force
        Write-Host "Установлен: $relative" -ForegroundColor Green
    }

    Write-Host ([Environment]::NewLine + "Проверка установленных файлов...") -ForegroundColor Cyan
    foreach ($file in $files) {
        $sourceHash = (Get-FileHash -LiteralPath $file.Source -Algorithm SHA256).Hash
        $targetHash = (Get-FileHash -LiteralPath $file.Destination -Algorithm SHA256).Hash
        if ($sourceHash -ne $targetHash) { Fail "Контрольная сумма не совпадает после копирования: $($file.Destination)" }
    }

    Write-Host ([Environment]::NewLine + "Патч FSS5 5.1.0.13 установлен.") -ForegroundColor Green
    Write-Host "Изменены: EXE Fuse, основной JS, X-Haptics JS/CSS и ru\translation.json."
    Write-Host "Оригинальные ресурсы сохранены в: $backupRoot"
    Write-Host "Перезапустите Flydigi Space Station."
}
catch {
    Write-Host ([Environment]::NewLine + "ОШИБКА: " + $_.Exception.Message) -ForegroundColor Red
    exit 1
}
