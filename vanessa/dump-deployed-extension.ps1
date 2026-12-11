# dump-deployed-extension.ps1 — выгружает применённое в базе расширение в XML,
# чтобы сравнить модуль приложения с исходником проекта (src\Configuration\ManagedApplicationModule.bsl).
# Результат: build\deployed\... + лог build\run.log

$V8DESIGNER = "C:\Program Files\1cv8\8.3.27.1719\bin\1cv8.exe"
$PROJECT    = "C:\luponos\edt\EC_UT_114_git\УТ_ЕС_11_4_ПереоценкаТоваров"
$CONN       = 'Srvr="192.168.1.3:1640";Ref="dev_itc5";'
$IBUSER     = "ЛупоносДВ"
$IBPWD      = "135790"
$EXT        = "УТ_ЕС_11_4_ПереоценкаТоваров"

$buildDir = Join-Path $PROJECT "build"
$dir      = Join-Path $buildDir "deployed"
$log      = Join-Path $buildDir "dump-deployed.log"

if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }
New-Item -ItemType Directory -Path $dir | Out-Null
if (Test-Path $log) { Remove-Item $log -Force }

$runLog = Join-Path $buildDir "run.log"
if (Test-Path $runLog) { Remove-Item $runLog -Force }
Start-Transcript -Path $runLog -Force | Out-Null

Write-Host "Выгрузка расширения $EXT из dev_itc5 в $dir ..."

& $V8DESIGNER DESIGNER /N"$IBUSER" /P"$IBPWD" /IBConnectionString $CONN `
    /DumpConfigToFiles"$dir" -Extension $EXT `
    /Out $log 2>&1 | Tee-Object -FilePath $runLog -Append | Out-Host

$files = @(Get-ChildItem $dir -Recurse -File -ErrorAction SilentlyContinue)
Write-Host ("Выгружено файлов: {0}" -f $files.Count)

$mod = Join-Path $dir "Ext\ManagedApplicationModule.bsl"
if (Test-Path $mod) {
    Write-Host "----- модуль приложения ИЗ БАЗЫ -----"
    Get-Content $mod -Encoding UTF8 | Out-Host
    Write-Host "----- конец -----"
}
else {
    Write-Host "Модуль приложения не найден: $mod"
    if (Test-Path $log) {
        Write-Host "----- лог выгрузки -----"
        Get-Content $log -Encoding UTF8 | Out-Host
        Write-Host "----- конец лога -----"
    }
}

Write-Host ""
Write-Host "Каталог: $dir"
Write-Host "Лог:     $runLog"

Stop-Transcript | Out-Null
