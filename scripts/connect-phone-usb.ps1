param(
    [Parameter(Mandatory=$true)][ValidateRange(1,65535)][int]$HostApiPort,
    [string]$Adb = "$env:LOCALAPPDATA/Android/Sdk/platform-tools/adb.exe",
    [string]$Serial
)
$ErrorActionPreference = 'Stop'
$deviceArgs = @('-d')
if ($Serial) { $deviceArgs = @('-s', $Serial) }
& $Adb @deviceArgs get-state
if ($LASTEXITCODE -ne 0) { throw 'Connect and authorize one Android phone, or specify -Serial.' }
& $Adb @deviceArgs reverse tcp:5127 "tcp:$HostApiPort"
if ($LASTEXITCODE -ne 0) { throw 'ADB reverse failed.' }
& $Adb @deviceArgs reverse --list
Write-Host 'USB API forwarding is ready. Keep USB connected and the backend running.'
