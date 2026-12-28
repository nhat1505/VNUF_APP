-- VNUF-security-test: one app profile per legacy account and no recovery
-- for a student whose account was disabled after a code was issued.
create unique index if not exists app_profiles_one_account_id
  on public.app_profiles (account_id) where account_id is not null;

create or replace function public.claim_password_recovery(
  p_account_id text, p_code_hash text
) returns uuid
language plpgsql security definer set search_path = public
as $$
declare
  r public.password_recovery_requests%rowtype;
begin
  select * into r from public.password_recovery_requests
  where account_id = p_account_id and status = 'issued'
  order by issued_at desc limit 1 for update;
  if not found then return null; end if;

  if not exists (
    select 1 from public.app_profiles p
    where p.id = r.user_id and p.account_id = r.account_id
      and p.role = 'student' and p.status = 'active'
  ) then
    update public.password_recovery_requests
      set status = 'denied', code_hash = null, code_expires_at = null
      where id = r.id;
    return null;
  end if;
  if r.code_expires_at <= now() then
    update public.password_recovery_requests set status = 'expired' where id = r.id;
    return null;
  end if;
  if r.code_hash is null or r.code_hash <> p_code_hash then
    update public.password_recovery_requests
      set attempts = least(attempts + 1, 5),
          status = case when attempts + 1 >= 5 then 'expired' else status end
      where id = r.id;
    return null;
  end if;
  update public.password_recovery_requests
    set status = 'processing' where id = r.id;
  return r.user_id;
end;
$$;
revoke all on function public.claim_password_recovery(text, text)
  from public, anon, authenticated;
grant execute on function public.claim_password_recovery(text, text)
  to service_role;
