$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$flutterExecutable = Join-Path $projectRoot '.tools/flutter/bin/flutter.bat'
if (-not (Test-Path $flutterExecutable)) {
    throw 'Flutter SDK missing. Install the stable SDK into .tools/flutter.'
}
$env:PUB_CACHE = Join-Path $projectRoot '.tools/pub-cache'
$env:PATH = "$(Join-Path $projectRoot '.tools/flutter/bin');$env:PATH"
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
& $flutterExecutable --no-version-check @args
exit $LASTEXITCODE
