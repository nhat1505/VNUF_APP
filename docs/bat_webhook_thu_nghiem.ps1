$ErrorActionPreference = 'Stop'
$projectRef = 'mfibuagolgouellgeozb'
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
$tempDir = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
try {
    # Phiên PowerShell đã tạo khóa có thể dùng lại biến này.
    $secretVariable = Get-Variable -Name webhookSecret -ErrorAction SilentlyContinue
    if ($secretVariable -and $secretVariable.Value -is [string] -and $secretVariable.Value.Length -ge 32) {
        $secret = $secretVariable.Value
    } else {
        $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
        try {
            $bytes = New-Object byte[] 32
            $rng.GetBytes($bytes)
            $secret = [Convert]::ToBase64String($bytes)
        } finally { $rng.Dispose() }
    }
    if ($secret -notmatch '^[A-Za-z0-9+/=]{32,}$') { throw 'Khóa webhook không hợp lệ.' }
    New-Item -ItemType Directory -Path $tempDir | Out-Null
    $envFile = Join-Path $tempDir 'secrets.env'
    $sqlFile = Join-Path $tempDir 'webhook.sql'
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($envFile, "BAI_TAP_WEBHOOK_SECRET=$secret", $utf8)

    & supabase link --project-ref $projectRef
    if ($LASTEXITCODE -ne 0) { throw 'Liên kết dự án thất bại.' }
    $names = & supabase secrets list --project-ref $projectRef --output json
    if ($LASTEXITCODE -ne 0) { throw 'Không đọc được danh sách secrets.' }
    if (($names -join '') -notmatch 'FIREBASE_SERVICE_ACCOUNT') {
        throw 'Chưa thấy FIREBASE_SERVICE_ACCOUNT trong dự án thử nghiệm.'
    }
    & supabase secrets set --env-file $envFile --project-ref $projectRef
    if ($LASTEXITCODE -ne 0) { throw 'Đồng bộ khóa webhook thất bại.' }
    $sql = @'
create extension if not exists pg_net with schema extensions;
create extension if not exists supabase_vault with schema vault;
do $block$
begin
  if exists (select 1 from vault.decrypted_secrets where name = 'vnuf_notification_webhook') then
    perform vault.update_secret((select id from vault.secrets where name = 'vnuf_notification_webhook'), '__SECRET__');
  else
    perform vault.create_secret('__SECRET__', 'vnuf_notification_webhook');
  end if;
end
$block$;
create or replace function public.vnuf_notify_insert()
returns trigger language plpgsql security definer set search_path = '' as $fn$
declare token text;
begin
  select decrypted_secret into token from vault.decrypted_secrets
    where name = 'vnuf_notification_webhook' limit 1;
  if token is null then raise exception 'Missing notification secret'; end if;
  perform net.http_post(
    url := 'https://mfibuagolgouellgeozb.supabase.co/functions/v1/gui-thong-bao-bai-tap',
    headers := jsonb_build_object('Content-Type','application/json','x-webhook-secret',token),
    body := jsonb_build_object('type',TG_OP,'schema',TG_TABLE_SCHEMA,'table',TG_TABLE_NAME,
      'record',to_jsonb(NEW),'old_record',null)
  );
  return NEW;
end
$fn$;
revoke all on function public.vnuf_notify_insert() from public, anon, authenticated;
drop trigger if exists vnuf_notify_insert on public.ngan_hang_bai_tap;
create trigger vnuf_notify_insert after insert on public.ngan_hang_bai_tap
  for each row execute function public.vnuf_notify_insert();
'@
    [IO.File]::WriteAllText($sqlFile, $sql.Replace('__SECRET__', $secret), $utf8)
    & supabase db query --linked --file $sqlFile
    if ($LASTEXITCODE -ne 0) { throw 'Tạo webhook thất bại. Khóa đã được cập nhật, có thể chạy lại tập lệnh.' }
    Write-Host 'Đã tạo webhook INSERT bài tập trên VNUF-security-test.'
} finally {
    if (Test-Path -LiteralPath $tempDir) {
        $resolved = (Resolve-Path -LiteralPath $tempDir).Path
        $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
        if ($resolved.StartsWith($tempRoot, [StringComparison]::OrdinalIgnoreCase) -and (Split-Path -Leaf $resolved) -match '^[0-9a-f-]{36}$') {
            Remove-Item -LiteralPath $resolved -Recurse -Force
        }
    }
    Pop-Location
}
