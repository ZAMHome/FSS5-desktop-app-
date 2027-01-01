param(
    [ValidateSet('Install','Restore','Verify')][string]$Mode = 'Install',
    [string]$InstallDirectory,
    [switch]$NoLaunch
)
$ErrorActionPreference = 'Stop'
$manifest = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'delta.json') -Raw | ConvertFrom-Json
if ($manifest.version -ne '5.1.0.13') { throw 'Unexpected patch version.' }
$expectedPaths = @('resources/app.asar','Flydigi Space Station.exe')
if ($manifest.files.Count -ne 2 -or @(Compare-Object $expectedPaths @($manifest.files | ForEach-Object {$_.path})).Count -ne 0) { throw 'Unexpected patch file list.' }

if (-not $InstallDirectory) {
    $entries = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue
    $entry = $entries | Where-Object { $_.DisplayName -eq 'Flydigi Space Station 5.1.0.13' -and $_.InstallLocation } | Select-Object -First 1
    if ($entry) { $InstallDirectory = $entry.InstallLocation }
    else { $InstallDirectory = Join-Path $env:ProgramFiles 'Flydigi Space Station' }
    if (-not (Test-Path -LiteralPath (Join-Path $InstallDirectory 'Flydigi Space Station.exe'))) {
        $InstallDirectory = Read-Host 'Enter the Flydigi Space Station installation folder'
    }
}
$root = (Resolve-Path -LiteralPath $InstallDirectory).Path
$backup = Join-Path $root 'ru-backup-5.1.0.13'
$exe = Join-Path $root 'Flydigi Space Station.exe'

function File-Hash([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }
function Get-BackupPath($File) { Join-Path $backup ([IO.Path]::GetFileName($File.path)) }
function Assert-Hash([string]$Path,[string]$Expected) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf) -or (File-Hash $Path) -ne $Expected) { throw "File verification failed: $Path" }
}
function Copy-Retry([string]$From,[string]$To) {
    for ($i=0; $i -lt 8; $i++) {
        try { Copy-Item -LiteralPath $From -Destination $To -Force; return }
        catch { if ($i -eq 7) { throw }; Start-Sleep -Seconds 2 }
    }
}
function Stop-SpaceStation {
    Get-Process -Name 'Flydigi Space Station' -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe } | Stop-Process -Force
    Start-Sleep -Seconds 3
}
function Launch-SpaceStation {
    if (-not $NoLaunch) { Start-Process -FilePath $exe -WorkingDirectory $root }
}
function Write-Delta($File,[string]$From,[string]$To) {
    $inputFile = [IO.File]::OpenRead($From)
    try {
        $outputFile = [IO.File]::Open($To,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try {
            $buffer = New-Object byte[] 1048576
            foreach ($op in $File.operations) {
                if ($null -ne $op.copy) {
                    $offset = [long]$op.copy; $remaining = [long]$op.length
                    if ($offset -lt 0 -or $remaining -le 0 -or $offset+$remaining -gt $inputFile.Length) { throw 'Invalid patch copy operation.' }
                    $inputFile.Position = $offset
                    while ($remaining -gt 0) {
                        $amount = [int][Math]::Min($buffer.Length,$remaining)
                        $read = $inputFile.Read($buffer,0,$amount)
                        if ($read -le 0) { throw 'Unexpected end of original file.' }
                        $outputFile.Write($buffer,0,$read)
                        $remaining -= $read
                    }
                } elseif ($null -ne $op.data) {
                    $literal = [Convert]::FromBase64String($op.data)
                    $outputFile.Write($literal,0,$literal.Length)
                } else { throw 'Unknown patch operation.' }
            }
            if ($outputFile.Length -ne [long]$File.size) { throw 'Incorrect output file length.' }
        } finally { $outputFile.Dispose() }
    } finally { $inputFile.Dispose() }
    Assert-Hash $To $File.translatedHash
}

if ($Mode -eq 'Restore') {
    foreach ($file in $manifest.files) {
        Assert-Hash (Get-BackupPath $file) $file.originalHash
        $installed = Join-Path $root $file.path
        if ((File-Hash $installed) -notin @($file.originalHash,$file.translatedHash)) { throw 'The program was updated or changed. Restore was cancelled to protect the newer installation.' }
    }
    Stop-SpaceStation
    foreach ($file in $manifest.files) {
        $installed = Join-Path $root $file.path
        Copy-Retry (Get-BackupPath $file) $installed
        Assert-Hash $installed $file.originalHash
    }
    Launch-SpaceStation
    Write-Host 'Original Flydigi Space Station 5.1.0.13 restored.' -ForegroundColor Green
    return
}

$alreadyTranslated = $true
foreach ($file in $manifest.files) {
    $installed = Join-Path $root $file.path
    $hash = File-Hash $installed
    if ($hash -ne $file.translatedHash) { $alreadyTranslated = $false }
    if ($hash -notin @($file.originalHash,$file.translatedHash)) { throw 'Incompatible version or modified installation. This patch requires the original Flydigi Space Station 5.1.0.13.' }
}
if ($alreadyTranslated -and $Mode -eq 'Install') {
    Write-Host 'The current Russian translation is already installed.' -ForegroundColor Green
    return
}

$stage = Join-Path ([IO.Path]::GetTempPath()) ('Flydigi-Russian-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
try {
    foreach ($file in $manifest.files) {
        $from = Join-Path $root $file.path
        if ((File-Hash $from) -ne $file.originalHash) { $from = Get-BackupPath $file }
        Assert-Hash $from $file.originalHash
        Write-Host ('Preparing ' + $file.path + '...')
        Write-Delta $file $from (Join-Path $stage ([IO.Path]::GetFileName($file.path)))
    }
    if ($Mode -eq 'Verify') {
        Write-Host 'Patch verification succeeded. Installation files were not changed.' -ForegroundColor Green
        return
    }

    if (-not (Test-Path -LiteralPath $backup)) { New-Item -ItemType Directory -Path $backup | Out-Null }
    foreach ($file in $manifest.files) {
        $destination = Get-BackupPath $file
        if (-not (Test-Path -LiteralPath $destination)) {
            $installed = Join-Path $root $file.path
            Assert-Hash $installed $file.originalHash
            Copy-Retry $installed $destination
        }
        Assert-Hash $destination $file.originalHash
    }
    Stop-SpaceStation
    try {
        foreach ($file in $manifest.files) {
            $installed = Join-Path $root $file.path
            Copy-Retry (Join-Path $stage ([IO.Path]::GetFileName($file.path))) $installed
            Assert-Hash $installed $file.translatedHash
        }
    } catch {
        Write-Warning 'Installation failed. Restoring the verified original files.'
        foreach ($file in $manifest.files) { Copy-Retry (Get-BackupPath $file) (Join-Path $root $file.path) }
        throw
    }
    Launch-SpaceStation
    Write-Host 'Russian localization installed. Choose Russian in Settings > Language if necessary.' -ForegroundColor Green
} finally {
    # The unique temporary directory contains only exactly these generated files.
    foreach ($file in $manifest.files) {
        $tempFile = Join-Path $stage ([IO.Path]::GetFileName($file.path))
        if (Test-Path -LiteralPath $tempFile) { Remove-Item -LiteralPath $tempFile -Force }
    }
    Remove-Item -LiteralPath $stage -Force
}

