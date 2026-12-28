-- VNUF-security-test: stable revision for optimistic writes and notifications.
create or replace function public.vnuf_touch_updated_at()
returns trigger language plpgsql set search_path = public as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

do $$
declare table_name text;
begin
  foreach table_name in array array[
    'nhat_ky_thuc_tap', 'ngan_hang_bai_tap', 'bieu_mau_chung_tu',
    'cam_nang_thuc_tap', 'tien_do_thuc_tap'
  ] loop
    execute format('alter table public.%I add column if not exists updated_at timestamptz not null default now()', table_name);
    execute format('drop trigger if exists vnuf_touch_updated_at on public.%I', table_name);
    execute format('create trigger vnuf_touch_updated_at before update on public.%I for each row execute function public.vnuf_touch_updated_at()', table_name);
  end loop;
end;
$$;
