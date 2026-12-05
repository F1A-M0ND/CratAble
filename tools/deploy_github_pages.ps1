param(
    [string]$Engine = "$env:USERPROFILE/Downloads/Godot_v4.6.1-stable_win64.exe/Godot_v4.6.1-stable_win64_console.exe",
    [string]$PagesRepo = 'https://github.com/wkmm2/cratable.git',
    [switch]$SkipBuild
)
# Publishes build/web to the Pages repository (main branch), served at https://wkmm2.github.io/cratable/
# GitHub Pages serves the uncompressed index.wasm directly (per-file limit 100 MB),
# so the Sites-specific gzip loader from tools/prepare_sites.py is not used here.
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
if (!$SkipBuild) { & "$PSScriptRoot/build_web.ps1" -Engine $Engine }
$web = Join-Path $projectRoot 'build/web'
if (!(Test-Path "$web/index.html")) { throw 'build/web/index.html is missing. Build first.' }
$source = (git -C $projectRoot rev-parse --short HEAD).Trim()
$work = Join-Path $env:TEMP 'cratable-pages'
Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
New-Item -ItemType Directory $work | Out-Null
Get-ChildItem $web -File | Where-Object { $_.Extension -ne '.import' } | Copy-Item -Destination $work
New-Item (Join-Path $work '.nojekyll') -ItemType File | Out-Null
$ErrorActionPreference = 'Continue'
git -C $work init -q -b main
git -C $work -c core.autocrlf=false add -A
git -C $work commit -q -m "Deploy CratAble web build from F1A-M0ND/CratAble@$source"
git -C $work push -f $PagesRepo main
if ($LASTEXITCODE -ne 0) { throw "Push failed: $LASTEXITCODE" }
Write-Output 'Pushed. GitHub Pages updates https://wkmm2.github.io/cratable/ within a few minutes.'
