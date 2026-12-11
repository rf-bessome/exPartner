# start1c.ps1 — полностью автоматический прогон дымового набора.
# Клиенты запускаются через Start-Process и снимаются по таймауту:
# окна не остаются открытыми, закрывать вручную ничего не нужно.
#
# Шаг 1: серверный BSL-набор -> build\bsl-out.txt, build\reports\smoke-junit.xml
# Шаг 2: Vanessa (UI)         -> build\va-out.txt
# Полный вывод обоих шагов   -> build\run.log

$V8BIN   = "C:\Program Files\1cv8\8.3.27.1719\bin\1cv8c.exe"
$PROJECT = "C:\luponos\edt\EC_UT_114_git\УТ_ЕС_11_4_ПереоценкаТоваров"
$VANESSA = "C:\luponos\1c-smoke-project"
$SERV    = "192.168.1.3:1640\dev_itc5"
$IBUSER  = "ЛупоносДВ"
$IBPWD   = "135790"

$BSL_TIMEOUT_SEC = 600
$VA_TIMEOUT_SEC  = 1800

function ConvertFrom-SmokeLog {
    param([string]$LogPath, [string]$ReportPath)

    $cases  = @()
    $total  = 0
    $failed = 0

    if (Test-Path $LogPath) {
        $text = [System.IO.File]::ReadAllText($LogPath, [System.Text.Encoding]::UTF8)
        if ($text.Contains([char]0xFFFD)) {
            $text = [System.IO.File]::ReadAllText($LogPath, [System.Text.Encoding]::Default)
        }
        foreach ($line in ($text -split "`r?`n")) {
            $t = $line.Trim()
            if ($t -match '^(OK|FAIL)\s+(.+?)\s+[—–-]\s*(.*)$') {
                $cases += [pscustomobject]@{ Name = $Matches[2]; Ok = ($Matches[1] -eq 'OK'); Message = $Matches[3] }
            }
            elseif ($t -match 'Итого:\s*всего\s+(\d+),\s*провалено\s+(\d+)') {
                $total  = [int]$Matches[1]
                $failed = [int]$Matches[2]
            }
        }
    }

    if ($cases.Count -eq 0) {
        $cases += [pscustomobject]@{
            Name    = 'BSL-набор «Переоценка товаров»'
            Ok      = $false
            Message = "Вердиктов в логе нет. Лог: $LogPath"
        }
    }

    $failCount = @($cases | Where-Object { -not $_.Ok }).Count
    if ($failed -eq 0) { $failed = $failCount }
    if ($total -eq 0)  { $total  = $cases.Count }

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('<?xml version="1.0" encoding="UTF-8"?>')
    [void]$sb.AppendLine("<testsuite name=`"Переоценка товаров. Дымовые тесты`" tests=`"$total`" failures=`"$failed`" errors=`"0`">")
    foreach ($c in $cases) {
        $name = [System.Security.SecurityElement]::Escape($c.Name)
        $msg  = [System.Security.SecurityElement]::Escape($c.Message)
        [void]$sb.AppendLine("  <testcase classname=`"Переоценка товаров`" name=`"$name`">")
        if ($c.Ok) { [void]$sb.AppendLine("    <system-out>$msg</system-out>") }
        else       { [void]$sb.AppendLine("    <failure message=`"$msg`">$msg</failure>") }
        [void]$sb.AppendLine('  </testcase>')
    }
    [void]$sb.AppendLine('</testsuite>')

    [System.IO.File]::WriteAllText($ReportPath, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
}

function Start-Client {
    param([string[]]$Arguments, [int]$TimeoutSec, [string]$Title)

    $proc = Start-Process -FilePath $V8BIN -ArgumentList $Arguments -PassThru
    if ($proc.WaitForExit($TimeoutSec * 1000)) {
        Write-Host ("    {0}: завершился сам (pid {1})" -f $Title, $proc.Id)
        return $proc
    }

    Write-Host ("    {0}: не завершился за {1} c — снимаю принудительно" -f $Title, $TimeoutSec)
    try { $proc.Kill() } catch { }
    return $proc
}

$buildDir   = Join-Path $PROJECT "build"
$reportsDir = Join-Path $buildDir "reports"
foreach ($d in @($buildDir, $reportsDir)) {
    if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d | Out-Null }
}

$runLog = Join-Path $buildDir "run.log"
if (Test-Path $runLog) { Remove-Item $runLog -Force }
Start-Transcript -Path $runLog -Force | Out-Null

$bslOut = Join-Path $buildDir "bsl-out.txt"
$bslStd = Join-Path $buildDir "bsl-stdout.txt"
$junit  = Join-Path $reportsDir "smoke-junit.xml"
foreach ($f in @($bslOut, $bslStd, $junit)) { if (Test-Path $f) { Remove-Item $f -Force } }

# --- Шаг 1. Серверный BSL-набор ---
# Result= — путь для ПЛОСКОГО текста вердиктов (его пишет модуль управляемого приложения).
# JUnit всегда собирает скрипт: приложение XML не пишет.
Write-Host "1/2 BSL-набор: «Ввод остатков», приход, регистры переоценки..."

Start-Client -Title "BSL-набор" -TimeoutSec $BSL_TIMEOUT_SEC -Arguments @(
    "ENTERPRISE", "/S$SERV", "/N$IBUSER", "/P$IBPWD",
    "/CRunSmokeTests=1;Result=$bslOut",
    "/Out$bslStd") | Out-Null

$logSource = $bslStd
if ((Test-Path $bslOut) -and ((Get-Item $bslOut).Length -gt 0)) { $logSource = $bslOut }
elseif (-not (Test-Path $logSource)) { $logSource = $bslOut }

ConvertFrom-SmokeLog -LogPath $logSource -ReportPath $junit

$suite = [xml][System.IO.File]::ReadAllText($junit)
Write-Host ("    отчёт: {0} (tests={1}, failures={2})" -f $junit, $suite.testsuite.tests, $suite.testsuite.failures)
Write-Host ("    лог вердиктов: {0}" -f $logSource)

# --- Шаг 2. Vanessa (UI) ---
$vaEpfDir  = Join-Path $VANESSA "tools\VA"
$srcParams = Join-Path $PROJECT "tools\JSON\VAParams.json"
if (Test-Path $srcParams) { Copy-Item $srcParams (Join-Path $vaEpfDir "VAParams.json") -Force }

$epf = Join-Path $vaEpfDir "vanessa-automation-single.epf"
$out = Join-Path $buildDir "va-out.txt"
if (Test-Path $out) { Remove-Item $out -Force }

Write-Host "2/2 Vanessa (UI-сценарии)..."

$client = Start-Process -FilePath $V8BIN -PassThru -ArgumentList @(
    "/TESTCLIENT", "/S$SERV", "/N$IBUSER", "/P$IBPWD", "/PORT48001")
Write-Host ("    тест-клиент запущен (pid {0}), ждём подключения" -f $client.Id)
Start-Sleep -Seconds 20

Push-Location $vaEpfDir
try {
    Start-Client -Title "Vanessa" -TimeoutSec $VA_TIMEOUT_SEC -Arguments @(
        "/TESTMANAGER", "/S$SERV", "/N$IBUSER", "/P$IBPWD",
        "/Out$out", "/Execute$epf") | Out-Null
}
finally {
    Pop-Location
}

if (-not $client.HasExited) {
    Write-Host "    тест-клиент снимаю принудительно"
    try { $client.Kill() } catch { }
}

Write-Host ""
Write-Host "BSL (лог):     $bslOut"
Write-Host "BSL (отчёт):   $junit"
Write-Host "Vanessa (UI):  $out"
Write-Host "Полный лог:    $runLog"

Stop-Transcript | Out-Null
