-- VNUF APP production only: recovery for legacy MSV password accounts.
-- Run this file by itself. Earlier supabase/migrations files target test.
begin;
set local lock_timeout = '5s';

alter table public.tai_khoan_dang_nhap
  add column if not exists recovery_email text;

create table if not exists public.legacy_password_recovery_requests (
  id uuid primary key default gen_random_uuid(),
  account_id text not null,
  recovery_email text not null,
  status text not null default 'pending'
    check (status in ('pending', 'issued', 'used', 'denied', 'expired')),
  code_hash text,
  code_expires_at timestamptz,
  attempts integer not null default 0 check (attempts between 0 and 5),
  requested_at timestamptz not null default now(),
  issued_at timestamptz,
  approved_by uuid references auth.users(id),
  completed_at timestamptz
);
create unique index if not exists legacy_recovery_one_open_per_account
  on public.legacy_password_recovery_requests (account_id)
  where status in ('pending', 'issued');
create index if not exists legacy_recovery_recent
  on public.legacy_password_recovery_requests (requested_at desc);

alter table public.legacy_password_recovery_requests enable row level security;
revoke all on public.legacy_password_recovery_requests
  from public, anon, authenticated;
grant all on public.legacy_password_recovery_requests to service_role;

-- One transaction consumes the code and changes the legacy password. A retry
-- cannot reuse the same code, and a failed password write does not consume it.
create or replace function public.complete_legacy_password_recovery(
  p_account_id text, p_code_hash text, p_new_password_hash text, p_new_salt text
) returns boolean
language plpgsql security definer set search_path = public
as $$
declare
  r public.legacy_password_recovery_requests%rowtype;
begin
  select * into r from public.legacy_password_recovery_requests
    where account_id = p_account_id and status = 'issued'
    order by issued_at desc limit 1 for update;
  if not found then return false; end if;

  if r.code_expires_at is null or r.code_expires_at <= now() then
    update public.legacy_password_recovery_requests
      set status = 'expired', code_hash = null where id = r.id;
    return false;
  end if;
  if r.code_hash is null or r.code_hash <> p_code_hash then
    update public.legacy_password_recovery_requests
      set attempts = least(attempts + 1, 5),
          status = case when attempts + 1 >= 5 then 'expired' else status end,
          code_hash = case when attempts + 1 >= 5 then null else code_hash end
      where id = r.id;
    return false;
  end if;

  update public.tai_khoan_dang_nhap
    set mat_khau_hash = p_new_password_hash, salt = p_new_salt,
        so_lan_sai = 0
    where tai_khoan = p_account_id and recovery_email = r.recovery_email;
  if not found then
    update public.legacy_password_recovery_requests
      set status = 'denied', code_hash = null where id = r.id;
    return false;
  end if;
  update public.legacy_password_recovery_requests
    set status = 'used', code_hash = null, completed_at = now()
    where id = r.id;
  return true;
end;
$$;
revoke all on function public.complete_legacy_password_recovery(text,text,text,text)
  from public, anon, authenticated;
grant execute on function public.complete_legacy_password_recovery(text,text,text,text)
  to service_role;

commit;
