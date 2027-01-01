-- Run separately in each Supabase project, after saving these two Vault
-- secrets in that project's SQL Editor (never commit their values):
--   vnuf_deletion_project_url  = https://<project-ref>.supabase.co
--   vnuf_deletion_service_role = that project's legacy service_role JWT
-- The worker keeps JWT verification enabled and checks the service key again.
create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net with schema extensions;

do $$
begin
  if (select count(*) from vault.decrypted_secrets
      where name in ('vnuf_deletion_project_url',
                     'vnuf_deletion_service_role')) <> 2 then
    raise exception 'Missing VNUF account deletion Vault secrets';
  end if;
end;
$$;

select cron.schedule(
  'vnuf-account-deletion-daily',
  '0 2 * * *',
  $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets
              where name = 'vnuf_deletion_project_url') ||
             '/functions/v1/xu-ly-xoa-tai-khoan',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'apikey', (select decrypted_secret from vault.decrypted_secrets
                   where name = 'vnuf_deletion_service_role'),
        'Authorization', 'Bearer ' ||
          (select decrypted_secret from vault.decrypted_secrets
           where name = 'vnuf_deletion_service_role')
      ),
      body := '{"action":"process_due"}'::jsonb
    );
  $job$
);
