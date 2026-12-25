# GitHub SSH setup for Windows, using the 1Password SSH agent.
#
# The private key stays in 1Password. Only its public half is written to disk,
# so ssh knows which of the agent's keys to offer GitHub.
#
# Before running: in 1Password, turn on Settings > Developer > Use the SSH agent.
# Safe to re-run. Admin rights are needed only to install the OpenSSH client or
# to disable the Windows ssh-agent service.

param(
    # Title of the SSH key item in 1Password
    [string]$KeyName = "GitHub eduuh"
)

$ErrorActionPreference = "Stop"

$SshDir = Join-Path $env:USERPROFILE ".ssh"
# "GitHub eduuh" -> github_eduuh.pub
$PublicKeyName = ($KeyName.ToLowerInvariant() -replace "[^a-z0-9]+", "_") + ".pub"
$OpenSshDir = Join-Path $env:WINDIR "System32\OpenSSH"
$Ssh = Join-Path $OpenSshDir "ssh.exe"
$SshAdd = Join-Path $OpenSshDir "ssh-add.exe"
$SshKeygen = Join-Path $OpenSshDir "ssh-keygen.exe"

function Write-Status($msg, $color = "Cyan") {
    Write-Host "==> $msg" -ForegroundColor $color
}

function Assert-Admin($reason) {
    $principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw "Run this script as Administrator: $reason."
    }
}

# Runs a native command and returns its stdout and stderr as text. Windows
# PowerShell 5.1 would otherwise turn stderr output into a terminating error.
function Invoke-Native([string]$Command, [string[]]$Arguments) {
    $ErrorActionPreference = "Continue"
    & $Command @Arguments 2>&1 | ForEach-Object { "$_" }
}

# Appends LF-terminated text without a BOM, which ssh would reject.
function Add-Text([string]$Path, [string]$Text) {
    $existing = if (Test-Path $Path) { [IO.File]::ReadAllText($Path) } else { "" }
    if ($existing -and -not $existing.EndsWith("`n")) { $Text = "`n$Text" }
    [IO.File]::AppendAllText($Path, ($Text -replace "`r`n", "`n"))
}

function Install-OpenSSHClient {
    if (Test-Path $Ssh) {
        Write-Status "OpenSSH client already installed" "Green"
        return
    }
    Assert-Admin "the OpenSSH client must be installed"
    Write-Status "Installing the OpenSSH client..."
    Get-WindowsCapability -Online -Name "OpenSSH.Client*" | Add-WindowsCapability -Online | Out-Null
}

# The Windows service and 1Password listen on the same named pipe, so the
# service has to stay off.
function Disable-WindowsSshAgent {
    $service = Get-Service ssh-agent -ErrorAction SilentlyContinue
    if (-not $service -or ($service.Status -eq "Stopped" -and $service.StartType -eq "Disabled")) {
        Write-Status "Windows ssh-agent service is off" "Green"
        return
    }
    Assert-Admin "the Windows ssh-agent service conflicts with 1Password and must be disabled"
    Write-Status "Disabling the Windows ssh-agent service..."
    Set-Service ssh-agent -StartupType Disabled
    Stop-Service ssh-agent
}

function Get-AgentPublicKey {
    $keys = @(Invoke-Native $SshAdd @("-L"))
    if ($LASTEXITCODE -ne 0) {
        throw "The 1Password SSH agent is not offering any keys. Unlock 1Password, turn on Settings > Developer > Use the SSH agent, restart 1Password and try again. ssh-add said: $keys"
    }
    # Each line is "<type> <key> <title>"
    $found = @($keys | Where-Object { ($_ -split " ", 3)[2] -eq $KeyName })
    if ($found.Count -ne 1) {
        $titles = ($keys | ForEach-Object { ($_ -split " ", 3)[2] }) -join ", "
        throw "Expected one key named '$KeyName' in the 1Password agent, found $($found.Count). Pass -KeyName with one of: $titles"
    }
    $found[0]
}

function Save-PublicKey([string]$PublicKey) {
    New-Item -ItemType Directory -Path $SshDir -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $SshDir $PublicKeyName), "$PublicKey`n")
    Write-Status "Saved the public key for '$KeyName'" "Green"
}

# Takes the host key from GitHub's HTTPS API instead of trusting the first connection.
function Add-GitHubHostKey {
    $knownHosts = Join-Path $SshDir "known_hosts"
    $meta = Invoke-RestMethod "https://api.github.com/meta"
    $hostKey = @($meta.ssh_keys | Where-Object { $_ -like "ssh-ed25519 *" })[0]
    if (-not $hostKey) { throw "GitHub's API returned no ed25519 host key." }

    if (Test-Path $knownHosts) {
        $known = @(Invoke-Native $SshKeygen @("-F", "github.com", "-f", $knownHosts)) -join "`n"
        if ($known.Contains($hostKey)) {
            Write-Status "GitHub's host key is already trusted" "Green"
            return
        }
    }
    Add-Text $knownHosts "github.com $hostKey`n"
    Write-Status "Added GitHub's host key to known_hosts" "Green"
}

function Add-GitHubSshConfig {
    $config = Join-Path $SshDir "config"
    if ((Test-Path $config) -and (Select-String -Path $config -Pattern '^\s*Host\s+(.*\s)?github\.com(\s|$)' -Quiet)) {
        Write-Status "$config already has a github.com entry; leaving it as is" "Yellow"
        return
    }
    Add-Text $config @"

# GitHub via the 1Password SSH agent. The .pub file only selects which key the
# agent offers; the private key stays in 1Password.
Host github.com
    HostName github.com
    User git
    IdentityFile ~/.ssh/$PublicKeyName
    IdentitiesOnly yes

"@
    Write-Status "Added github.com to $config" "Green"
}

function Set-GitSshCommand {
    # Normally set by the tracked ~/.gitconfig
    if (git config --global --get core.sshCommand) { return }
    git config --global core.sshCommand ($Ssh -replace "\\", "/")
    Write-Status "Git now uses Windows OpenSSH" "Green"
}

# GitHub exits 1 even on success because it offers no shell, so check the message.
function Test-GitHubSsh {
    $script:SshOutput = @(Invoke-Native $Ssh @("-o", "BatchMode=yes", "-o", "ConnectTimeout=10", "-T", "git@github.com")) -join "`n"
    $script:SshOutput -match "successfully authenticated"
}

function Publish-PublicKey {
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
        throw "GitHub CLI is not installed. Run scripts\install-packages.ps1 first."
    }
    Write-Status "Signing in to GitHub to upload the public key..."
    gh auth login --hostname github.com --web --scopes "admin:public_key"
    if ($LASTEXITCODE -ne 0) { throw "gh auth login failed." }
    gh ssh-key add (Join-Path $SshDir $PublicKeyName) --title $KeyName
    if ($LASTEXITCODE -ne 0) { throw "gh ssh-key add failed." }
}

# === Main ===

Write-Status "Setting up GitHub SSH with the 1Password agent..."

Install-OpenSSHClient
Disable-WindowsSshAgent
Save-PublicKey (Get-AgentPublicKey)
Add-GitHubHostKey
Add-GitHubSshConfig
Set-GitSshCommand

if (-not (Test-GitHubSsh)) {
    # Only a rejected key is fixed by uploading it; report anything else.
    if ($SshOutput -notmatch "Permission denied \(publickey\)") {
        throw "Could not connect to GitHub over SSH: $SshOutput"
    }
    Publish-PublicKey
    if (-not (Test-GitHubSsh)) { throw "GitHub still rejects the key: $SshOutput" }
}

Write-Status "GitHub SSH works through 1Password" "Green"
