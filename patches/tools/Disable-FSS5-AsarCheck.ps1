#Requires -Version 7.0
#Requires -RunAsAdministrator

$ErrorActionPreference = "Stop"

# ============================================================
# Flydigi Space Station 5 - ASAR Integrity Check Disabler
# Автор: ZAMHome
# ============================================================

$root   = "C:\Program Files\Flydigi Space Station"
$exe    = Join-Path $root "Flydigi Space Station.exe"
$backup = "$exe.original"

function Invoke-FuseRead {
    $output = & npx --yes @electron/fuses read --app $exe 2>&1
    $exitCode = $LASTEXITCODE
    $text = ($output | Out-String)
    if ($exitCode -ne 0) {
        $text | Write-Host
        throw "Не удалось прочитать Electron Fuse."
    }
    return $text
}

Write-Host ""
Write-Host "============================================" -ForegroundColor Cyan
Write-Host " Flydigi Space Station - ASAR Check" -ForegroundColor Cyan
Write-Host " Отключение проверки целостности ASAR" -ForegroundColor Cyan
Write-Host " Привет от ZAMHome ✌" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan
Write-Host ""

if (!(Test-Path -LiteralPath $exe)) {
    throw "Не найден файл: $exe"
}

$running = Get-Process -Name "Flydigi Space Station" -ErrorAction SilentlyContinue
if ($running) {
    throw "Сначала полностью закрой Flydigi Space Station и повтори запуск скрипта."
}

if (!(Get-Command npx -ErrorAction SilentlyContinue)) {
    throw "Не найден npx. Установи Node.js с npm и повтори запуск."
}

# Создаём резервную копию только один раз, не перезаписывая оригинал.
if (!(Test-Path -LiteralPath $backup)) {
    Copy-Item -LiteralPath $exe -Destination $backup
    Write-Host "[OK] Создана резервная копия оригинального EXE." -ForegroundColor Green
}
else {
    Write-Host "[INFO] Резервная копия уже существует." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "[1/3] Проверка текущих настроек Electron Fuse..." -ForegroundColor Cyan

$readText = Invoke-FuseRead
Write-Host $readText

# Важно: сначала преобразуем весь вывод в одну строку.
# Оператор -match тогда проверяет весь текст, а не массив строк.
if ($readText -match '(?m)^\s*EnableEmbeddedAsarIntegrityValidation\s+is\s+Disabled\s*$') {
    Write-Host ""
    Write-Host "[OK] Проверка ASAR уже отключена." -ForegroundColor Green
    Read-Host "Нажми Enter для выхода"
    exit 0
}

if ($readText -notmatch '(?m)^\s*EnableEmbeddedAsarIntegrityValidation\s+is\s+Enabled\s*$') {
    throw "Не удалось определить состояние EnableEmbeddedAsarIntegrityValidation. Вывод npx приведён выше."
}

Write-Host ""
Write-Host "[2/3] Отключение проверки целостности ASAR..." -ForegroundColor Cyan

& npx --yes @electron/fuses write --app $exe EnableEmbeddedAsarIntegrityValidation=off
if ($LASTEXITCODE -ne 0) {
    throw "Ошибка изменения Electron Fuse."
}

Write-Host ""
Write-Host "[3/3] Проверка результата..." -ForegroundColor Cyan

$verifyText = Invoke-FuseRead
Write-Host $verifyText

if ($verifyText -notmatch '(?m)^\s*EnableEmbeddedAsarIntegrityValidation\s+is\s+Disabled\s*$') {
    throw "Проверка ASAR не отключена!"
}

if ($verifyText -notmatch '(?m)^\s*OnlyLoadAppFromAsar\s+is\s+Enabled\s*$') {
    throw "Внимание: состояние OnlyLoadAppFromAsar отличается от ожидаемого."
}

Write-Host ""
Write-Host "============================================" -ForegroundColor Green
Write-Host " ГОТОВО! Проверка ASAR отключена." -ForegroundColor Green
Write-Host " Остальные Fuse сохранены." -ForegroundColor Green
Write-Host "============================================" -ForegroundColor Green
Write-Host ""
Write-Host "Теперь можно изменять и перепаковывать app.asar."
Write-Host ""
Read-Host "Нажми Enter для выхода"
