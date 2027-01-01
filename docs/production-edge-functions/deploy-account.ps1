$ErrorActionPreference = 'Stop'
$env:SUPABASE_TELEMETRY_DISABLED = '1'
$env:SUPABASE_NO_UPDATE_NOTIFIER = '1'

$projectRef = 'ocuqykkbohdkvbndutlc'
$stage = Join-Path $env:USERPROFILE 'Documents\Codex\vnuf-prod-account-deploy'
$destination = Join-Path $stage 'supabase\functions\xac-thuc-tai-khoan'
if (-not (Test-Path -LiteralPath (Join-Path $stage 'supabase\config.toml'))) {
  supabase init --workdir $stage --yes
  if ($LASTEXITCODE -ne 0) { throw 'Could not initialize isolated Supabase workdir.' }
}
New-Item -ItemType Directory -Path $destination -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'xac-thuc-tai-khoan.ts') -Destination (Join-Path $destination 'index.ts') -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'msv.json') -Destination (Join-Path $destination 'msv.json') -Force
supabase functions deploy xac-thuc-tai-khoan --project-ref $projectRef --use-api --no-verify-jwt --workdir $stage
if ($LASTEXITCODE -ne 0) { throw 'Production account function deployment failed.' }
Write-Host 'Production account function deployed.'
