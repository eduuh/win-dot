# opa - `op` as this machine's agent service account, so it never prompts.
#   opa read op://agent-dev/openai/credential
#   opa --set-token <file>   store the token held in <file>
# Token: %LOCALAPPDATA%\opa\token, encrypted with DPAPI for this Windows user.
# --print-token is for the Git Bash wrapper next to this file.
$ErrorActionPreference = 'Stop'
$store = Join-Path $env:LOCALAPPDATA 'opa\token'

if ($args.Count -eq 2 -and $args[0] -eq '--set-token') {
    $plain = (Get-Content -LiteralPath $args[1] -Raw).Trim()
    if (-not $plain.StartsWith('ops_')) { [Console]::Error.WriteLine('opa: not a service account token'); exit 1 }
    New-Item -ItemType Directory -Force (Split-Path $store) | Out-Null
    ConvertTo-SecureString $plain -AsPlainText -Force | ConvertFrom-SecureString | Set-Content -LiteralPath $store
    exit 0
}

if (-not (Test-Path -LiteralPath $store)) {
    [Console]::Error.WriteLine("opa: no agent token at $store")
    exit 1
}
$token = Get-Content -LiteralPath $store -Raw | ForEach-Object Trim | ConvertTo-SecureString | ConvertFrom-SecureString -AsPlainText
if ($args.Count -eq 1 -and $args[0] -eq '--print-token') { [Console]::Out.Write($token); exit 0 }

$previous = $env:OP_SERVICE_ACCOUNT_TOKEN
try {
    $env:OP_SERVICE_ACCOUNT_TOKEN = $token
    & op @args
    $code = $LASTEXITCODE
} finally {
    $env:OP_SERVICE_ACCOUNT_TOKEN = $previous
}
exit $code
