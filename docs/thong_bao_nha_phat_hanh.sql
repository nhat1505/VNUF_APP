-- Chạy trong SQL Editor của dự án thử nghiệm bằng tài khoản quản trị.
-- Chỉ quản trị cơ sở dữ liệu và service_role được tạo thông báo.
create table if not exists public.thong_bao_nha_phat_hanh (
  id uuid primary key default gen_random_uuid(),
  tieu_de text not null check (char_length(tieu_de) between 1 and 100),
  noi_dung text not null check (char_length(noi_dung) between 1 and 500),
  created_at timestamptz not null default now()
);
alter table public.thong_bao_nha_phat_hanh enable row level security;
revoke all on table public.thong_bao_nha_phat_hanh from public, anon, authenticated;
-- Nội dung phát hành là thông tin công khai trong ứng dụng.
grant select on table public.thong_bao_nha_phat_hanh to anon, authenticated;
create policy publisher_announcements_read on public.thong_bao_nha_phat_hanh
  for select to anon, authenticated using (true);
grant all on table public.thong_bao_nha_phat_hanh to service_role;
