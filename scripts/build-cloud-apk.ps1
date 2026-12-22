$ErrorActionPreference = 'Stop'
# Matches the existing ShareSpace Test package; never installs on a device.
$mobileDirectory = Join-Path $PSScriptRoot '../mobile'
Push-Location $mobileDirectory
try {
    # Merge native stderr inside cmd: PowerShell 5 otherwise treats Flutter's
    # informational plugin warning as a terminating error before checking exit.
    & $env:ComSpec /d /c 'flutter build apk --debug --target-platform android-arm64 --dart-define=API_BASE_URL=https://sharespace-integration-api.onrender.com 2>&1'
    if ($LASTEXITCODE -ne 0) { throw 'Cloud APK build failed.' }
} finally {
    Pop-Location
}
