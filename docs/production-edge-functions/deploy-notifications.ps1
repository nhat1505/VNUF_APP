param(
    [Parameter(Mandatory = $true)]
    [string]$FirebaseServiceAccountPath
)

$ErrorActionPreference = 'Stop'
$env:SUPABASE_TELEMETRY_DISABLED = '1'
$env:SUPABASE_NO_UPDATE_NOTIFIER = '1'
$projectRef = 'ocuqykkbohdkvbndutlc'
$stage = Join-Path $env:USERPROFILE 'Documents\Codex\vnuf-prod-notification-deploy'
$destination = Join-Path $stage 'supabase\functions\gui-thong-bao-bai-tap'
$tempDir = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())

if (-not (Test-Path -LiteralPath $FirebaseServiceAccountPath -PathType Leaf)) {
    throw 'Firebase service account JSON was not found.'
}
$account = Get-Content -LiteralPath $FirebaseServiceAccountPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($account.type -ne 'service_account' -or $account.project_id -ne 'vnuf-app' -or
    [string]::IsNullOrWhiteSpace($account.private_key) -or
    [string]::IsNullOrWhiteSpace($account.client_email)) {
    throw 'The JSON is not the Firebase service account for vnuf-app.'
}

$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
try {
    $bytes = New-Object byte[] 32
    $rng.GetBytes($bytes)
    $webhookSecret = [Convert]::ToBase64String($bytes)
} finally {
    $rng.Dispose()
}

New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
try {
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    $envFile = Join-Path $tempDir 'secrets.env'
    $sqlFile = Join-Path $tempDir 'webhook.sql'
    $compactAccount = $account | ConvertTo-Json -Compress -Depth 20
    [IO.File]::WriteAllText($envFile,
        "FIREBASE_SERVICE_ACCOUNT=$compactAccount`nBAI_TAP_WEBHOOK_SECRET=$webhookSecret`n", $utf8)

    if (-not (Test-Path -LiteralPath (Join-Path $stage 'supabase\config.toml'))) {
        supabase init --workdir $stage --yes
        if ($LASTEXITCODE -ne 0) { throw 'Could not initialize isolated Supabase workdir.' }
    }
    New-Item -ItemType Directory -Path $destination -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot '..\..\supabase\functions\gui-thong-bao-bai-tap\index.ts') `
        -Destination (Join-Path $destination 'index.ts') -Force

    supabase secrets set --env-file $envFile --project-ref $projectRef
    if ($LASTEXITCODE -ne 0) { throw 'Could not set production FCM secrets.' }
    supabase functions deploy gui-thong-bao-bai-tap --project-ref $projectRef `
        --use-api --no-verify-jwt --workdir $stage
    if ($LASTEXITCODE -ne 0) { throw 'Could not deploy production FCM function.' }

    $sql = @'
begin;
set local lock_timeout = '5s';
create extension if not exists pg_net with schema extensions;
create extension if not exists supabase_vault with schema vault;

create table if not exists public.thong_bao_nha_phat_hanh (
  id uuid primary key default gen_random_uuid(),
  tieu_de text not null check (char_length(tieu_de) between 1 and 100),
  noi_dung text not null check (char_length(noi_dung) between 1 and 500),
  created_at timestamptz not null default now()
);
alter table public.thong_bao_nha_phat_hanh enable row level security;
revoke all on public.thong_bao_nha_phat_hanh from public, anon, authenticated;
grant select on public.thong_bao_nha_phat_hanh to anon, authenticated;
grant all on public.thong_bao_nha_phat_hanh to service_role;
drop policy if exists publisher_announcements_read on public.thong_bao_nha_phat_hanh;
create policy publisher_announcements_read on public.thong_bao_nha_phat_hanh
  for select to anon, authenticated using (true);

do $block$
begin
  if exists (select 1 from vault.decrypted_secrets where name = 'vnuf_prod_notification_webhook') then
    perform vault.update_secret(
      (select id from vault.secrets where name = 'vnuf_prod_notification_webhook'), '__SECRET__');
  else
    perform vault.create_secret('__SECRET__', 'vnuf_prod_notification_webhook');
  end if;
end
$block$;

create or replace function public.vnuf_prod_notify_content()
returns trigger language plpgsql security definer set search_path = '' as $fn$
declare token text; old_data jsonb;
begin
  select decrypted_secret into token from vault.decrypted_secrets
    where name = 'vnuf_prod_notification_webhook' limit 1;
  if token is null then raise exception 'Missing production notification secret'; end if;
  if TG_OP = 'UPDATE' then old_data := to_jsonb(OLD); end if;
  perform net.http_post(
    url := 'https://ocuqykkbohdkvbndutlc.supabase.co/functions/v1/gui-thong-bao-bai-tap',
    headers := jsonb_build_object('Content-Type','application/json','x-webhook-secret',token),
    body := jsonb_build_object('type',TG_OP,'schema',TG_TABLE_SCHEMA,'table',TG_TABLE_NAME,
      'record',to_jsonb(NEW),'old_record',old_data)
  );
  return NEW;
end
$fn$;
revoke all on function public.vnuf_prod_notify_content() from public, anon, authenticated;

do $block$
declare table_name text;
begin
  foreach table_name in array array[
    'ngan_hang_bai_tap', 'bieu_mau_chung_tu', 'cam_nang_thuc_tap',
    'tien_do_thuc_tap', 'nhat_ky_thuc_tap', 'thong_bao_nha_phat_hanh'
  ] loop
    if to_regclass(format('public.%I', table_name)) is null then
      raise exception 'Missing production table: %', table_name;
    end if;
    execute format('drop trigger if exists vnuf_prod_notify_content on public.%I', table_name);
    if table_name in ('nhat_ky_thuc_tap', 'thong_bao_nha_phat_hanh') then
      execute format('create trigger vnuf_prod_notify_content after insert on public.%I for each row execute function public.vnuf_prod_notify_content()', table_name);
    else
      execute format('create trigger vnuf_prod_notify_content after insert or update on public.%I for each row execute function public.vnuf_prod_notify_content()', table_name);
    end if;
  end loop;
end
$block$;
commit;
'@
    [IO.File]::WriteAllText($sqlFile, $sql.Replace('__SECRET__', $webhookSecret), $utf8)
    Push-Location $stage
    try {
        supabase link --project-ref $projectRef
        if ($LASTEXITCODE -ne 0) { throw 'Could not link production database.' }
        supabase db query --linked --file $sqlFile
        if ($LASTEXITCODE -ne 0) { throw 'Could not install production FCM webhooks.' }
    } finally {
        Pop-Location
    }
    Write-Host 'Production FCM secrets, function and webhooks are configured.'
} finally {
    if (Test-Path -LiteralPath $tempDir) {
        $resolved = (Resolve-Path -LiteralPath $tempDir).Path
        $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
        if ($resolved.StartsWith($tempRoot, [StringComparison]::OrdinalIgnoreCase) -and
            (Split-Path -Leaf $resolved) -match '^[0-9a-f-]{36}$') {
            Remove-Item -LiteralPath $resolved -Recurse -Force
        }
    }
}
