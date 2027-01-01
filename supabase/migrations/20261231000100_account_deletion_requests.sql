-- Apply separately to test and production after reviewing account/data retention.
-- Only a signed-in account can request/cancel its own deletion. No direct table
-- writes are granted to the app. Processing after 30 days is a separate server
-- action so related academic records can be reviewed before removal.
begin;

create table if not exists public.app_account_deletion_requests (
  user_id uuid primary key references auth.users(id) on delete cascade,
  account_id text,
  role text not null check (role in ('student', 'teacher', 'owner')),
  status text not null check (status in ('requested', 'cancelled', 'processing', 'failed')),
  requested_at timestamptz not null,
  delete_after timestamptz not null,
  processing_at timestamptz,
  cancelled_at timestamptz,
  constraint deletion_wait_30_days check
    (delete_after >= requested_at + interval '30 days')
);
create index if not exists app_account_deletion_due
  on public.app_account_deletion_requests (delete_after)
  where status = 'requested';
alter table public.app_account_deletion_requests enable row level security;
revoke all on public.app_account_deletion_requests from public, anon, authenticated;
grant all on public.app_account_deletion_requests to service_role;

create or replace function public.my_account_deletion_request()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare r public.app_account_deletion_requests%rowtype;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select * into r from public.app_account_deletion_requests
    where user_id = auth.uid();
  if not found then return null; end if;
  return jsonb_build_object('status', r.status,
    'requested_at', r.requested_at, 'delete_after', r.delete_after);
end;
$$;

create or replace function public.request_account_deletion()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare p record; r public.app_account_deletion_requests%rowtype;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select account_id, role, status into p from public.app_profiles
    where id = auth.uid();
  if not found or p.status <> 'active' then
    raise exception 'Active profile required';
  end if;
  select * into r from public.app_account_deletion_requests
    where user_id = auth.uid() for update;
  if found and r.status in ('requested', 'processing') then
    return public.my_account_deletion_request();
  end if;
  if found and r.status = 'failed' then
    raise exception 'Deletion is already being processed';
  end if;
  insert into public.app_account_deletion_requests
    (user_id, account_id, role, status, requested_at, delete_after, cancelled_at)
  values (auth.uid(), p.account_id, p.role, 'requested', now(),
          now() + interval '30 days', null)
  on conflict (user_id) do update set
    account_id = excluded.account_id, role = excluded.role,
    status = 'requested', requested_at = excluded.requested_at,
    delete_after = excluded.delete_after, cancelled_at = null,
    processing_at = null;
  return public.my_account_deletion_request();
end;
$$;

create or replace function public.cancel_account_deletion()
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  update public.app_account_deletion_requests
  set status = 'cancelled', cancelled_at = now()
  where user_id = auth.uid() and status = 'requested'
    and delete_after > now();
  return found;
end;
$$;

-- The worker claims one due row with an atomic UPDATE. A cancellation is only
-- allowed before the deadline, so the two actions cannot race after 30 days.
-- This function is intentionally not executable by the client app.
create or replace function public.claim_due_account_deletion(p_user_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare r public.app_account_deletion_requests%rowtype;
begin
  if auth.role() <> 'service_role' then
    raise exception 'Service role required';
  end if;
  update public.app_account_deletion_requests
  set status = 'processing', processing_at = now()
  where user_id = p_user_id and delete_after <= now()
    and (status in ('requested', 'failed') or
      (status = 'processing' and processing_at < now() - interval '1 hour'))
  returning * into r;
  if not found then return null; end if;
  return jsonb_build_object('user_id', r.user_id,
    'account_id', r.account_id, 'role', r.role);
end;
$$;

revoke all on function public.my_account_deletion_request() from public, anon;
revoke all on function public.request_account_deletion() from public, anon;
revoke all on function public.cancel_account_deletion() from public, anon;
revoke all on function public.claim_due_account_deletion(uuid)
  from public, anon, authenticated;
grant execute on function public.my_account_deletion_request() to authenticated;
grant execute on function public.request_account_deletion() to authenticated;
grant execute on function public.cancel_account_deletion() to authenticated;
grant execute on function public.claim_due_account_deletion(uuid) to service_role;
commit;
