-- Production: count accounts that have completed the legacy MSV password setup
-- alongside Supabase Auth profiles. The legacy table does not record app opens
-- or authenticated error reports, so those metrics remain unavailable.
begin;

create or replace function public.owner_dashboard_snapshot()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare snapshot jsonb;
begin
  if not public.current_owner_access() then
    raise exception 'Owner access required';
  end if;

  with account_rows as (
    select p.role, (p.status = 'active') as can_sign_in, false as legacy
    from public.app_profiles p
    union all
    select case when l.tai_khoan = 'vnuf2026admin' then 'teacher'
                else 'student' end as role,
           (coalesce(l.so_lan_sai, 0) < 5) as can_sign_in,
           true as legacy
    from public.tai_khoan_dang_nhap l
    where not exists (
      select 1 from public.app_profiles p where p.account_id = l.tai_khoan
    )
  )
  select jsonb_build_object(
    'total_users', (select count(*) from account_rows),
    'active_users', (select count(*) from account_rows where can_sign_in),
    'students', (select count(*) from account_rows where role = 'student'),
    'teachers', (select count(*) from account_rows where role = 'teacher'),
    'owners', (select count(*) from account_rows where role = 'owner'),
    'legacy_accounts', (select count(*) from account_rows where legacy),
    'recent_users', null,
    'open_reports', null,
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
    'data_scope', 'registered_legacy_and_auth'
  ) into snapshot;

  return snapshot;
end;
$$;

revoke all on function public.owner_dashboard_snapshot() from public, anon;
grant execute on function public.owner_dashboard_snapshot() to authenticated;
commit;
