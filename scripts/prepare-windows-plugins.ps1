$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$manifest = Join-Path $projectRoot '.flutter-plugins-dependencies'
if (-not (Test-Path -LiteralPath $manifest)) { throw 'Run flutter pub get first.' }
$pluginRoot = Join-Path $projectRoot 'windows/flutter/ephemeral/.plugin_symlinks'
New-Item -ItemType Directory -Force -Path $pluginRoot | Out-Null
$plugins = (Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json).plugins.windows
foreach ($plugin in $plugins) {
    if ($plugin.name -notmatch '^[a-zA-Z0-9_]+$') { throw 'Invalid plugin name.' }
    $target = [IO.Path]::GetFullPath($plugin.path)
    if (-not (Test-Path -LiteralPath $target -PathType Container)) { throw 'Plugin directory missing.' }
    $linkPath = Join-Path $pluginRoot $plugin.name
    if (Test-Path -LiteralPath $linkPath) { continue }
    New-Item -ItemType Junction -Path $linkPath -Target $target | Out-Null
}
Write-Output 'Windows plugin directories are ready.'
