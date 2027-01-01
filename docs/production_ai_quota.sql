-- Production AI quota for legacy MSV and Supabase Auth sessions.
-- The Edge Function alone may consume quota through the service role.
begin;
create table if not exists public.ai_legacy_quota (
  account_id text primary key,
  day_bucket date not null,
  day_count integer not null default 0,
  minute_bucket timestamptz not null,
  minute_count integer not null default 0
);
alter table public.ai_legacy_quota enable row level security;
revoke all on public.ai_legacy_quota from public, anon, authenticated;
grant all on public.ai_legacy_quota to service_role;

create or replace function public.consume_legacy_ai_quota(p_account_id text)
returns boolean language plpgsql volatile security definer set search_path = ''
as $$
declare
  current_day date := (now() at time zone 'UTC')::date;
  current_minute timestamptz := date_trunc('minute', now());
  usage_row public.ai_legacy_quota%rowtype;
  next_day_count integer;
  next_minute_count integer;
begin
  if p_account_id is null or length(p_account_id) < 2 or length(p_account_id) > 180 then
    return false;
  end if;
  perform pg_advisory_xact_lock(hashtext(p_account_id));
  insert into public.ai_legacy_quota(account_id, day_bucket, minute_bucket)
  values (p_account_id, current_day, current_minute)
  on conflict (account_id) do nothing;
  select * into usage_row from public.ai_legacy_quota
  where account_id = p_account_id for update;
  next_day_count := case when usage_row.day_bucket = current_day
    then usage_row.day_count else 0 end;
  next_minute_count := case when usage_row.minute_bucket = current_minute
    then usage_row.minute_count else 0 end;
  if next_day_count >= 80 or next_minute_count >= 5 then
    return false;
  end if;
  update public.ai_legacy_quota set
    day_bucket = current_day, day_count = next_day_count + 1,
    minute_bucket = current_minute, minute_count = next_minute_count + 1
  where account_id = p_account_id;
  return true;
end;
$$;
revoke all on function public.consume_legacy_ai_quota(text) from public, anon, authenticated;
grant execute on function public.consume_legacy_ai_quota(text) to service_role;
commit;
