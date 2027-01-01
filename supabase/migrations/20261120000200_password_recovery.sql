-- Run on VNUF-security-test only. Client roles have no direct table access.
create table if not exists public.password_recovery_requests (
  id uuid primary key default gen_random_uuid(),
  account_id text not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  recovery_email text not null,
  status text not null default 'pending'
    check (status in ('pending', 'issued', 'processing', 'used', 'denied', 'expired')),
  code_hash text,
  code_expires_at timestamptz,
  attempts integer not null default 0 check (attempts between 0 and 5),
  requested_at timestamptz not null default now(),
  issued_at timestamptz,
  approved_by uuid references auth.users(id),
  completed_at timestamptz
);

create unique index if not exists password_recovery_one_open_per_account
  on public.password_recovery_requests (account_id)
  where status in ('pending', 'issued', 'processing');
create index if not exists password_recovery_recent
  on public.password_recovery_requests (requested_at desc);

alter table public.password_recovery_requests enable row level security;
revoke all on public.password_recovery_requests from public, anon, authenticated;
grant all on public.password_recovery_requests to service_role;

-- Called only by the Edge Function's service-role client. Locks the row so two
-- concurrent submissions cannot consume the same code twice.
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
revoke all on function public.claim_password_recovery(text, text) from public, anon, authenticated;
grant execute on function public.claim_password_recovery(text, text) to service_role;
