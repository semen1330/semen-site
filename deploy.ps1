# deploy.ps1 - upload index.html and hero photo, then commit on the server.
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot

$server = 'semen@185.161.66.172'
$remote = '/var/www/semen'
$photo  = 'assets/hero-vibe.webp'
$opts   = @(
  '-o', 'PubkeyAuthentication=no',
  '-o', 'PreferredAuthentications=password',
  '-o', 'StrictHostKeyChecking=accept-new'
)

Write-Host '1/2 Uploading index.html and photo...' -ForegroundColor Cyan
& scp @opts index.html $photo "${server}:${remote}/"
if ($LASTEXITCODE -ne 0) { throw "scp failed (code $LASTEXITCODE)" }

Write-Host '2/2 Moving photo and committing...' -ForegroundColor Cyan
$name = Split-Path $photo -Leaf
$cmd = "cd $remote && mkdir -p assets && mv -f $name assets/ && chmod 644 assets/$name && git add -A && git commit -m 'hero webp 1024'"
& ssh @opts $server $cmd
if ($LASTEXITCODE -ne 0) { throw "ssh/git failed (code $LASTEXITCODE)" }

Write-Host 'Done: http://185.161.66.172/ (Ctrl+F5)' -ForegroundColor Green
