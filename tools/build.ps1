param([switch]$Run)
$ErrorActionPreference = 'Stop'
$env:JAVA_HOME = 'D:/dev/jdk17'
$env:ANDROID_HOME = 'D:/dev/android-sdk'
$env:ANDROID_SDK_ROOT = 'D:/dev/android-sdk'
Push-Location (Split-Path $PSScriptRoot -Parent)
try {
    & 'D:/dev/flutter/bin/flutter.bat' pub get
    if ($LASTEXITCODE -ne 0) { throw 'pub get failed' }
    & 'D:/dev/flutter/bin/flutter.bat' analyze
    if ($LASTEXITCODE -ne 0) { throw 'analyze failed' }
    & 'D:/dev/flutter/bin/flutter.bat' test
    if ($LASTEXITCODE -ne 0) { throw 'tests failed' }
    if ($Run) {
        & 'D:/dev/flutter/bin/flutter.bat' run
    } else {
        & 'D:/dev/flutter/bin/flutter.bat' build apk --release --target-platform android-arm64
    }
    if ($LASTEXITCODE -ne 0) { throw 'Flutter build/run failed' }
} finally { Pop-Location }
