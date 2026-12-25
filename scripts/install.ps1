# Windows Development Environment Setup Script

param (
    [switch]$InstallKeyboard
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

Write-Host "Starting Windows development environment setup..."

# Dotfiles first: quick, and gives Git its identity even if packages fail.
& "$PSScriptRoot\setup-git.ps1"

# Packages (Scoop and winget) and Windows features
Write-Host "Installing packages..."
& "$PSScriptRoot\install-packages.ps1"
$packagesFailed = $LASTEXITCODE -ne 0

# Install keyboard if requested
if ($InstallKeyboard) {
    Write-Host "Installing Keyflow keyboard..."
    & "$PSScriptRoot\install-keyboard.ps1"
}
else {
    Write-Host "Skipping Keyflow keyboard installation. To install later, run with -InstallKeyboard flag."
}

if ($packagesFailed) {
    Write-Host "Setup finished with missing packages, listed above." -ForegroundColor Red
    exit 1
}
Write-Host "Setup complete. Restart Windows if WSL was just enabled, otherwise restart your terminal." -ForegroundColor Green
