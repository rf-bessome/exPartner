# diagnose-smoke.ps1 — почему headless-набор не даёт вердиктов.
# Три пробы с разными /Out: проверяем (1) пишется ли /Out вообще,
# (2) ведёт ли себя клиент без /C, (3) что даёт /C с Result= и без него.
# Всё пишется в build\run.log; каждый /Out — отдельный файл в build\diag.

$V8BIN   = "C:\Program Files\1cv8\8.3.27.1719\bin\1cv8c.exe"
$PROJECT = "C:\luponos\edt\EC_UT_114_git\УТ_ЕС_11_4_ПереоценкаТоваров"
$CONN    = 'Srvr="192.168.1.3:1640";Ref="dev_itc5";'
$IBUSER  = "ЛупоносДВ"
$IBPWD   = "135790"

$buildDir = Join-Path $PROJECT "build"
$diagDir  = Join-Path $buildDir "diag"
foreach ($d in @($buildDir, $diagDir)) {
    if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d | Out-Null }
}

$runLog = Join-Path $buildDir "run.log"
if (Test-Path $runLog) { Remove-Item $runLog -Force }
Start-Transcript -Path $runLog -Force | Out-Null

$junit = Join-Path $buildDir "reports\smoke-junit.xml"

function Invoke-Probe {
    param([string]$Name, [string[]]$Argv, [int]$TimeoutSec)

    $out = Join-Path $diagDir "$Name.txt"
    if (Test-Path $out) { Remove-Item $out -Force }

    $job = Start-Job -ScriptBlock {
        param($bin, $argv)
        & $bin @argv
    } -ArgumentList $V8BIN, $Argv

    $finished = Wait-Job $job -Timeout $TimeoutSec
    if ($finished) {
        Receive-Job $job | Out-Host
        $state = "завершился сам, код не получен"
    }
    else {
        Stop-Job $job -ErrorAction SilentlyContinue
        $state = "НЕ завершился за $TimeoutSec c (снят)"
    }
    Remove-Job $job -Force -ErrorAction SilentlyContinue
    Get-Process -Name 1cv8c -ErrorAction SilentlyContinue | Stop-Process -Force

    $size = -1
    if (Test-Path $out) { $size = (Get-Item $out).Length }

    Write-Host ("[{0}] {1}; /Out = {2} байт ({3})" -f $Name, $state, $size, $out)
    if ($size -gt 0) {
        Write-Host "----- содержимое $Name -----"
        Get-Content $out -Encoding UTF8 | Out-Host
        Write-Host "----- конец $Name -----"
    }
}

# A. Неверный пароль: должен дать текст ошибки в /Out, если /Out вообще пишется.
Invoke-Probe -Name "A-badpassword" -TimeoutSec 90 -Argv @(
    "ENTERPRISE", "/N$IBUSER", "/PWRONGPASS", "/IBConnectionString", $CONN,
    "/Out", (Join-Path $diagDir "A-badpassword.txt"))

# B. Корректный вход без /C: клиент должен остаться открытым (снимаем по таймауту).
Invoke-Probe -Name "B-noparam" -TimeoutSec 45 -Argv @(
    "ENTERPRISE", "/N$IBUSER", "/P$IBPWD", "/IBConnectionString", $CONN,
    "/Out", (Join-Path $diagDir "B-noparam.txt"))

# C. Наш рабочий вариант: /C с Result=.
if (Test-Path $junit) { Remove-Item $junit -Force }
Invoke-Probe -Name "C-withresult" -TimeoutSec 240 -Argv @(
    "ENTERPRISE", "/N$IBUSER", "/P$IBPWD", "/IBConnectionString", $CONN,
    "/CRunSmokeTests=1;Result=$junit",
    "/Out", (Join-Path $diagDir "C-withresult.txt"))

Write-Host ("JUnit после C: {0}" -f $(if (Test-Path $junit) { "СОЗДАН (" + (Get-Item $junit).Length + " байт)" } else { "не создан" }))

# D. Тот же /C, но без Result= — проверяем, доходят ли сообщения обработчика до /Out.
Invoke-Probe -Name "D-noparam-result" -TimeoutSec 240 -Argv @(
    "ENTERPRISE", "/N$IBUSER", "/P$IBPWD", "/IBConnectionString", $CONN,
    "/CRunSmokeTests=1",
    "/Out", (Join-Path $diagDir "D-noparam-result.txt"))

Write-Host ""
Write-Host "Диагностика: $diagDir"
Write-Host "Полный лог:  $runLog"

Stop-Transcript | Out-Null
