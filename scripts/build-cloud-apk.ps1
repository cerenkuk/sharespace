$ErrorActionPreference = 'Stop'
# Matches the existing ShareSpace Test package; never installs on a device.
$mobileDirectory = Join-Path $PSScriptRoot '../mobile'
Push-Location $mobileDirectory
try {
    flutter build apk --debug --target-platform android-arm64 --dart-define=API_BASE_URL=https://sharespace-integration-api.onrender.com
    if ($LASTEXITCODE -ne 0) { throw 'Cloud APK build failed.' }
} finally {
    Pop-Location
}
