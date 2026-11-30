<#
  deploy.ps1 — выкладка страниц сайта на сервер по ключу, без пароля.

  Что делает:
    1) проверяет, что вход по ключу работает;
    2) загружает файлы в /var/www/semen;
    3) сверяет SHA-256 на сервере с локальным (чтобы не гадать, доехало ли);
    4) коммитит на сервере только эти файлы (не git add -A);
    5) проверяет, что страницы отвечают 200.

  Примеры:
    .\deploy.ps1                              # index.html и works.html
    .\deploy.ps1 -Files index.html,404.html   # свои файлы
    .\deploy.ps1 -DryRun                      # показать план, ничего не менять

  Вход только ключом ~/.ssh/semen_site: пароль не спрашивается и не вводится.
  Папки (studio/, assets/) выкладываются отдельно — см. раздел 7 в AGENTS.md.
#>
param(
  [string[]] $Files = @('index.html', 'works.html'),
  [switch]   $DryRun
)

$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot

$server = 'semen@185.161.66.172'
$remote = '/var/www/semen'
$known  = 'http://185.161.66.172/'
$key    = Join-Path $env:USERPROFILE '.ssh\semen_site'

if (-not (Test-Path -LiteralPath $key)) { throw "Нет ключа: $key" }
foreach ($f in $Files) {
  if ($f -match '[\\/]') { throw "Только файлы в корне сайта: $f (папки выкладываются отдельно)" }
  if (-not (Test-Path -LiteralPath $f)) { throw "Нет файла: $f" }
}

# BatchMode=yes: если ключ не подойдёт, ssh сразу вернёт ошибку, а не спросит пароль.
$opts = @(
  '-i', $key,
  '-o', 'BatchMode=yes',
  '-o', 'IdentitiesOnly=yes',
  '-o', 'StrictHostKeyChecking=accept-new'
)

Write-Host '1/4 Проверяю вход по ключу...' -ForegroundColor Cyan
& ssh @opts $server 'echo OK' | Out-Null
if ($LASTEXITCODE -ne 0) { throw "ssh не пускает по ключу (код $LASTEXITCODE)" }

if ($DryRun) {
  Write-Host "DryRun: выложил бы $($Files -join ', ') в ${remote}/" -ForegroundColor Yellow
  return
}

Write-Host "2/4 Загружаю: $($Files -join ', ')" -ForegroundColor Cyan
& scp @opts @Files "${server}:${remote}/"
if ($LASTEXITCODE -ne 0) { throw "scp не сработал (код $LASTEXITCODE)" }

Write-Host '3/4 Сверяю хеши...' -ForegroundColor Cyan
$bad = 0
foreach ($f in $Files) {
  $local = (Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash.ToLower()
  $onServer = (& ssh @opts $server "sha256sum '$remote/$f'" 2>$null)
  $onServer = ("$onServer" -split '\s+')[0]
  if ($local -ne $onServer) {
    Write-Host "  НЕ СОВПАЛО: $f" -ForegroundColor Red
    $bad++
  } else {
    Write-Host "  ok: $f" -ForegroundColor Green
  }
}
if ($bad -gt 0) { throw 'Файлы на сервере отличаются от локальных — коммит не делаю.' }

Write-Host '4/4 Коммичу на сервере...' -ForegroundColor Cyan
$addList = ($Files | ForEach-Object { "git add -- '$_'" }) -join ' && '
$message = ($Files -join ' ')
$cmd = "cd $remote && $addList && { git commit -m 'deploy: $message' || true; } && git log --oneline -1 && git status --short"
& ssh @opts $server $cmd
if ($LASTEXITCODE -ne 0) { throw "коммит на сервере не прошёл (код $LASTEXITCODE)" }

Write-Host 'Проверяю сайт...' -ForegroundColor Cyan
foreach ($f in $Files) {
  if ($f -notmatch '\.html$') { continue }
  $url = if ($f -eq 'index.html') { $known } else { "$known$f" }
  try {
    $r = Invoke-WebRequest -Uri $url -Method Head -UseBasicParsing -TimeoutSec 20
    Write-Host "  $url -> $($r.StatusCode)" -ForegroundColor Green
  } catch {
    Write-Host "  $url -> ОШИБКА: $($_.Exception.Message)" -ForegroundColor Red
  }
}

Write-Host 'Готово. Открой сайт и нажми Ctrl+F5.' -ForegroundColor Green
