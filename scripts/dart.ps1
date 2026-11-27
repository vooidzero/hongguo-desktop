$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$dartExecutable = Join-Path $projectRoot '.tools/flutter/bin/cache/dart-sdk/bin/dart.exe'
if (-not (Test-Path $dartExecutable)) {
    throw 'Dart SDK missing. Initialize the local Flutter SDK first.'
}
$env:PUB_CACHE = Join-Path $projectRoot '.tools/pub-cache'
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
& $dartExecutable @args
exit $LASTEXITCODE
