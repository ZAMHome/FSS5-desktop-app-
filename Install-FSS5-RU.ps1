#requires -Version 7.0
<#
.SYNOPSIS
  Applies the complete Russian localization patch to resources\app.asar for FSS5 5.1.0.13.
.DESCRIPTION
  Validates and extracts the ASAR archive, patches the extracted renderer resources,
  rebuilds and verifies a staged ASAR, patches the Electron Fuse in the EXE, then
  atomically replaces the original app.asar. Original EXE and ASAR are backed up.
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

$NodeRuntimeRoot = Join-Path $ResourceRoot "Runtime\Node"
$NodeExe = Join-Path $NodeRuntimeRoot "node.exe"
$AsarPackageJson = Join-Path $NodeRuntimeRoot "node_modules\@electron\asar\package.json"
$AsarCli = $null
if (Test-Path -LiteralPath $AsarPackageJson -PathType Leaf) {
    $asarPackage = Get-Content -LiteralPath $AsarPackageJson -Raw | ConvertFrom-Json
    $asarBin = $asarPackage.bin
    if ($asarBin -is [string]) {
        $asarBinPath = $asarBin
    } else {
        $asarBinProperty = $asarBin.PSObject.Properties["asar"]
        if ($asarBinProperty) { $asarBinPath = [string]$asarBinProperty.Value }
    }
    if (-not [string]::IsNullOrWhiteSpace($asarBinPath)) {
        $AsarCli = Join-Path (Split-Path -Parent $AsarPackageJson) $asarBinPath
    }
}

function Invoke-Asar([string[]]$Arguments) {
    if (-not (Test-Path -LiteralPath $NodeExe -PathType Leaf)) { throw "В комплекте установщика не найден Node.js: $NodeExe" }
    if (-not $AsarCli -or -not (Test-Path -LiteralPath $AsarCli -PathType Leaf)) { throw "Не удалось определить исполняемый файл @electron/asar по package.json." }
    $output = & $NodeExe $AsarCli @Arguments 2>&1
    $code = $LASTEXITCODE
    $text = ($output | ForEach-Object { "$_" }) -join [Environment]::NewLine
    if ($code -ne 0) { throw ("Команда @electron/asar завершилась с кодом {0}. {1}" -f $code, $text) }
    if ($text) { Write-Host $text }
}

$ExePath = Join-Path $InstallRoot "Flydigi Space Station.exe"
$ResourcesDir = Join-Path $InstallRoot "resources"
$AsarPath = Join-Path $ResourcesDir "app.asar"
$VersionRoot = Join-Path $ResourceRoot "Version\5.1.0.13"
$SourceAssets = Join-Path $VersionRoot "assets"
$SourceTranslation = Join-Path $VersionRoot "locales\ru\translation.json"
$FuseScript = Join-Path $ResourceRoot "tools\Disable-FSS5-AsarCheck.ps1"

$assetFiles = @(
    @{ Name = "index-CLoJfle1.js"; Relative = ".vite\renderer\main_window\assets\index-CLoJfle1.js"; Source = (Join-Path $SourceAssets "index-CLoJfle1.js") },
    @{ Name = "i18n-DZBUGHTE.js"; Relative = ".vite\renderer\main_window\assets\i18n-DZBUGHTE.js"; Source = (Join-Path $SourceAssets "i18n-DZBUGHTE.js") },
    @{ Name = "XHapticsPage-CTJ4efRf.js"; Relative = ".vite\renderer\main_window\assets\XHapticsPage-CTJ4efRf.js"; Source = (Join-Path $SourceAssets "XHapticsPage-CTJ4efRf.js") },
    @{ Name = "XHapticsPage-BAPphTTC.css"; Relative = ".vite\renderer\main_window\assets\XHapticsPage-BAPphTTC.css"; Source = (Join-Path $SourceAssets "XHapticsPage-BAPphTTC.css") }
)
$expectedGitBlobs = @{
    "index-CLoJfle1.js" = @("da71c13967da50070e4e8b103d152c955dce2dc3", "83bdc83721df01a12a30b7dc0f956c4c439f996c")
    "XHapticsPage-CTJ4efRf.js" = @("14f81f103da9cab6c8e02c0df9b1f0ba58047e83", "19ce7cdc02bda85a1064430b3c0f55a449fde461")
    "XHapticsPage-BAPphTTC.css" = @("bc33122ec272b9c11ae0b241a5eadc368074f41b", "b0735b0d84ca2a3e9171a9a074b3d43d2212185d")
}

$workRoot = $null
$backupRoot = $null
$asarBackup = $null
$stagedAsar = $null
$archiveReplaced = $false
$fuseStarted = $false

try {
    # Версия приложения проверяется первой. При несовпадении не выполняются никакие изменения.
    $actualVersion = (Get-Item -LiteralPath $ExePath).VersionInfo.FileVersion
    if ([string]::IsNullOrWhiteSpace($actualVersion) -or $actualVersion.Trim() -ne "5.1.0.13") {
        $shownVersion = if ([string]::IsNullOrWhiteSpace($actualVersion)) { "не удалось определить" } else { $actualVersion.Trim() }
        Fail "Несовместимая версия Flydigi Space Station.exe: обнаружена $shownVersion, требуется строго 5.1.0.13. Установка отменена."
    }
    Write-Host "Версия Flydigi Space Station.exe подтверждена: $actualVersion" -ForegroundColor Green

    # Если приложение запущено, предлагаем закрыть его принудительно через отдельное окно.
    $runningProcesses = @(Get-Process -Name "Flydigi Space Station" -ErrorAction SilentlyContinue)
    if ($runningProcesses.Count -gt 0) {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing

        $form = [System.Windows.Forms.Form]::new()
        $form.Text = "Flydigi Space Station запущено"
        $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
        $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
        $form.MaximizeBox = $false
        $form.MinimizeBox = $false
        $form.TopMost = $true
        $form.ClientSize = [System.Drawing.Size]::new(500, 155)

        $label = [System.Windows.Forms.Label]::new()
        $label.Text = "Перед установкой патча необходимо закрыть Flydigi Space Station."
        $label.Location = [System.Drawing.Point]::new(18, 18)
        $label.Size = [System.Drawing.Size]::new(464, 38)
        $label.Font = [System.Drawing.Font]::new("Segoe UI", 9)
        $form.Controls.Add($label)

        $closeButton = [System.Windows.Forms.Button]::new()
        $closeButton.Text = "Закрыть приложение Flydigi Space Station"
        $closeButton.Location = [System.Drawing.Point]::new(18, 78)
        $closeButton.Size = [System.Drawing.Size]::new(330, 38)
        $closeButton.Font = [System.Drawing.Font]::new("Segoe UI", 9)
        $form.Controls.Add($closeButton)

        $cancelButton = [System.Windows.Forms.Button]::new()
        $cancelButton.Text = "Отмена"
        $cancelButton.Location = [System.Drawing.Point]::new(360, 78)
        $cancelButton.Size = [System.Drawing.Size]::new(122, 38)
        $cancelButton.Font = [System.Drawing.Font]::new("Segoe UI", 9)
        $form.Controls.Add($cancelButton)

        $closeButton.Add_Click({
            $closeButton.Enabled = $false
            $cancelButton.Enabled = $false
            $closeButton.Text = "Закрываем приложение..."
            $form.Refresh()

            try {
                # Завершаем все процессы приложения. Процесс может исчезнуть
                # между Get-Process и Stop-Process, поэтому такая гонка не считается ошибкой.
                $currentProcesses = @(Get-Process -Name "Flydigi Space Station" -ErrorAction SilentlyContinue)
                foreach ($process in $currentProcesses) {
                    Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
                }

                # Stop-Process отправляет команду завершения, но Windows может
                # удалять процесс из списка не мгновенно. Ждём фактического выхода.
                $timeout = [Diagnostics.Stopwatch]::StartNew()
                $remainingProcesses = @(Get-Process -Name "Flydigi Space Station" -ErrorAction SilentlyContinue)
                while ($remainingProcesses.Count -gt 0 -and $timeout.Elapsed.TotalSeconds -lt 20) {
                    Start-Sleep -Milliseconds 300
                    $remainingProcesses = @(Get-Process -Name "Flydigi Space Station" -ErrorAction SilentlyContinue)
                }
                $timeout.Stop()

                if ($remainingProcesses.Count -gt 0) {
                    $closeButton.Enabled = $true
                    $cancelButton.Enabled = $true
                    $closeButton.Text = "Повторить закрытие приложения"
                    [System.Windows.Forms.MessageBox]::Show(
                        "Windows не завершила процесс за 20 секунд. Можно повторить попытку или отменить установку.",
                        "Приложение ещё работает",
                        [System.Windows.Forms.MessageBoxButtons]::OK,
                        [System.Windows.Forms.MessageBoxIcon]::Warning
                    ) | Out-Null
                    return
                }

                $form.DialogResult = [System.Windows.Forms.DialogResult]::OK
                $form.Close()
            }
            catch {
                $closeButton.Enabled = $true
                $cancelButton.Enabled = $true
                $closeButton.Text = "Повторить закрытие приложения"
                [System.Windows.Forms.MessageBox]::Show(
                    ("Не удалось закрыть Flydigi Space Station: " + $_.Exception.Message),
                    "Ошибка",
                    [System.Windows.Forms.MessageBoxButtons]::OK,
                    [System.Windows.Forms.MessageBoxIcon]::Error
                ) | Out-Null
            }
        })

        $cancelButton.Add_Click({
            $form.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
            $form.Close()
        })
        $form.AcceptButton = $closeButton
        $form.CancelButton = $cancelButton

        $dialogResult = $form.ShowDialog()
        $form.Dispose()
        if ($dialogResult -ne [System.Windows.Forms.DialogResult]::OK) {
            Fail "Установка отменена пользователем. Flydigi Space Station не был закрыт."
        }
        if (Get-Process -Name "Flydigi Space Station" -ErrorAction SilentlyContinue) {
            Fail "Flydigi Space Station всё ещё запущено. Установка отменена."
        }
        Write-Host "Flydigi Space Station закрыто." -ForegroundColor Green
    }

    if ($PSVersionTable.PSVersion.Major -lt 7) { Fail "Требуется PowerShell 7 или новее." }
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Fail "Запустите PowerShell 7 от имени администратора." }
    if (-not (Test-Path -LiteralPath $InstallRoot -PathType Container)) { Fail "Не найден каталог установки: $InstallRoot" }
    if (-not (Test-Path -LiteralPath $ExePath -PathType Leaf)) { Fail "Не найден EXE: $ExePath" }
    if (-not (Test-Path -LiteralPath $AsarPath -PathType Leaf)) { Fail "Не найден архив app.asar: $AsarPath" }
    if (-not (Test-Path -LiteralPath $FuseScript -PathType Leaf)) { Fail "Не найден скрипт обработки EXE: $FuseScript" }
    if (-not (Test-Path -LiteralPath $SourceTranslation -PathType Leaf)) { Fail "Не найден translation.json: $SourceTranslation" }
    foreach ($asset in $assetFiles) {
        if (-not (Test-Path -LiteralPath $asset.Source -PathType Leaf)) { Fail "Не найден исходный файл патча: $($asset.Source)" }
    }
    if (-not (Test-Path -LiteralPath $NodeExe -PathType Leaf)) { Fail "В комплекте установщика отсутствует Node.js." }
    if (-not $AsarCli -or -not (Test-Path -LiteralPath $AsarCli -PathType Leaf)) { Fail "В комплекте установщика отсутствует исполняемый файл @electron/asar." }
    $pwsh = Get-Command pwsh.exe -ErrorAction SilentlyContinue
    if (-not $pwsh) { Fail "Не найден PowerShell 7 (pwsh.exe)." }

    $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $backupRoot = Join-Path $InstallRoot "FSS5-RU-backup-$stamp"
    New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
    $exeBackup = Join-Path $backupRoot "Flydigi Space Station.exe"
    $asarBackup = Join-Path $backupRoot "app.asar"
    Copy-Item -LiteralPath $ExePath -Destination $exeBackup
    Copy-Item -LiteralPath $AsarPath -Destination $asarBackup

    $workRoot = Join-Path ([IO.Path]::GetTempPath()) ("FSS5-RU-" + [guid]::NewGuid().ToString("N"))
    $extractDir = Join-Path $workRoot "extracted"
    $verifyDir = Join-Path $workRoot "verify"
    $stagedAsar = Join-Path $ResourcesDir "app.asar.fss5ru.tmp"
    New-Item -ItemType Directory -Path $workRoot -Force | Out-Null

    Write-Host "Этап 1/5. Проверка и распаковка app.asar..." -ForegroundColor Cyan
    Invoke-Asar -Arguments @("extract", $AsarPath, $extractDir)

    Write-Host "Этап 2/5. Проверка наличия ресурсов для замены..." -ForegroundColor Cyan
    foreach ($asset in $assetFiles) {
        $target = Join-Path $extractDir $asset.Relative
        if (-not (Test-Path -LiteralPath $target -PathType Leaf)) { Fail "Внутри app.asar не найден ресурс: $($asset.Relative)" }
    }

    Write-Host "Этап 3/5. Внесение русификации в распакованные ресурсы..." -ForegroundColor Cyan
    foreach ($asset in $assetFiles) {
        $target = Join-Path $extractDir $asset.Relative
        Copy-Item -LiteralPath $asset.Source -Destination $target -Force
        Write-Host "Подготовлен: $($asset.Relative)" -ForegroundColor Green
    }
    $ruDir = Join-Path $extractDir ".vite\renderer\main_window\locales\ru"
    New-Item -ItemType Directory -Path $ruDir -Force | Out-Null
    Copy-Item -LiteralPath $SourceTranslation -Destination (Join-Path $ruDir "translation.json") -Force

    Write-Host "Этап 4/5. Сборка и проверка нового app.asar..." -ForegroundColor Cyan
    Invoke-Asar -Arguments @("pack", $extractDir, $stagedAsar)
    Invoke-Asar -Arguments @("extract", $stagedAsar, $verifyDir)
    foreach ($asset in $assetFiles) {
        $verified = Join-Path $verifyDir $asset.Relative
        if (-not (Test-Path -LiteralPath $verified -PathType Leaf)) { Fail "Проверка собранного архива: отсутствует $($asset.Relative)" }
        $sourceHash = (Get-FileHash -LiteralPath $asset.Source -Algorithm SHA256).Hash
        $resultHash = (Get-FileHash -LiteralPath $verified -Algorithm SHA256).Hash
        if ($sourceHash -ne $resultHash) { Fail "Проверка собранного архива не пройдена: $($asset.Name)" }
    }
    $verifiedTranslation = Join-Path $verifyDir ".vite\renderer\main_window\locales\ru\translation.json"
    if (-not (Test-Path -LiteralPath $verifiedTranslation -PathType Leaf)) { Fail "В собранном архиве отсутствует locales/ru/translation.json." }
    $translationHash = (Get-FileHash -LiteralPath $SourceTranslation -Algorithm SHA256).Hash
    if ($translationHash -ne (Get-FileHash -LiteralPath $verifiedTranslation -Algorithm SHA256).Hash) { Fail "Проверка translation.json не пройдена." }

    Write-Host "Этап 5/5. Патч EXE и замена app.asar..." -ForegroundColor Cyan
    $fuseStarted = $true
    & $pwsh.Source -NoProfile -ExecutionPolicy Bypass -File $FuseScript -ExePath $ExePath
    if ($LASTEXITCODE -ne 0) { Fail "Патч EXE завершился с кодом $LASTEXITCODE. Исходный app.asar сохранён." }

    if (Test-Path -LiteralPath $stagedAsar) {
        Move-Item -LiteralPath $stagedAsar -Destination $AsarPath -Force
        $archiveReplaced = $true
    } else {
        Fail "Не найден собранный временный app.asar."
    }

    Write-Host ([Environment]::NewLine + "Патч FSS5 5.1.0.13 успешно собран и установлен в resources\app.asar.") -ForegroundColor Green
    Write-Host "Резервная копия EXE и исходного app.asar: $backupRoot"
    Write-Host "Перезапустите Flydigi Space Station."
}
catch {
    if ($fuseStarted -and $exeBackup -and (Test-Path -LiteralPath $exeBackup)) {
        try { Copy-Item -LiteralPath $exeBackup -Destination $ExePath -Force } catch { Write-Host ("Не удалось автоматически восстановить EXE: " + $_.Exception.Message) -ForegroundColor Red }
    }
    if ($archiveReplaced -and $asarBackup -and (Test-Path -LiteralPath $asarBackup)) {
        try { Copy-Item -LiteralPath $asarBackup -Destination $AsarPath -Force } catch { Write-Host ("Не удалось автоматически восстановить app.asar: " + $_.Exception.Message) -ForegroundColor Red }
    }
    Write-Host ([Environment]::NewLine + "ОШИБКА: " + $_.Exception.Message) -ForegroundColor Red
    if ($backupRoot) { Write-Host "Резервные копии: $backupRoot" }
    exit 1
}
finally {
    if ($workRoot -and (Test-Path -LiteralPath $workRoot)) {
        Remove-Item -LiteralPath $workRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    if ($stagedAsar -and (Test-Path -LiteralPath $stagedAsar)) {
        Remove-Item -LiteralPath $stagedAsar -Force -ErrorAction SilentlyContinue
    }
}
