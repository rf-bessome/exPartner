<#
.SYNOPSIS
    Перенос основной конфигурации УТ на новый релиз средствами git.
    EDT закрывать не требуется: 1cedtcli не вызывается, каталоги не удаляются через Remove-Item.

.DESCRIPTION
    Что делает:
      1. Проверяет, что рабочее дерево чистое и репозиторий на месте.
      2. Переключается на целевую ветку (создаёт её от базовой, если нет).
      3. Мержит релизную ветку (обычно fast-forward).
      4. Переименовывает проекты расширений OldName.* и OldName_* в NewName.*
         (git mv + правка .project и DT-INF/PROJECT.PMF).
      5. Основной проект: если каталога NewName ещё нет — git mv OldName NewName
         (обновление "на месте"), иначе оставляет релизный каталог как есть.
      6. Коммитит результат и, при -Push, отправляет ветку в origin.

    После запуска в EDT один раз: File -> Import -> General -> Existing Projects into Workspace,
    корень — каталог репозитория; записи со старыми именами удалить из рабочей области.

.PARAMETER RepoDir
    Каталог git-репозитория с EDT-проектами.

.EXAMPLE
    .\replace-main-config-git.ps1 -RepoDir D:\EDT\ut_ec\ut_ec -DryRun

.EXAMPLE
    .\replace-main-config-git.ps1 -RepoDir D:\EDT\ut_ec\ut_ec -TargetBranch MasterUpdate -Push
#>
[CmdletBinding()]
param(
    [string]$RepoDir      = (Get-Location).Path,
    [string]$OldName      = 'УТ_ЕС_11_4',
    [string]$NewName      = 'УТ_ЕС_11_5',
    [string]$SourceBranch = 'update/11.5',
    [string]$TargetBranch = 'MasterUpdate',
    [string]$BaseBranch   = 'master',
    [switch]$KeepMainProject,   # не трогать основной проект, переименовать только расширения
    [switch]$AllowDirty,        # не требовать чистого рабочего дерева (untracked-файлы и т.п.)
    [switch]$Push,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'

function Invoke-Git {
    param([string[]]$GitArgs, [switch]$Capture)
    $out = & git -C $RepoDir @GitArgs 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw ("git {0} завершился с кодом {1}:`n{2}" -f ($GitArgs -join ' '), $LASTEXITCODE, ($out -join "`n"))
    }
    if ($Capture) { return ($out -join "`n").Trim() }
}

function Get-GitText {
    param([string[]]$GitArgs)
    $out = & git -C $RepoDir @GitArgs 2>$null
    if ($LASTEXITCODE -ne 0) { return '' }
    return ($out -join "`n")
}

function Test-GitRef {
    param([string]$Ref)
    & git -C $RepoDir rev-parse --verify --quiet $Ref *> $null
    return ($LASTEXITCODE -eq 0)
}

# Замена текста в файле с сохранением BOM/без BOM и исходных переводов строк.
function Update-TextFile {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][scriptblock]$Transform
    )
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    $text = [System.Text.Encoding]::UTF8.GetString($bytes)
    if ($hasBom) { $text = $text.Substring(1) }
    $newText = & $Transform $text
    if ($newText -eq $text) { return $false }
    if (-not $DryRun) {
        $enc = New-Object System.Text.UTF8Encoding($hasBom)
        [System.IO.File]::WriteAllText($Path, $newText, $enc)
    }
    return $true
}

function Set-ProjectName {
    param([string]$ProjectDir, [string]$NewProjectName)
    $projectFile = Join-Path $ProjectDir '.project'
    if (-not (Test-Path $projectFile)) {
        Write-Warning "Нет .project в $ProjectDir"
        return
    }
    $changed = Update-TextFile -Path $projectFile -Transform {
        param($t) [regex]::Replace($t, '<name>[^<]*</name>', "<name>$NewProjectName</name>", 1)
    }
    if ($changed) { Write-Host "    .project -> $NewProjectName" }
}

function Set-BaseProject {
    param([string]$ProjectDir, [string]$BaseProjectName)
    $pmf = Join-Path $ProjectDir 'DT-INF\PROJECT.PMF'
    if (-not (Test-Path $pmf)) {
        Write-Warning "Нет DT-INF\PROJECT.PMF в $ProjectDir (это не расширение?)"
        return
    }
    $changed = Update-TextFile -Path $pmf -Transform {
        param($t) [regex]::Replace($t, '(?m)^Base-Project:.*$', "Base-Project: $BaseProjectName", 1)
    }
    if ($changed) { Write-Host "    PROJECT.PMF -> Base-Project: $BaseProjectName" }
}

# --- 0. Проверки ---------------------------------------------------------
if (-not (Test-Path (Join-Path $RepoDir '.git'))) {
    throw "В $RepoDir нет каталога .git — укажите корень репозитория"
}
$dirty = Get-GitText @('status', '--porcelain')
if ($dirty -and -not $AllowDirty) {
    throw "В репозитории есть незакоммиченные изменения, сначала разберитесь с ними:`n$dirty"
}
if (-not (Test-GitRef $SourceBranch)) { throw "Не найдена релизная ветка '$SourceBranch'" }

Write-Host "Репозиторий: $RepoDir"
Write-Host "Релиз: $SourceBranch -> ветка $TargetBranch (от $BaseBranch)"
if ($DryRun) { Write-Host "РЕЖИМ -DryRun: изменения не вносятся" -ForegroundColor Yellow }

# --- 1. Ветка ------------------------------------------------------------
if (Test-GitRef $TargetBranch) {
    Write-Host "`n[1] Переключение на существующую ветку $TargetBranch"
    if (-not $DryRun) { Invoke-Git @('switch', $TargetBranch) }
} else {
    Write-Host "`n[1] Создание ветки $TargetBranch от $BaseBranch"
    if (-not $DryRun) { Invoke-Git @('switch', '-c', $TargetBranch, $BaseBranch) }
}

# --- 2. Мерж релиза ------------------------------------------------------
Write-Host "`n[2] Мерж $SourceBranch"
if (-not $DryRun) {
    $mergeOut = Invoke-Git @('merge', $SourceBranch) -Capture
    Write-Host "    $mergeOut"
}

# --- 3. Основной проект --------------------------------------------------
Write-Host "`n[3] Основная конфигурация"
$oldMain = Join-Path $RepoDir $OldName
$newMain = Join-Path $RepoDir $NewName
if ($KeepMainProject) {
    Write-Host "    пропущено (-KeepMainProject)"
} elseif (Test-Path $newMain) {
    Write-Host "    каталог $NewName уже есть в дереве — берём его как основную конфигурацию, $OldName оставляем как есть"
} elseif (Test-Path $oldMain) {
    Write-Host "    git mv $OldName -> $NewName (обновление на месте)"
    if (-not $DryRun) {
        Invoke-Git @('mv', $OldName, $NewName)
        Set-ProjectName -ProjectDir $newMain -NewProjectName $NewName
    }
} else {
    throw "Не найден ни $OldName, ни $NewName в $RepoDir"
}

# --- 4. Расширения -------------------------------------------------------
Write-Host "`n[4] Расширения"
$extDirs = @(Get-ChildItem -LiteralPath $RepoDir -Directory |
    Where-Object {
        $_.Name -ne $OldName -and
        ($_.Name -like "$OldName.*" -or $_.Name -like "$OldName_*")
    })

if ($extDirs.Count -eq 0) {
    Write-Host "    расширений с префиксом $OldName не найдено"
}

$renamed = 0
foreach ($ext in $extDirs) {
    $targetName = $NewName + $ext.Name.Substring($OldName.Length)
    $targetPath = Join-Path $RepoDir $targetName
    if (Test-Path $targetPath) {
        Write-Warning "    $targetName уже существует — пропускаю $($ext.Name)"
        continue
    }
    Write-Host "  $($ext.Name) -> $targetName"
    if (-not $DryRun) {
        Invoke-Git @('mv', $ext.Name, $targetName)
        Set-ProjectName -ProjectDir $targetPath -NewProjectName $targetName
        Set-BaseProject -ProjectDir $targetPath -BaseProjectName $NewName
    }
    $renamed++
}

# --- 5. Фиксация ---------------------------------------------------------
Write-Host "`n[5] Коммит"
if ($DryRun) {
    Write-Host "    (DryRun) было бы закоммичено: основной проект + $renamed расширений"
} else {
    Invoke-Git @('add', '-A') | Out-Null
    $staged = Get-GitText @('diff', '--cached', '--name-only')
    if (-not $staged) {
        Write-Host "    изменений нет, коммит не нужен"
    } else {
        $msg = "Перевод проектов на основную конфигурацию $NewName (релиз $SourceBranch)"
        Invoke-Git @('commit', '-m', $msg) | Out-Null
        Write-Host "    закоммичено: $msg"
        if ($Push) {
            Invoke-Git @('push', '-u', 'origin', $TargetBranch) | Out-Null
            Write-Host "    отправлено в origin/$TargetBranch"
        }
    }
}

# --- 6. Проверка ---------------------------------------------------------
if (-not $DryRun) {
    Write-Host "`n[6] Проверка ссылок на базовую конфигурацию"
    $bases = Get-GitText @('grep', '-h', 'Base-Project:', 'HEAD', '--', 'PROJECT.PMF')
    $bases | ForEach-Object { Write-Host "    $_" }
}

Write-Host @"

Готово. Дальше в EDT (закрывать не нужно):
  File -> Import -> General -> Existing Projects into Workspace
  корень — $RepoDir; проекты со старыми именами удалить из рабочей области
  (Delete без галки "Delete project contents on disk").
"@
