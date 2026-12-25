# Everything that needs Administrator, run by install-packages.ps1 in a single
# elevated window so there is one approval prompt instead of one per installer.

param(
    # Comma-separated winget ids
    [string]$Packages,
    [string]$LogPath = (Join-Path $env:TEMP "win-dot-elevated.log")
)

$ErrorActionPreference = "Continue"
$ProgressPreference = "SilentlyContinue"
Start-Transcript -Path $LogPath -Force | Out-Null

try {
    & "$PSScriptRoot\win.ps1"
    $windowsExit = $LASTEXITCODE

    foreach ($package in ($Packages -split ',' | Where-Object { $_ })) {
        Write-Host "==> Installing $package..." -ForegroundColor Cyan
        winget install --id $package --exact --source winget --accept-source-agreements --accept-package-agreements --silent --disable-interactivity | Out-Host
        Write-Host "    exit code $LASTEXITCODE"
    }
} finally {
    Stop-Transcript | Out-Null
}
# Packages are checked by the caller; this reports the Windows features.
exit $windowsExit
