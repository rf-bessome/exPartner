# deploy-extension.ps1 — развёртывание расширения УТ_ЕС_11_4_ПереоценкаТоваров в dev_itc5
# Контракт пакетного режима 1cv8 для расширений:
#   -Extension передаётся ОТДЕЛЬНЫМ аргументом (не -ExtensionИмя);
#   /LoadConfigFromFiles и /UpdateDBCfg — РАЗНЫМИ вызовами (объединять нельзя);
#   факт применения проверяется /DumpDBCfg -Extension.
# Источник — Designer-XML выгрузка расширения (каталог -XmlDir).
#
# ВАЖНО: каталог XML получается из EDT ОДИН раз:
#   проект расширения -> Конфигурация -> Выгрузить конфигурацию в файлы -> XML -> $XmlDir
#   (встроенный экспорт этого проекта-расширения в XML недоступен, поэтому шаг ручной).

param(
    [string]$XmlDir = "C:\luponos\edt\EC_UT_114_git\УТ_ЕС_11_4_ПереоценкаТоваров\build\ext-xml"
)

$V8BIN   = "C:\Program Files\1cv8\8.3.27.1719\bin\1cv8.exe"   # DESIGNER (не 1cv8c.exe)
$PROJECT = "C:\luponos\edt\EC_UT_114_git\УТ_ЕС_11_4_ПереоценкаТоваров"
$CONN    = 'Srvr="192.168.1.3:1640";Ref="dev_itc5";'
$EXT     = "УТ_ЕС_11_4_ПереоценкаТоваров"

$build    = Join-Path $PROJECT "build"
if (-not (Test-Path $build)) { New-Item -ItemType Directory -Path $build | Out-Null }
$loadLog  = Join-Path $build "deploy-load.log"
$updLog   = Join-Path $build "deploy-update.log"
$checkLog = Join-Path $build "deploy-check.log"
$dump     = Join-Path $build "deploy-check.cfe"

if (-not (Test-Path $XmlDir)) {
    Write-Host "НЕ НАЙДЕН каталог XML-выгрузки: $XmlDir"
    Write-Host "Выгрузите расширение в файлы из EDT: проект расширения -> Конфигурация -> Выгрузить конфигурацию в файлы -> XML -> $XmlDir"
    exit 1
}

Write-Host "1/3 Загрузка расширения из XML в конфигурацию ИБ..."
& $V8BIN DESIGNER /N'ЛупоносДВ' /P'135790' /IBConnectionString $CONN `
    /LoadConfigFromFiles"$XmlDir" -Extension $EXT `
    /Out $loadLog

Write-Host "2/3 Применение к конфигурации БД (отдельный вызов)..."
& $V8BIN DESIGNER /N'ЛупоносДВ' /P'135790' /IBConnectionString $CONN `
    /UpdateDBCfg -Extension $EXT `
    /Out $updLog

Write-Host "3/3 Проверка применения (DumpDBCfg -Extension)..."
if (Test-Path $dump) { Remove-Item $dump -Force }
& $V8BIN DESIGNER /N'ЛупоносДВ' /P'135790' /IBConnectionString $CONN `
    /DumpDBCfg"$dump" -Extension $EXT `
    /Out $checkLog

if ((Test-Path $dump) -and ((Get-Item $dump).Length -gt 0)) {
    Write-Host "OK: расширение применено в dev_itc5. Проверка: $dump ($((Get-Item $dump).Length) байт)"
} else {
    Write-Host "ОШИБКА: проверка не прошла. Смотрите логи: $loadLog / $updLog / $checkLog"
    exit 2
}
