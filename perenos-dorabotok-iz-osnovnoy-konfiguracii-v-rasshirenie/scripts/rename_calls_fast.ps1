param(
    [Parameter(Mandatory=$true)][string]$ExtRoot,
    [Parameter(Mandatory=$true)][string]$LogPath,
    [string]$Prefix = "ЕС_"
)

$ErrorActionPreference = "Stop"

$log = New-Object 'System.Collections.Generic.List[string]'
$totalFiles = 0
$totalRepl = 0

foreach ($file in Get-ChildItem -LiteralPath $ExtRoot -Recurse -Filter *.bsl) {
    $lines = [System.IO.File]::ReadAllLines($file.FullName, [System.Text.Encoding]::UTF8)

    # имена объявлений с префиксом расширения в этом модуле
    $names = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($l in $lines) {
        if ($l -match ('^\s*(?:Процедура|Функция)\s+' + [regex]::Escape($Prefix) + '([\w]+)\s*\(')) {
            [void]$names.Add($Matches[1])
        }
    }
    if ($names.Count -eq 0) { continue }

    # одна alternation-регулярка: длинные имена первыми
    $alt = ($names | Sort-Object -Property Length -Descending | ForEach-Object { [regex]::Escape($_) }) -join '|'
    $rx = New-Object System.Text.RegularExpressions.Regex ('(?<![\w.])(?:' + $alt + ')(\s*\()')
    $rxDecl = New-Object System.Text.RegularExpressions.Regex ('^\s*(?:Процедура|Функция)\s+' + [regex]::Escape($Prefix) + '[\w]+\s*\(')

    $repl = 0
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if ($line.IndexOf('(') -lt 0) { continue }
        if ($rxDecl.IsMatch($line)) { continue }
        if ($line -match '^\s*&') { continue }

        $m = $rx.Matches($line)
        if ($m.Count -gt 0) {
            $lines[$i] = $rx.Replace($line, ($Prefix + '$0'))
            $repl += $m.Count
        }
    }

    if ($repl -gt 0) {
        [System.IO.File]::WriteAllLines($file.FullName, $lines, (New-Object System.Text.UTF8Encoding($true)))
        $rel = $file.FullName.Substring($ExtRoot.Length).TrimStart('\')
        $log.Add("$rel : calls $repl")
        $totalRepl += $repl
        $totalFiles++
    }
}

$log.Add("")
$log.Add("Файлов: $totalFiles")
$log.Add("Заменено вызовов: $totalRepl")

$logDir = Split-Path -Parent $LogPath
if (-not (Test-Path -LiteralPath $logDir)) { New-Item -ItemType Directory -Path $logDir | Out-Null }
[System.IO.File]::WriteAllLines($LogPath, $log, (New-Object System.Text.UTF8Encoding($true)))

Write-Output "replaced=$totalRepl files=$totalFiles"
