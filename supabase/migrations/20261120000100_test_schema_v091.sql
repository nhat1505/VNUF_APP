-- VNUF-security-test only. Existing legacy tables in this project were empty
-- scaffolds with bigint IDs; the app uses string IDs and named fields.
alter table public.nhat_ky_thuc_tap alter column id drop identity if exists;
alter table public.ngan_hang_bai_tap alter column id drop identity if exists;
alter table public.bieu_mau_chung_tu alter column id drop identity if exists;
alter table public.cam_nang_thuc_tap alter column id drop identity if exists;
alter table public.tien_do_thuc_tap alter column id drop identity if exists;
alter table public.he_thong_tai_khoan alter column id drop identity if exists;
alter table public.nhat_ky_thuc_tap alter column id type text using id::text;
alter table public.ngan_hang_bai_tap alter column id type text using id::text;
alter table public.bieu_mau_chung_tu alter column id type text using id::text;
alter table public.cam_nang_thuc_tap alter column id type text using id::text;
alter table public.tien_do_thuc_tap alter column id type text using id::text;
alter table public.he_thong_tai_khoan alter column id type text using id::text;

alter table public.nhat_ky_thuc_tap
  add column if not exists "tenSV" text,
  add column if not exists ngay text,
  add column if not exists "noiDung" text,
  add column if not exists "chungTu" text,
  add column if not exists thoi_gian_tao timestamptz not null default now();
alter table public.ngan_hang_bai_tap
  add column if not exists "monHoc" text,
  add column if not exists "tieuDe" text,
  add column if not exists "noiDung" text,
  add column if not exists "ngayTao" text,
  add column if not exists thoi_gian_tao timestamptz not null default now();
alter table public.bieu_mau_chung_tu
  add column if not exists "tenBieuMau" text,
  add column if not exists "moTa" text,
  add column if not exists "ngayCapNhat" text,
  add column if not exists "linkWord" text,
  add column if not exists "hinhAnhLocalPath" text,
  add column if not exists thoi_gian_tao timestamptz not null default now();
alter table public.cam_nang_thuc_tap
  add column if not exists "tieuDe" text,
  add column if not exists "noiDung" text,
  add column if not exists thoi_gian_tao timestamptz not null default now();
alter table public.tien_do_thuc_tap
  add column if not exists tuan text,
  add column if not exists viec text,
  add column if not exists "hanNop" text,
  add column if not exists thoi_gian_tao timestamptz not null default now();
alter table public.he_thong_tai_khoan
  add column if not exists "duLieuJson" jsonb;
alter table public.app_profiles
  add column if not exists recovery_email text;

create table if not exists public.thong_bao_nha_phat_hanh (
  id uuid primary key default gen_random_uuid(),
  tieu_de text not null check (char_length(tieu_de) between 1 and 100),
  noi_dung text not null check (char_length(noi_dung) between 1 and 500),
  created_at timestamptz not null default now()
);
alter table public.thong_bao_nha_phat_hanh enable row level security;
revoke all on table public.thong_bao_nha_phat_hanh from public, anon, authenticated;
grant select on table public.thong_bao_nha_phat_hanh to anon, authenticated;
grant all on table public.thong_bao_nha_phat_hanh to service_role;
drop policy if exists publisher_announcements_read on public.thong_bao_nha_phat_hanh;
create policy publisher_announcements_read on public.thong_bao_nha_phat_hanh
  for select to anon, authenticated using (true);
