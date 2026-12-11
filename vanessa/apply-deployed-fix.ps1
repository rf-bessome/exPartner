# apply-deployed-fix.ps1 — применяет исправленное расширение из build\deployed в dev_itc5
# и сразу прогоняет дымовой набор.
#
# Контракт пакетного режима для расширений:
#   -Extension отдельным аргументом; LoadConfigFromFiles и UpdateDBCfg — РАЗНЫМИ вызовами;
#   факт применения проверяется DumpDBCfg -Extension (непустой .cfe).

$V8DESIGNER = "C:\Program Files\1cv8\8.3.27.1719\bin\1cv8.exe"
$PROJECT    = "C:\luponos\edt\EC_UT_114_git\УТ_ЕС_11_4_ПереоценкаТоваров"
$CONN       = 'Srvr="192.168.1.3:1640";Ref="dev_itc5";'
$IBUSER     = "ЛупоносДВ"
$IBPWD      = "135790"
$EXT        = "УТ_ЕС_11_4_ПереоценкаТоваров"

$buildDir = Join-Path $PROJECT "build"
$xmlDir   = Join-Path $buildDir "deployed"
$applyLog = Join-Path $buildDir "apply.log"
$loadLog  = Join-Path $buildDir "apply-load.log"
$updLog   = Join-Path $buildDir "apply-update.log"
$checkLog = Join-Path $buildDir "apply-check.log"
$cfe      = Join-Path $buildDir "apply-check.cfe"

foreach ($f in @($applyLog, $loadLog, $updLog, $checkLog, $cfe)) {
    if (Test-Path $f) { Remove-Item $f -Force }
}

if (-not (Test-Path $xmlDir)) {
    Write-Host "НЕТ каталога XML-выгрузки: $xmlDir (сначала dump-deployed-extension.ps1)"
    exit 1
}

Write-Host "0/3 Перенос актуальных модулей из src в XML-выгрузку..."

$srcDir = Join-Path $PROJECT "src"
$syncPairs = @(
    @{ From = "Configuration\ManagedApplicationModule.bsl"; To = "Ext\ManagedApplicationModule.bsl" },
    @{ From = "CommonModules\_ПереоценкаСервер\Module.bsl";    To = "CommonModules\_ПереоценкаСервер\Ext\Module.bsl" },
    @{ From = "CommonModules\_ТестыПереоценкиСервер\Module.bsl"; To = "CommonModules\_ТестыПереоценкиСервер\Ext\Module.bsl" }
)

foreach ($pair in $syncPairs) {
    $from = Join-Path $srcDir $pair.From
    $to   = Join-Path $xmlDir $pair.To
    if (-not (Test-Path $from)) { Write-Host "  нет модуля: $from"; continue }
    $text = [System.IO.File]::ReadAllText($from)
    $text = $text -replace "`r?`n", "`r`n"
    [System.IO.File]::WriteAllText($to, $text, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host ("  обновлён {0}" -f $pair.To)
}

Write-Host "1/3 Загрузка расширения из XML в конфигурацию ИБ..."

& $V8DESIGNER DESIGNER /N"$IBUSER" /P"$IBPWD" /IBConnectionString $CONN `
    /LoadConfigFromFiles"$xmlDir" -Extension $EXT `
    /Out $loadLog 2>&1 | Tee-Object -FilePath $applyLog -Append | Out-Host

Write-Host "2/3 Применение к конфигурации БД (отдельный вызов)..."

& $V8DESIGNER DESIGNER /N"$IBUSER" /P"$IBPWD" /IBConnectionString $CONN `
    /UpdateDBCfg -Extension $EXT `
    /Out $updLog 2>&1 | Tee-Object -FilePath $applyLog -Append | Out-Host

Write-Host "3/3 Проверка применения (DumpDBCfg -Extension)..."

& $V8DESIGNER DESIGNER /N"$IBUSER" /P"$IBPWD" /IBConnectionString $CONN `
    /DumpDBCfg"$cfe" -Extension $EXT `
    /Out $checkLog 2>&1 | Tee-Object -FilePath $applyLog -Append | Out-Host

if ((Test-Path $cfe) -and ((Get-Item $cfe).Length -gt 0)) {
    Write-Host ("OK: расширение применено, выгрузка {0} байт" -f (Get-Item $cfe).Length)
}
else {
    Write-Host "ОШИБКА: применение не подтверждено. Логи: apply-load.log / apply-update.log / apply-check.log"
    Get-Content $loadLog -Encoding UTF8 -ErrorAction SilentlyContinue | Out-Host
    Get-Content $updLog  -Encoding UTF8 -ErrorAction SilentlyContinue | Out-Host
    Get-Content $checkLog -Encoding UTF8 -ErrorAction SilentlyContinue | Out-Host
    exit 2
}

Write-Host ""
Write-Host "Прогон дымового набора..."
& (Join-Path $PROJECT "start1c.ps1")
