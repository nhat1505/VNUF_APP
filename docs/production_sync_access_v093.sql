-- Apply after deploying xac-thuc-tai-khoan with the legacy Auth bridge.
-- Existing permissive policies are retained; these restrictive policies AND
-- with them. Anon table privileges are revoked so a publishable key alone
-- cannot read or mutate study data.
begin;

create or replace function public.vnuf_active_role()
returns text language sql stable security definer set search_path = ''
as $$
  select role from public.app_profiles
  where id = (select auth.uid()) and status = 'active'
$$;
create or replace function public.vnuf_active_account_id()
returns text language sql stable security definer set search_path = ''
as $$
  select account_id from public.app_profiles
  where id = (select auth.uid()) and status = 'active'
$$;
revoke all on function public.vnuf_active_role() from public, anon;
revoke all on function public.vnuf_active_account_id() from public, anon;
grant execute on function public.vnuf_active_role() to authenticated;
grant execute on function public.vnuf_active_account_id() to authenticated;

do $$
declare t text;
begin
  foreach t in array array[
    'ngan_hang_bai_tap', 'bieu_mau_chung_tu',
    'cam_nang_thuc_tap', 'tien_do_thuc_tap', 'he_thong_tai_khoan'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
    execute format('drop policy if exists vnuf_v093_read on public.%I', t);
    execute format('drop policy if exists vnuf_v093_insert on public.%I', t);
    execute format('drop policy if exists vnuf_v093_update on public.%I', t);
    execute format('drop policy if exists vnuf_v093_delete on public.%I', t);
    execute format('create policy vnuf_v093_read on public.%I as restrictive for select to authenticated using (public.vnuf_active_role() in (''student'', ''teacher'', ''owner''))', t);
    execute format('create policy vnuf_v093_insert on public.%I as restrictive for insert to authenticated with check (public.vnuf_active_role() in (''teacher'', ''owner''))', t);
    execute format('create policy vnuf_v093_update on public.%I as restrictive for update to authenticated using (public.vnuf_active_role() in (''teacher'', ''owner'')) with check (public.vnuf_active_role() in (''teacher'', ''owner''))', t);
    execute format('create policy vnuf_v093_delete on public.%I as restrictive for delete to authenticated using (public.vnuf_active_role() in (''teacher'', ''owner''))', t);
  end loop;
end;
$$;

alter table public.nhat_ky_thuc_tap enable row level security;
revoke all on public.nhat_ky_thuc_tap from public, anon;
grant select, insert, update, delete on public.nhat_ky_thuc_tap to authenticated;
drop policy if exists vnuf_v093_read on public.nhat_ky_thuc_tap;
drop policy if exists vnuf_v093_insert on public.nhat_ky_thuc_tap;
drop policy if exists vnuf_v093_update on public.nhat_ky_thuc_tap;
drop policy if exists vnuf_v093_delete on public.nhat_ky_thuc_tap;
create policy vnuf_v093_read on public.nhat_ky_thuc_tap
  as restrictive for select to authenticated using (
    public.vnuf_active_role() in ('teacher', 'owner') or
    (public.vnuf_active_role() = 'student' and
      "maSV" = public.vnuf_active_account_id())
  );
create policy vnuf_v093_insert on public.nhat_ky_thuc_tap
  as restrictive for insert to authenticated with check (
    public.vnuf_active_role() = 'student' and
    "maSV" = public.vnuf_active_account_id() and
    "trangThai" = 'Chờ duyệt'
  );
create policy vnuf_v093_update on public.nhat_ky_thuc_tap
  as restrictive for update to authenticated
  using (public.vnuf_active_role() in ('teacher', 'owner'))
  with check (public.vnuf_active_role() in ('teacher', 'owner'));
create policy vnuf_v093_delete on public.nhat_ky_thuc_tap
  as restrictive for delete to authenticated using (
    public.vnuf_active_role() in ('teacher', 'owner') or
    (public.vnuf_active_role() = 'student' and
      "maSV" = public.vnuf_active_account_id())
  );

commit;
