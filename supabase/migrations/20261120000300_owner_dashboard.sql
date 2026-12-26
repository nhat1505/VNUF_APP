-- VNUF-security-test only: authenticated error reports and owner analytics.
create table if not exists public.app_error_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references auth.users(id) on delete cascade,
  account_id text not null,
  role text not null,
  title text not null check (char_length(title) between 5 and 120),
  description text not null check (char_length(description) between 10 and 2000),
  status text not null default 'open' check (status in ('open', 'resolved')),
  created_at timestamptz not null default now()
);
create index if not exists app_error_reports_recent
  on public.app_error_reports (created_at desc);

create table if not exists public.app_user_activity (
  user_id uuid primary key references auth.users(id) on delete cascade,
  last_seen_at timestamptz not null default now(),
  open_count integer not null default 1
);

create or replace function public.stamp_app_error_report()
returns trigger language plpgsql security definer set search_path = '' as $$
declare p record;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select account_id, email, role, status into p
  from public.app_profiles where id = auth.uid();
  if not found or p.status <> 'active' then raise exception 'Active profile required'; end if;
  new.reporter_id := auth.uid();
  new.account_id := coalesce(nullif(p.account_id, ''), p.email, auth.uid()::text);
  new.role := p.role;
  new.status := 'open';
  new.created_at := now();
  return new;
end;
$$;
drop trigger if exists stamp_app_error_report on public.app_error_reports;
create trigger stamp_app_error_report before insert on public.app_error_reports
  for each row execute function public.stamp_app_error_report();

alter table public.app_error_reports enable row level security;
alter table public.app_user_activity enable row level security;
revoke all on public.app_error_reports from public, anon, authenticated;
revoke all on public.app_user_activity from public, anon, authenticated;
grant insert on public.app_error_reports to authenticated;
grant all on public.app_error_reports to service_role;
grant all on public.app_user_activity to service_role;
drop policy if exists report_insert_self on public.app_error_reports;
create policy report_insert_self on public.app_error_reports for insert
  to authenticated with check (reporter_id = auth.uid());

create or replace function public.record_app_open()
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then return; end if;
  if not exists (select 1 from public.app_profiles
                 where id = auth.uid() and status = 'active') then return; end if;
  insert into public.app_user_activity (user_id) values (auth.uid())
  on conflict (user_id) do update
    set last_seen_at = now(),
        open_count = public.app_user_activity.open_count + 1;
end;
$$;
revoke all on function public.record_app_open() from public, anon;
grant execute on function public.record_app_open() to authenticated;

create or replace function public.owner_dashboard_snapshot()
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.app_profiles
    where id = auth.uid() and role = 'owner' and status = 'active'
  ) then raise exception 'Owner access required'; end if;
  return jsonb_build_object(
    'total_users', (select count(*) from public.app_profiles),
    'active_users', (select count(*) from public.app_profiles where status = 'active'),
    'students', (select count(*) from public.app_profiles where role = 'student'),
    'teachers', (select count(*) from public.app_profiles where role = 'teacher'),
    'owners', (select count(*) from public.app_profiles where role = 'owner'),
    'recent_users', (select count(*) from public.app_user_activity
                     where last_seen_at >= now() - interval '7 days'),
    'open_reports', (select count(*) from public.app_error_reports where status = 'open'),
    'users', coalesce((select jsonb_agg(row_data order by last_seen_at desc nulls last)
      from (select jsonb_build_object(
        'account_id', coalesce(nullif(p.account_id, ''), p.email, p.id::text),
        'role', p.role, 'status', p.status, 'last_seen_at', a.last_seen_at,
        'open_count', coalesce(a.open_count, 0)) as row_data, a.last_seen_at
        from public.app_profiles p left join public.app_user_activity a on a.user_id = p.id
        order by a.last_seen_at desc nulls last limit 100) q), '[]'::jsonb),
    'reports', coalesce((select jsonb_agg(row_data order by created_at desc)
      from (select jsonb_build_object(
        'id', id, 'account_id', account_id, 'role', role,
        'title', title, 'description', description, 'status', status,
        'created_at', created_at) as row_data, created_at
        from public.app_error_reports order by created_at desc limit 100) q), '[]'::jsonb)
  );
end;
$$;
revoke all on function public.owner_dashboard_snapshot() from public, anon;
grant execute on function public.owner_dashboard_snapshot() to authenticated;

create or replace function public.owner_set_report_status(p_report_id uuid, p_status text)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.app_profiles
    where id = auth.uid() and role = 'owner' and status = 'active'
  ) then raise exception 'Owner access required'; end if;
  if p_status not in ('open', 'resolved') then raise exception 'Invalid status'; end if;
  update public.app_error_reports set status = p_status where id = p_report_id;
  return found;
end;
$$;
revoke all on function public.owner_set_report_status(uuid, text) from public, anon;
grant execute on function public.owner_set_report_status(uuid, text) to authenticated;
