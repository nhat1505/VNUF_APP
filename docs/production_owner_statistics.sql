-- Production: count accounts that have completed the legacy MSV password setup
-- alongside Supabase Auth profiles. Only owner/active receives the directory.
-- Legacy phone numbers are masked; passwords and salts are never returned.
-- The legacy table does not record app opens or authenticated error reports.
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
    select p.role,
           (p.status = 'active' and coalesce(l.so_lan_sai, 0) < 5) as can_sign_in,
           (l.tai_khoan is not null) as legacy
    from public.app_profiles p
    left join public.tai_khoan_dang_nhap l on l.tai_khoan = p.account_id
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
      select jsonb_agg(u.row_data order by u.sort_group, u.account_id)
      from (
        select coalesce(p.account_id, p.email) as account_id,
               0 as sort_group,
               jsonb_build_object(
                 'account_id', coalesce(p.account_id, p.email),
                 'role', p.role,
                 'status', case when p.status = 'active' and
                                coalesce(l.so_lan_sai, 0) >= 5
                                then 'locked' else p.status end,
                 'source', case when l.tai_khoan is null then 'auth'
                                else 'legacy_auth' end,
                 'email', case when l.tai_khoan is null then p.email
                                else l.recovery_email end,
                 'phone_masked', case when nullif(btrim(l.sdt), '') is null
                                      then null else '***' || right(btrim(l.sdt), 3) end,
                 'created_at', p.created_at,
                 'last_seen_at', null, 'open_count', 0
               ) as row_data
        from public.app_profiles p
        left join public.tai_khoan_dang_nhap l on l.tai_khoan = p.account_id
        union all
        select l.tai_khoan as account_id,
               1 as sort_group,
               jsonb_build_object(
                 'account_id', l.tai_khoan,
                 'role', case when l.tai_khoan = 'vnuf2026admin'
                              then 'teacher' else 'student' end,
                 'status', case when coalesce(l.so_lan_sai, 0) >= 5
                                then 'locked' else 'active' end,
                 'source', 'legacy', 'email', null,
                 'phone_masked', case when nullif(btrim(l.sdt), '') is null
                                       then null else '***' || right(btrim(l.sdt), 3) end,
                 'created_at', null,
                 'last_seen_at', null, 'open_count', 0
               ) as row_data
        from public.tai_khoan_dang_nhap l
        where not exists (
          select 1 from public.app_profiles p where p.account_id = l.tai_khoan
        )
        order by sort_group, account_id
        limit 100
      ) u
    ), '[]'::jsonb),
    'reports', '[]'::jsonb,
    'data_scope', 'registered_legacy_and_auth',
    'directory_scope', 'registered_accounts'
  ) into snapshot;

  return snapshot;
end;
$$;

revoke all on function public.owner_dashboard_snapshot() from public, anon;
grant execute on function public.owner_dashboard_snapshot() to authenticated;
commit;
