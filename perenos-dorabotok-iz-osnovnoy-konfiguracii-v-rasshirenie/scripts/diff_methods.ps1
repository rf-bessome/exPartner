param(
    [Parameter(Mandatory=$true)][string]$VendorRoot,
    [Parameter(Mandatory=$true)][string]$SourceRoot,
    [Parameter(Mandatory=$true)][string]$ObjectsTsv,
    [Parameter(Mandatory=$true)][string]$TsvPath,
    [Parameter(Mandatory=$true)][string]$MdPath
)

$ErrorActionPreference = "Stop"

function Get-Methods([string[]]$lines) {
    $res = @{}
    $i = 0
    while ($i -lt $lines.Count) {
        if ($lines[$i] -match '^\s*(Процедура|Функция)\s+([\w]+)') {
            $name = $Matches[2]
            $body = New-Object 'System.Collections.Generic.List[string]'
            while ($i -lt $lines.Count) {
                $body.Add($lines[$i].Trim())
                if ($lines[$i] -match '^\s*(КонецПроцедуры|КонецФункции)') { break }
                $i++
            }
            $res[$name.ToLower()] = [pscustomobject]@{
                Name  = $name
                Text  = ($body -join "`n")
                Lines = $body.Count
            }
        }
        $i++
    }
    return $res
}

$rows = New-Object 'System.Collections.Generic.List[object]'

# берём только изменённые объекты из отчёта diff_objects
foreach ($line in [System.IO.File]::ReadAllLines($ObjectsTsv, [System.Text.Encoding]::UTF8)) {
    $parts = $line.Split("`t")
    if ($parts.Count -lt 4) { continue }
    if ($parts[1] -ne "Изменён") { continue }

    $obj = $parts[0]
    foreach ($f in $parts[3].Split(';')) {
        $f = $f.Trim()
        if ($f -eq "") { continue }
        $rel = $f.Substring(1)   # убрать ~ / + / -
        $ext = [System.IO.Path]::GetExtension($rel).ToLower()

        if ($ext -ne ".bsl") {
            $rows.Add([pscustomobject]@{ Object = $obj; File = $rel; Method = "(файл целиком)"; Status = "Изменён файл"; EL = ""; SL = "" })
            continue
        }

        $pV = Join-Path $VendorRoot $rel
        $pS = Join-Path $SourceRoot $rel

        $mV = @{}
        $mS = @{}
        if (Test-Path -LiteralPath $pV) { $mV = Get-Methods ([System.IO.File]::ReadAllLines($pV, [System.Text.Encoding]::UTF8)) }
        if (Test-Path -LiteralPath $pS) { $mS = Get-Methods ([System.IO.File]::ReadAllLines($pS, [System.Text.Encoding]::UTF8)) }

        $keys = New-Object 'System.Collections.Generic.HashSet[string]'
        foreach ($k in $mV.Keys) { [void]$keys.Add($k) }
        foreach ($k in $mS.Keys) { [void]$keys.Add($k) }

        foreach ($k in ($keys | Sort-Object)) {
            $inV = $mV.ContainsKey($k)
            $inS = $mS.ContainsKey($k)

            if ($inV -and $inS) {
                if ($mV[$k].Text -ne $mS[$k].Text) {
                    $rows.Add([pscustomobject]@{ Object = $obj; File = $rel; Method = $mS[$k].Name; Status = "Изменён"; EL = $mV[$k].Lines; SL = $mS[$k].Lines })
                }
            } elseif ($inS) {
                $rows.Add([pscustomobject]@{ Object = $obj; File = $rel; Method = $mS[$k].Name; Status = "Добавлен в источнике"; EL = ""; SL = $mS[$k].Lines })
            } else {
                $rows.Add([pscustomobject]@{ Object = $obj; File = $rel; Method = $mV[$k].Name; Status = "Удалён в источнике"; EL = $mV[$k].Lines; SL = "" })
            }
        }
    }
}

$tsv = New-Object 'System.Collections.Generic.List[string]'
$tsv.Add("Объект`tФайл`tМетод`tСтатус`tСтрокЭталон`tСтрокИсточник")
foreach ($r in $rows) { $tsv.Add(($r.Object + "`t" + $r.File + "`t" + $r.Method + "`t" + $r.Status + "`t" + $r.EL + "`t" + $r.SL)) }

$dir = Split-Path -Parent $TsvPath
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
[System.IO.File]::WriteAllLines($TsvPath, $tsv, (New-Object System.Text.UTF8Encoding($true)))

$md = New-Object 'System.Collections.Generic.List[string]'
$md.Add("# Пометодный diff: доработки источника относительно эталона")
$md.Add("")
$md.Add("Методы сравнивались по тексту тела (без аннотаций), ключ — имя метода без учёта регистра.")
$md.Add("")

$grp = $rows | Group-Object Object | Sort-Object Name
$md.Add("- Объектов с изменениями: **$($grp.Count)**")
$md.Add("- Записей (метод/файл): **$($rows.Count)**")
$md.Add("")
$md.Add("| Объект | Метод/файл | Статус | Строк эталон | Строк источник |")
$md.Add("|---|---|---|---|---|")
foreach ($r in $rows) {
    $md.Add("| $($r.Object) | $($r.Method) | $($r.Status) | $($r.EL) | $($r.SL) |")
}
$md.Add("")

$mdDir = Split-Path -Parent $MdPath
if (-not (Test-Path -LiteralPath $mdDir)) { New-Item -ItemType Directory -Path $mdDir | Out-Null }
[System.IO.File]::WriteAllLines($MdPath, $md, (New-Object System.Text.UTF8Encoding($true)))

Write-Output ("objects=" + $grp.Count + " rows=" + $rows.Count)
