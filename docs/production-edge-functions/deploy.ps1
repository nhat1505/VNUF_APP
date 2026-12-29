$ErrorActionPreference = 'Stop'
$env:SUPABASE_TELEMETRY_DISABLED = '1'
$env:SUPABASE_NO_UPDATE_NOTIFIER = '1'

$projectRef = 'ocuqykkbohdkvbndutlc'
$stage = Join-Path $env:USERPROFILE 'Documents\Codex\vnuf-prod-ai-deploy'
$functions = Join-Path $stage 'supabase\functions'
if (-not (Test-Path -LiteralPath (Join-Path $stage 'supabase\config.toml'))) {
  supabase init --workdir $stage --yes
  if ($LASTEXITCODE -ne 0) { throw 'Could not initialize isolated Supabase workdir.' }
}
foreach ($name in @('xac-thuc-tai-khoan', 'gemini-chat')) {
  $destination = Join-Path $functions $name
  New-Item -ItemType Directory -Path $destination -Force | Out-Null
  Copy-Item -LiteralPath (Join-Path $PSScriptRoot ($name + '.ts')) -Destination (Join-Path $destination 'index.ts') -Force
}
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'msv.json') -Destination (Join-Path $functions 'xac-thuc-tai-khoan\msv.json') -Force
Write-Host "Deploying account and AI functions to VNUF APP production ($projectRef)..."
foreach ($name in @('xac-thuc-tai-khoan', 'gemini-chat')) {
  supabase functions deploy $name --project-ref $projectRef --use-api --no-verify-jwt --workdir $stage
  if ($LASTEXITCODE -ne 0) { throw "Deployment failed: $name. Run supabase login in this terminal if authentication is missing." }
}
Write-Host 'Both production AI functions deployed.'
