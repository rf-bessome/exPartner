param(
    [Parameter(Mandatory=$true)][string]$VendorRoot,
    [Parameter(Mandatory=$true)][string]$SourceRoot,
    [Parameter(Mandatory=$true)][string]$TsvPath,
    [Parameter(Mandatory=$true)][string]$MdPath,
    [string]$VendorTitle = "эталон поставщика",
    [string]$SourceTitle = "источник"
)

$ErrorActionPreference = "Stop"

$md5 = [System.Security.Cryptography.MD5]::Create()

function Get-Hash([string]$path) {
    $fs = [System.IO.File]::OpenRead($path)
    try { return [BitConverter]::ToString($md5.ComputeHash($fs)) } finally { $fs.Dispose() }
}

function Get-FileMap([string]$root) {
    $map = @{}
    foreach ($f in Get-ChildItem -LiteralPath $root -Recurse -File -Force) {
        $rel = $f.FullName.Substring($root.Length).TrimStart('\')
        $map[$rel] = $f.Length
    }
    return $map
}

$mapV = Get-FileMap $VendorRoot
$mapS = Get-FileMap $SourceRoot

# группировка по объекту: Тип\Имя
function Get-ObjectKey([string]$rel) {
    $parts = $rel.Split('\')
    if ($parts.Count -lt 3) { return $null }
    return ($parts[0] + '\' + $parts[1])
}

$objV = @{}
$objS = @{}
foreach ($k in $mapV.Keys) { $o = Get-ObjectKey $k; if ($o) { if (-not $objV.ContainsKey($o)) { $objV[$o] = @() }; $objV[$o] += $k } }
foreach ($k in $mapS.Keys) { $o = Get-ObjectKey $k; if ($o) { if (-not $objS.ContainsKey($o)) { $objS[$o] = @() }; $objS[$o] += $k } }

$allObjects = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($k in $objV.Keys) { [void]$allObjects.Add($k) }
foreach ($k in $objS.Keys) { [void]$allObjects.Add($k) }

$textExt = @(".bsl", ".mdo", ".form", ".dcs", ".xml", ".txt", ".rights", ".scheme")

$rows = New-Object 'System.Collections.Generic.List[object]'

foreach ($o in ($allObjects | Sort-Object)) {
    $inV = $objV.ContainsKey($o)
    $inS = $objS.ContainsKey($o)

    if (-not $inV) {
        $rows.Add([pscustomobject]@{ Object = $o; Status = "Только в источнике (собственный)"; ChangedFiles = $objS[$o].Count; Files = "" })
        continue
    }
    if (-not $inS) {
        $rows.Add([pscustomobject]@{ Object = $o; Status = "Только в эталоне (удалён в источнике)"; ChangedFiles = $objV[$o].Count; Files = "" })
        continue
    }

    $changed = New-Object 'System.Collections.Generic.List[string]'

    foreach ($rel in $objS[$o]) {
        if (-not $mapV.ContainsKey($rel)) { $changed.Add("+$rel"); continue }
        if ($mapV[$rel] -ne $mapS[$rel]) { $changed.Add("~$rel"); continue }
        $ext = [System.IO.Path]::GetExtension($rel).ToLower()
        if ($textExt -contains $ext) {
            $hv = Get-Hash (Join-Path $VendorRoot $rel)
            $hs = Get-Hash (Join-Path $SourceRoot $rel)
            if ($hv -ne $hs) { $changed.Add("~$rel") }
        }
    }
    foreach ($rel in $objV[$o]) {
        if (-not $mapS.ContainsKey($rel)) { $changed.Add("-$rel") }
    }

    if ($changed.Count -gt 0) {
        $rows.Add([pscustomobject]@{ Object = $o; Status = "Изменён"; ChangedFiles = $changed.Count; Files = ($changed -join "; ") })
    }
}

$tsv = New-Object 'System.Collections.Generic.List[string]'
$tsv.Add("Объект`tСтатус`tФайлов`tФайлы")
foreach ($r in $rows) { $tsv.Add(($r.Object + "`t" + $r.Status + "`t" + $r.ChangedFiles + "`t" + $r.Files)) }

$tsvDir = Split-Path -Parent $TsvPath
if (-not (Test-Path -LiteralPath $tsvDir)) { New-Item -ItemType Directory -Path $tsvDir | Out-Null }
[System.IO.File]::WriteAllLines($TsvPath, $tsv, (New-Object System.Text.UTF8Encoding($true)))

$md = New-Object 'System.Collections.Generic.List[string]'
$md.Add("# Diff: " + $SourceTitle + " против " + $VendorTitle)
$md.Add("")
$md.Add("Сравнение пообъектное, по файлам ``src/<Тип>/<Имя>/``. Различия в .bsl, .mdo, .form, .dcs, .xml, .txt, .rights, .scheme определяются по MD5; прочие файлы — по размеру.")
$md.Add("")

$changedRows = $rows | Where-Object { $_.Status -eq "Изменён" }
$ownRows = $rows | Where-Object { $_.Status -eq "Только в источнике (собственный)" }
$delRows = $rows | Where-Object { $_.Status -eq "Только в эталоне (удалён в источнике)" }

$md.Add("- Изменённых объектов: **$($changedRows.Count)**")
$md.Add("- Собственных объектов (нет в эталоне): **$($ownRows.Count)**")
$md.Add("- Объектов, удалённых в источнике: **$($delRows.Count)**")
$md.Add("")

$byType = $changedRows | Group-Object { $_.Object.Split('\')[0] } | Sort-Object Name
$md.Add("## Изменённые объекты по типам")
$md.Add("")
$md.Add("| Тип | Объектов |")
$md.Add("|---|---|")
foreach ($g in $byType) { $md.Add("| $($g.Name) | $($g.Count) |") }
$md.Add("")

$md.Add("## Изменённые объекты (к переносу в расширение)")
$md.Add("")
$md.Add("| Объект | Файлов | Файлы |")
$md.Add("|---|---|---|")
foreach ($r in ($changedRows | Sort-Object Object)) {
    $md.Add("| $($r.Object) | $($r.ChangedFiles) | $($r.Files) |")
}
$md.Add("")

$md.Add("## Собственные объекты источника (нет в эталоне)")
$md.Add("")
$md.Add("| Объект | Файлов |")
$md.Add("|---|---|")
foreach ($r in ($ownRows | Sort-Object Object)) { $md.Add("| $($r.Object) | $($r.ChangedFiles) |") }
$md.Add("")

if ($delRows.Count -gt 0) {
    $md.Add("## Объекты эталона, удалённые в источнике")
    $md.Add("")
    $md.Add("| Объект | Файлов |")
    $md.Add("|---|---|")
    foreach ($r in ($delRows | Sort-Object Object)) { $md.Add("| $($r.Object) | $($r.ChangedFiles) |") }
    $md.Add("")
}

$mdDir = Split-Path -Parent $MdPath
if (-not (Test-Path -LiteralPath $mdDir)) { New-Item -ItemType Directory -Path $mdDir | Out-Null }
[System.IO.File]::WriteAllLines($MdPath, $md, (New-Object System.Text.UTF8Encoding($true)))

Write-Output ("objects=" + $allObjects.Count + " changed=" + $changedRows.Count + " own=" + $ownRows.Count + " deleted=" + $delRows.Count)
