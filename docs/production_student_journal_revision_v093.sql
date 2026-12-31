-- Apply to VNUF APP production after production_sync_revisions.sql and
-- production_sync_access_v093.sql. The same function may be installed on test.
-- A student can revise only their own journal after a teacher requests changes.
begin;

create or replace function public.vnuf_revise_student_journal(
  p_id text,
  p_expected_updated_at timestamptz,
  p_ngay text,
  p_noi_dung text,
  p_chung_tu text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_account_id text;
  v_updated_id text;
begin
  select account_id into v_account_id
  from public.app_profiles
  where id = auth.uid() and role = 'student' and status = 'active';

  if v_account_id is null or p_id is null or p_expected_updated_at is null
     or nullif(trim(p_ngay), '') is null
     or nullif(trim(p_noi_dung), '') is null
     or length(p_ngay) > 40 or length(p_noi_dung) > 10000
     or length(coalesce(p_chung_tu, '')) > 2000 then
    return false;
  end if;

  update public.nhat_ky_thuc_tap
  set ngay = trim(p_ngay),
      "noiDung" = trim(p_noi_dung),
      "chungTu" = coalesce(nullif(trim(p_chung_tu), ''), 'Không có'),
      "trangThai" = 'Chờ duyệt'
  where id = p_id
    and "maSV" = v_account_id
    and "trangThai" = 'Yêu cầu sửa'
    and updated_at = p_expected_updated_at
  returning id into v_updated_id;

  return v_updated_id is not null;
end;
$$;

revoke all on function public.vnuf_revise_student_journal(
  text, timestamptz, text, text, text) from public, anon;
grant execute on function public.vnuf_revise_student_journal(
  text, timestamptz, text, text, text) to authenticated;

commit;
