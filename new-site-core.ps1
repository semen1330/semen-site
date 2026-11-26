#Requires -Version 5.1
<#
.SYNOPSIS
  Создаёт новый сайт из папки template: копирует шаблон, подставляет название, делает git init.

.EXAMPLE
  .\new-site "Хлебница"

.EXAMPLE
  .\new-site "Хлебница" -Root "D:\sites"
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Name,

    [string]$Root = (Join-Path $env:USERPROFILE 'sites')
)

$ErrorActionPreference = 'Stop'

function Stop-WithError {
    param([string]$Message)
    Write-Host "Ошибка: $Message" -ForegroundColor Red
    exit 1
}

# ---- Название ----
if ([string]::IsNullOrWhiteSpace($Name)) {
    Stop-WithError 'Укажи название: .\new-site "Мой сайт"'
}
$Name = $Name.Trim()

if ($Name -match '[<>:"/\\|?*\x00-\x1f]') {
    Stop-WithError 'В названии есть символы, недопустимые для имени папки.'
}
if ($Name -match '^\.+$' -or $Name.EndsWith('.')) {
    Stop-WithError 'Название не должно быть точкой или заканчиваться точкой.'
}
if ($Name -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\..*)?$') {
    Stop-WithError 'Это зарезервированное имя Windows — выбери другое.'
}

# ---- Пути ----
if (-not [System.IO.Path]::IsPathRooted($Root)) {
    $Root = Join-Path (Get-Location).Path $Root
}
$Root = [System.IO.Path]::GetFullPath($Root)
$target = [System.IO.Path]::GetFullPath((Join-Path $Root $Name))
$template = Join-Path $PSScriptRoot 'template'

if (-not (Test-Path -LiteralPath $template -PathType Container)) {
    Stop-WithError "Не найдена папка шаблона: $template"
}
if (-not (Get-Command git -CommandType Application -ErrorAction SilentlyContinue)) {
    Stop-WithError 'git не найден в PATH. Установи Git и повтори.'
}
if (Test-Path -LiteralPath $target) {
    Stop-WithError "Папка уже существует: $target"
}

# ---- Копирование ----
New-Item -ItemType Directory -Path $Root -Force | Out-Null
New-Item -ItemType Directory -Path $target | Out-Null
Get-ChildItem -LiteralPath $template -Force | Copy-Item -Destination $target -Recurse -Force

# ---- Подстановка названия ----
# В HTML название экранируется (& → &amp; и т. п.), в остальных файлах пишется как есть.
$htmlExtensions = @('.html', '.htm')
$textExtensions = @('.md', '.txt', '.json', '.svg', '.css', '.js')
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$changed = New-Object System.Collections.Generic.List[string]

Get-ChildItem -LiteralPath $target -Recurse -File -Force | ForEach-Object {
    $extension = $_.Extension.ToLowerInvariant()
    if (($htmlExtensions -notcontains $extension) -and ($textExtensions -notcontains $extension)) {
        return
    }

    $text = [System.IO.File]::ReadAllText($_.FullName)
    if ($text.IndexOf('__NAME__', [System.StringComparison]::Ordinal) -lt 0) {
        return
    }

    $value = if ($htmlExtensions -contains $extension) {
        [System.Net.WebUtility]::HtmlEncode($Name)
    } else {
        $Name
    }

    [System.IO.File]::WriteAllText($_.FullName, $text.Replace('__NAME__', $value), $utf8NoBom)
    $changed.Add($_.FullName)
}

if ($changed.Count -eq 0) {
    Stop-WithError 'В шаблоне нет метки __NAME__ — название не подставлено.'
}

# ---- Git ----
Push-Location -LiteralPath $target
try {
    & git init -b main *> $null
    if ($LASTEXITCODE -ne 0) {
        # Старый git без -b: создаём репозиторий и переименовываем ветку.
        & git init *> $null
        if ($LASTEXITCODE -ne 0) {
            Stop-WithError 'git init завершился с ошибкой.'
        }
        & git symbolic-ref HEAD refs/heads/main *> $null
    }
}
finally {
    Pop-Location
}

# ---- Итог ----
Write-Host ''
Write-Host "Готово: $target" -ForegroundColor Green
Write-Host "Название «$Name» подставлено, git init выполнен (ветка main)."
Write-Host ''
Write-Host 'Дальше:' -ForegroundColor Cyan
Write-Host ('  cd "{0}"' -f $target)
Write-Host '  Start-Process index.html'
Write-Host '  git add -A'
Write-Host '  git commit -m "первый коммит"'
