-- Production-only owner access. This does not modify legacy MSV tables.
begin;

create table if not exists public.app_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null unique,
  account_id text unique,
  role text not null check (role in ('student', 'teacher', 'owner')),
  status text not null check (status in ('pending', 'active', 'suspended')),
  created_at timestamptz not null default now()
);

alter table public.app_profiles enable row level security;
revoke all on public.app_profiles from public, anon, authenticated;
grant select on public.app_profiles to authenticated;
grant all on public.app_profiles to service_role;
drop policy if exists app_profiles_read_self on public.app_profiles;
create policy app_profiles_read_self on public.app_profiles
  for select to authenticated using (id = (select auth.uid()));

create or replace function public.current_owner_access()
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.app_profiles
    where id = (select auth.uid()) and role = 'owner' and status = 'active'
  );
$$;
revoke all on function public.current_owner_access() from public, anon;
grant execute on function public.current_owner_access() to authenticated;

-- v0.9.1 production analytics covers Auth profiles only. Legacy MSV accounts
-- are intentionally excluded until the v0.9.2 account migration is designed.
-- For combined registered-account counts, apply production_owner_statistics.sql
-- after this bootstrap script.
create or replace function public.owner_dashboard_snapshot()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.current_owner_access() then
    raise exception 'Owner access required';
  end if;
  return jsonb_build_object(
    'total_users', (select count(*) from public.app_profiles),
    'active_users', (select count(*) from public.app_profiles where status = 'active'),
    'students', (select count(*) from public.app_profiles where role = 'student'),
    'teachers', (select count(*) from public.app_profiles where role = 'teacher'),
    'owners', (select count(*) from public.app_profiles where role = 'owner'),
    'recent_users', 0,
    'open_reports', 0,
    'users', coalesce((
      select jsonb_agg(jsonb_build_object(
        'account_id', coalesce(p.account_id, p.email),
        'role', p.role, 'status', p.status,
        'last_seen_at', null, 'open_count', 0
      ))
      from (select account_id, email, role, status from public.app_profiles
            order by created_at desc limit 100) p
    ), '[]'::jsonb),
    'reports', '[]'::jsonb,
    'data_scope', 'auth_profiles_only'
  );
end;
$$;
revoke all on function public.owner_dashboard_snapshot() from public, anon;
grant execute on function public.owner_dashboard_snapshot() to authenticated;

-- Grant the owner role only after separately verifying the Auth UID and email.
-- The production owner grant was applied manually; no personal UID is stored here.
commit;
