$ErrorActionPreference = "Stop"

# `dot` is plain git pointed at this repo's git dir with $HOME as the work tree,
# so there is one clone, not a separate bare copy.
$repository = Join-Path $HOME "projects\win-dot"
$gitDirectory = Join-Path $repository ".git"

function Invoke-Git {
    # git reports progress on stderr, which Windows PowerShell 5.1 would turn
    # into a terminating error under "Stop". Judge it by its exit code instead.
    $ErrorActionPreference = "Continue"
    & git @args
    if ($LASTEXITCODE -ne 0) { throw "git $args failed with exit code $LASTEXITCODE" }
}

# The checkout below overwrites live files. Keep a copy of any that differ.
function Backup-ChangedFiles {
    $changed = @(Invoke-Git --git-dir="$gitDirectory" --work-tree="$HOME" diff --name-only --diff-filter=M --ignore-submodules HEAD)
    if (-not $changed) { return }

    $backup = Join-Path $HOME ".win-dot-backup\$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    foreach ($file in $changed) {
        $target = Join-Path $backup $file
        New-Item -ItemType Directory -Path (Split-Path $target) -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $HOME $file) -Destination $target
    }
    Write-Host "Backed up $($changed.Count) existing file(s) to $backup" -ForegroundColor Yellow
}

function Write-Utf8([string]$Path, [string]$Text) {
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding $false))
}

# .wslconfig and the Terminal settings have no include mechanism, so values
# that cannot work on this machine are adjusted in the live copy after checkout.
# These show up in `dot status`; do not commit them.
function Set-MachineOverrides {
    $wslConfig = Join-Path $HOME ".wslconfig"
    $ramGB = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
    $text = [IO.File]::ReadAllText($wslConfig)
    if ($text -match '(?m)^memory=(\d+)GB' -and [int]$Matches[1] -ge $ramGB) {
        $cap = $Matches[1]
        Write-Utf8 $wslConfig ($text -replace '(?m)^memory=', '# Larger than this machine''s RAM: memory=')
        Write-Host "Ignoring the ${cap}GB WSL memory cap: this machine has ${ramGB}GB" -ForegroundColor Yellow
    }

    $settings = Join-Path $env:LOCALAPPDATA "Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
    $terminal = [IO.File]::ReadAllText($settings) | ConvertFrom-Json
    if ($terminal.startupActions -match '-d (\S+)') {
        $distro = $Matches[1]
        $installed = Get-ChildItem "HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss" -ErrorAction SilentlyContinue |
            ForEach-Object { $_.GetValue("DistributionName") }
        if ($installed -notcontains $distro) {
            $pwsh = $terminal.profiles.list | Where-Object { $_.name -eq "PowerShell" } | Select-Object -First 1
            $pwsh.hidden = $false
            $terminal.defaultProfile = $pwsh.guid
            $terminal.PSObject.Properties.Remove("startupActions")
            Write-Utf8 $settings ($terminal | ConvertTo-Json -Depth 20)
            Write-Host "$distro is not installed, so Terminal opens PowerShell. Re-run this script after installing it." -ForegroundColor Yellow
        }
    }
}

if (-not (Test-Path $gitDirectory)) {
    Invoke-Git clone https://github.com/eduuh/win-dot.git $repository
}

# git submodule only works from inside the work tree.
Push-Location $HOME
try {
    Backup-ChangedFiles
    Invoke-Git --git-dir="$gitDirectory" config submodule..bin/tmux-workflow.ignore all
    Invoke-Git --git-dir="$gitDirectory" --work-tree="$HOME" checkout --force
    Set-MachineOverrides
    Invoke-Git --git-dir="$gitDirectory" --work-tree="$HOME" submodule update --init --recursive
} finally {
    Pop-Location
}

Write-Host "Git dotfiles setup complete. Restart your terminal before using 'dot'." -ForegroundColor Green
