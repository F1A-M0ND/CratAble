param(
    [string]$Engine = "$env:USERPROFILE/Downloads/Godot_v4.6.1-stable_win64.exe/Godot_v4.6.1-stable_win64_console.exe",
    [switch]$SkipBuild
)
# Publishes build/web to the gh-pages branch, served at https://f1a-m0nd.github.io/CratAble/
# GitHub Pages serves the uncompressed index.wasm directly (per-file limit 100 MB),
# so the Sites-specific gzip loader from tools/prepare_sites.py is not used here.
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
if (!$SkipBuild) { & "$PSScriptRoot/build_web.ps1" -Engine $Engine }
$web = Join-Path $projectRoot 'build/web'
if (!(Test-Path "$web/index.html")) { throw 'build/web/index.html is missing. Build first.' }
$work = Join-Path $projectRoot '.web-tools/gh-pages-work'
$source = (git -C $projectRoot rev-parse --short HEAD).Trim()
if (Test-Path $work) { git -C $projectRoot worktree remove --force $work 2>$null; Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue }
git -C $projectRoot fetch origin gh-pages
git -C $projectRoot worktree add -B gh-pages $work origin/gh-pages
Get-ChildItem $work -Force | Where-Object Name -ne '.git' | Remove-Item -Recurse -Force
Get-ChildItem $web -File | Where-Object { $_.Extension -ne '.import' } | Copy-Item -Destination $work
New-Item (Join-Path $work '.nojekyll') -ItemType File -Force | Out-Null
git -C $work add -A
git -C $work commit -m "Deploy CratAble web build from $source"
git -C $work push origin gh-pages
git -C $projectRoot worktree remove --force $work
Write-Output 'Pushed. GitHub Pages updates https://f1a-m0nd.github.io/CratAble/ within a few minutes.'
