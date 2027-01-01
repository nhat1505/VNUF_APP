// supabase/functions/xac-thuc-tai-khoan/index.ts
//
// Edge Function xử lý MỌI thao tác liên quan tới mật khẩu tài khoản
// (bảng "tai_khoan_dang_nhap"). Chạy trên server với SERVICE ROLE KEY,
// không bao giờ gửi mat_khau_hash / salt về phía client.
//
// Vì sao cần function này: trước đây Flutter app dùng ANON KEY để SELECT
// thẳng cột mat_khau_hash + salt từ bảng "tai_khoan_dang_nhap" rồi so sánh
// ngay trên máy. Anon key KHÔNG PHẢI bí mật (ai decompile app hoặc bắt gói
// tin cũng lấy được), nên nếu RLS cho phép SELECT/UPDATE bảng đó, bất kỳ ai
// cũng tải được hash mật khẩu của TẤT CẢ tài khoản để bẻ khoá offline, hoặc
// tự ý ghi đè mật khẩu người khác. Function này thay client làm toàn bộ
// việc đọc/ghi bảng đó, chỉ trả về kết quả đúng/sai — không bao giờ trả
// hash hay salt ra ngoài.
//
// Triển khai: `supabase functions deploy xac-thuc-tai-khoan`
// (SUPABASE_URL và SUPABASE_SERVICE_ROLE_KEY được Supabase tự động cấp cho
// mọi Edge Function, không cần khai báo secret thủ công.)
//
// Sau khi deploy xong, vào Supabase Dashboard > Authentication > Policies,
// khoá RLS của bảng "tai_khoan_dang_nhap" lại KHÔNG cho anon SELECT/INSERT/
// UPDATE/DELETE gì cả (deny-all cho anon) — vì giờ chỉ có Edge Function
// (dùng service role, tự động bỏ qua RLS) mới cần đụng vào bảng này.

import { createClient } from 'jsr:@supabase/supabase-js@2';
import roster from './msv.json' with { type: 'json' };

const SO_LAN_SAI_TOI_DA = 5;
const ownerActions = new Set([
  'danh_sach_khoi_phuc', 'duyet_khoi_phuc',
  'cap_lai_ma_khoi_phuc', 'tu_choi_khoi_phuc',
]);
const emailValid = (value: string) =>
  /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value) && value.length <= 254;

function corsHeaders() {
  return {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers':
      'authorization, x-client-info, apikey, content-type',
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
  };
}

function traVe(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: corsHeaders(),
  });
}

// Cùng thuật toán với hashMatKhau() phía Dart: sha256(salt + matKhauGoc).
async function hashMatKhau(matKhauGoc: string, salt: string): Promise<string> {
  const bytes = new TextEncoder().encode(salt + matKhauGoc);
  const digest = await crypto.subtle.digest('SHA-256', bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

async function hashMsv(value: string): Promise<string> {
  const bytes = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest('SHA-256', bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, '0')).join('');
}

async function codeDigest(accountId: string, code: string, secret: string) {
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const signature = await crypto.subtle.sign('HMAC', key,
    new TextEncoder().encode(`${accountId}:${code}`));
  return Array.from(new Uint8Array(signature))
    .map((b) => b.toString(16).padStart(2, '0')).join('');
}

function taoSalt(): string {
  const bytes = new Uint8Array(16);
  crypto.getRandomValues(bytes);
  return btoa(String.fromCharCode(...bytes));
}

function anSdt(sdt: string): string {
  if (!sdt) return '';
  const cuoi = sdt.length >= 3 ? sdt.slice(-3) : sdt;
  return '*******' + cuoi;
}

function base64Url(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes))
    .replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}

// The token grants only access to the AI proxy. Its revision is an HMAC of
// the current password hash, never the hash itself. A password change makes
// the old token invalid without exposing a password verifier to the client.
async function issueAiToken(accountId: string, passwordHash: string): Promise<string> {
  const secret = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!secret) throw new Error('AI signing key unavailable');
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const revision = base64Url(new Uint8Array(await crypto.subtle.sign('HMAC', key,
    new TextEncoder().encode(`rev:${accountId}:${passwordHash}`))));
  const payload = base64Url(new TextEncoder().encode(JSON.stringify({
    sub: accountId, rev: revision, exp: Date.now() + 14 * 24 * 60 * 60 * 1000,
  })));
  const message = `v2.${payload}`;
  const signature = new Uint8Array(await crypto.subtle.sign('HMAC', key,
    new TextEncoder().encode(message)));
  return `${message}.${base64Url(signature)}`;
}

// Legacy passwords stay in tai_khoan_dang_nhap. Auth receives a separate,
// server-derived credential so the MSV/default password is never an Auth login.
async function authCredential(accountId: string, passwordHash: string) {
  const secret = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!secret) throw new Error('Auth signing key unavailable');
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  async function sign(value: string) {
    return base64Url(new Uint8Array(await crypto.subtle.sign('HMAC', key,
      new TextEncoder().encode(value))));
  }
  return {
    email: `legacy-${await sign(`email:${accountId}`)}@vnuf-legacy.example.com`,
    password: await sign(`password:${accountId}:${passwordHash}`),
  };
}

async function issueLegacyRefreshToken(
  service: ReturnType<typeof createClient>, accountId: string,
  passwordHash: string,
): Promise<string> {
  const url = Deno.env.get('SUPABASE_URL')!;
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
  if (!anonKey) throw new Error('Anon key unavailable');
  const auth = createClient(url, anonKey,
    { auth: { persistSession: false, autoRefreshToken: false } }).auth;
  const credential = await authCredential(accountId, passwordHash);
  const role = accountId === 'vnuf2026admin' ? 'teacher' : 'student';
  const { data: current, error: lookupError } = await service
    .from('app_profiles').select('id,email,role,status')
    .eq('account_id', accountId).maybeSingle();
  if (lookupError) throw lookupError;
  let profile = current;
  if (profile) {
    if (profile.status !== 'active' || profile.role !== role ||
        profile.email !== credential.email) {
      throw new Error('Legacy Auth profile mismatch');
    }
  } else {
    const { data: created, error: createError } = await service.auth.admin.createUser({
      email: credential.email, password: credential.password, email_confirm: true,
    });
    if (createError || !created.user) throw createError ?? new Error('Auth create failed');
    const { data: inserted, error: insertError } = await service.from('app_profiles')
      .insert({ id: created.user.id, email: credential.email,
        account_id: accountId, role, status: 'active' })
      .select('id,email,role,status').single();
    if (insertError || !inserted) {
      await service.auth.admin.deleteUser(created.user.id);
      throw insertError ?? new Error('Auth profile create failed');
    }
    profile = inserted;
  }
  let signed = await auth.signInWithPassword(credential);
  if (signed.error && current) {
    // A legacy password change/recovery rotates the derived Auth credential.
    const updated = await service.auth.admin.updateUserById(profile.id,
      { password: credential.password });
    if (updated.error) throw updated.error;
    signed = await auth.signInWithPassword(credential);
  }
  if (signed.error || !signed.data.session ||
      signed.data.user?.id !== profile.id) {
    throw signed.error ?? new Error('Auth identity mismatch');
  }
  return signed.data.session.refresh_token;
}

async function rotateLegacyAuthPassword(
  service: ReturnType<typeof createClient>, accountId: string,
  passwordHash: string,
) {
  const { data: profile, error } = await service.from('app_profiles')
    .select('id,email').eq('account_id', accountId).maybeSingle();
  if (error) throw error;
  if (!profile) return;
  const credential = await authCredential(accountId, passwordHash);
  if (profile.email !== credential.email) throw new Error('Legacy Auth profile mismatch');
  const updated = await service.auth.admin.updateUserById(profile.id,
    { password: credential.password });
  if (updated.error) throw updated.error;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders() });
  }

  try {
    const supabase = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );

    const body = await req.json();
    const action = body?.action as string;
    const taiKhoan = (body?.tai_khoan ?? '').toString().trim();

    if (action === 'thong_tin_ho_so') {
      const token = req.headers.get('Authorization')?.match(/^Bearer (.+)$/i)?.[1];
      if (!token) return traVe({}, 401);
      const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
      if (!anonKey) return traVe({}, 503);
      const auth = createClient(Deno.env.get('SUPABASE_URL')!, anonKey,
        { auth: { persistSession: false, autoRefreshToken: false } }).auth;
      const { data: verified, error: authError } = await auth.getUser(token);
      if (authError || !verified.user) return traVe({}, 401);
      const { data: profile, error: profileError } = await supabase
        .from('app_profiles').select('account_id,role,status')
        .eq('id', verified.user.id).maybeSingle();
      if (profileError) return traVe({}, 503);
      if (!profile || profile.status !== 'active') return traVe({}, 403);
      if (profile.account_id && profile.account_id !== taiKhoan) {
        return traVe({}, 403);
      }
      if (!profile.account_id) {
        return traVe({ email_khoi_phuc: verified.user.email ?? '',
          co_the_doi_email: false });
      }
      const { data: account, error } = await supabase
        .from('tai_khoan_dang_nhap').select('recovery_email')
        .eq('tai_khoan', profile.account_id).maybeSingle();
      if (error) return traVe({}, 503);
      return traVe({ email_khoi_phuc: account?.recovery_email ?? '',
        co_the_doi_email: !!account });
    }

    if (action === 'doi_email_khoi_phuc') {
      const token = req.headers.get('Authorization')?.match(/^Bearer (.+)$/i)?.[1];
      const nextEmail = typeof body?.email_khoi_phuc === 'string'
        ? body.email_khoi_phuc.trim().toLowerCase() : '';
      if (!token) return traVe({}, 401);
      if (!emailValid(nextEmail) || typeof body?.mat_khau_cu !== 'string' ||
          !body.mat_khau_cu) return traVe({}, 400);
      const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
      if (!anonKey) return traVe({}, 503);
      const auth = createClient(Deno.env.get('SUPABASE_URL')!, anonKey,
        { auth: { persistSession: false, autoRefreshToken: false } }).auth;
      const { data: verified, error: authError } = await auth.getUser(token);
      if (authError || !verified.user) return traVe({}, 401);
      const { data: profile, error: profileError } = await supabase
        .from('app_profiles').select('account_id,role,status')
        .eq('id', verified.user.id).maybeSingle();
      if (profileError) return traVe({}, 503);
      if (!profile || profile.status !== 'active' ||
          !profile.account_id || profile.role === 'owner') return traVe({}, 403);
      const { data: account, error } = await supabase
        .from('tai_khoan_dang_nhap')
        .select('mat_khau_hash,salt,so_lan_sai')
        .eq('tai_khoan', profile.account_id).maybeSingle();
      if (error) return traVe({}, 503);
      if (!account || (account.so_lan_sai ?? 0) >= SO_LAN_SAI_TOI_DA) {
        return traVe({}, 403);
      }
      if (await hashMatKhau(body.mat_khau_cu, account.salt ?? '') !==
          account.mat_khau_hash) {
        await supabase.from('tai_khoan_dang_nhap')
          .update({ so_lan_sai: (account.so_lan_sai ?? 0) + 1 })
          .eq('tai_khoan', profile.account_id)
          .eq('mat_khau_hash', account.mat_khau_hash);
        return traVe({}, 403);
      }
      const changed = await supabase.from('tai_khoan_dang_nhap')
        .update({ recovery_email: nextEmail })
        .eq('tai_khoan', profile.account_id)
        .eq('mat_khau_hash', account.mat_khau_hash)
        .select('tai_khoan').maybeSingle();
      return changed.error ? traVe({}, 503)
        : traVe({ thanh_cong: !!changed.data });
    }

    if (ownerActions.has(action)) {
      const token = req.headers.get('Authorization')?.match(/^Bearer (.+)$/i)?.[1];
      if (!token) return traVe({}, 401);
      const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
      if (!anonKey) return traVe({}, 503);
      const auth = createClient(Deno.env.get('SUPABASE_URL')!, anonKey,
        { auth: { persistSession: false, autoRefreshToken: false } }).auth;
      const { data: verified, error: authError } = await auth.getUser(token);
      if (authError || !verified.user) return traVe({}, 401);
      const { data: owner, error: ownerError } = await supabase
        .from('app_profiles').select('role,status')
        .eq('id', verified.user.id).maybeSingle();
      if (ownerError) return traVe({}, 503);
      if (owner?.role !== 'owner' || owner.status !== 'active') {
        return traVe({}, 403);
      }

      if (action === 'danh_sach_khoi_phuc') {
        const { data, error } = await supabase
          .from('legacy_password_recovery_requests')
          .select('id,account_id,recovery_email,status,requested_at,issued_at,code_expires_at')
          .in('status', ['pending', 'issued'])
          .order('requested_at', { ascending: false }).limit(100);
        return error ? traVe({}, 503) : traVe({ yeu_cau: data });
      }

      const requestId = body?.request_id;
      if (typeof requestId !== 'string' ||
          !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(requestId)) {
        return traVe({}, 400);
      }
      const { data: request, error } = await supabase
        .from('legacy_password_recovery_requests')
        .select('id,account_id,recovery_email,status,requested_at,issued_at')
        .eq('id', requestId).maybeSingle();
      if (error) return traVe({}, 503);
      if (!request) return traVe({}, 404);
      if (action === 'tu_choi_khoi_phuc') {
        const { data, error: updateError } = await supabase
          .from('legacy_password_recovery_requests')
          .update({ status: 'denied', code_hash: null, code_expires_at: null })
          .eq('id', requestId).in('status', ['pending', 'issued'])
          .select('id').maybeSingle();
        return updateError ? traVe({}, 503) : traVe({ thanh_cong: !!data });
      }
      const reissue = action === 'cap_lai_ma_khoi_phuc';
      if (request.status !== (reissue ? 'issued' : 'pending')) {
        return traVe({}, 409);
      }
      if (!reissue && Date.parse(request.requested_at) < Date.now() - 24 * 60 * 60 * 1000) {
        await supabase.from('legacy_password_recovery_requests')
          .update({ status: 'expired' }).eq('id', requestId).eq('status', 'pending');
        return traVe({}, 410);
      }
      if (reissue && Date.parse(request.issued_at) > Date.now() - 60_000) {
        return traVe({}, 429);
      }
      const { data: account, error: accountError } = await supabase
        .from('tai_khoan_dang_nhap').select('tai_khoan')
        .eq('tai_khoan', request.account_id)
        .eq('recovery_email', request.recovery_email).maybeSingle();
      if (accountError) return traVe({}, 503);
      if (!account) return traVe({}, 409);
      const code = String(crypto.getRandomValues(new Uint32Array(1))[0] % 100_000_000)
        .padStart(8, '0');
      const codeHash = await codeDigest(request.account_id, code,
        Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
      const now = new Date();
      const expires = new Date(now.getTime() + 10 * 60_000).toISOString();
      const { data: updated, error: updateError } = await supabase
        .from('legacy_password_recovery_requests').update({
          status: 'issued', code_hash: codeHash, attempts: 0,
          issued_at: now.toISOString(), code_expires_at: expires,
          approved_by: verified.user.id,
        }).eq('id', requestId).eq('status', request.status)
        .select('id').maybeSingle();
      if (updateError) return traVe({}, 503);
      if (!updated) return traVe({}, 409);
      return traVe({ thanh_cong: true, ma: code,
        email_khoi_phuc: request.recovery_email, het_han: expires });
    }

    if (!taiKhoan) {
      return traVe({ loi: 'Thiếu tai_khoan' }, 400);
    }

    if (action === 'yeu_cau_khoi_phuc') {
      const recoveryEmail = typeof body?.email_khoi_phuc === 'string'
        ? body.email_khoi_phuc.trim().toLowerCase() : '';
      if (!emailValid(recoveryEmail)) return traVe({}, 400);
      const generic = { thanh_cong: true };
      const { data: account, error } = await supabase
        .from('tai_khoan_dang_nhap').select('recovery_email')
        .eq('tai_khoan', taiKhoan).maybeSingle();
      if (error) return traVe({}, 503);
      if (!account || account.recovery_email !== recoveryEmail ||
          taiKhoan === 'vnuf2026admin') return traVe(generic);
      const { data: existing, error: existingError } = await supabase
        .from('legacy_password_recovery_requests')
        .select('id,status,requested_at,code_expires_at')
        .eq('account_id', taiKhoan)
        .order('requested_at', { ascending: false }).limit(1).maybeSingle();
      if (existingError) return traVe({}, 503);
      if (existing && ['pending', 'issued'].includes(existing.status)) {
        const stale = existing.status === 'pending'
          ? Date.parse(existing.requested_at) < Date.now() - 24 * 60 * 60 * 1000
          : Date.parse(existing.code_expires_at) < Date.now();
        if (!stale) return traVe(generic);
        await supabase.from('legacy_password_recovery_requests')
          .update({ status: 'expired' }).eq('id', existing.id)
          .eq('status', existing.status);
      }
      if (existing && Date.parse(existing.requested_at) > Date.now() - 15 * 60_000) {
        return traVe(generic);
      }
      const inserted = await supabase
        .from('legacy_password_recovery_requests')
        .insert({ account_id: taiKhoan, recovery_email: recoveryEmail });
      if (inserted.error && inserted.error.code !== '23505') {
        return traVe({}, 503);
      }
      return traVe(generic);
    }

    if (action === 'nhap_ma_khoi_phuc') {
      const code = body?.ma;
      const password = body?.mat_khau_moi;
      if (typeof code !== 'string' || !/^\d{8}$/.test(code) ||
          typeof password !== 'string' || password.length < 6 ||
          password.length > 128 || password === taiKhoan) {
        return traVe({}, 400);
      }
      const salt = taoSalt();
      const hash = await hashMatKhau(password, salt);
      const codeHash = await codeDigest(taiKhoan, code,
        Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
      const { data: done, error } = await supabase
        .rpc('complete_legacy_password_recovery', {
          p_account_id: taiKhoan, p_code_hash: codeHash,
          p_new_password_hash: hash, p_new_salt: salt,
        });
      if (error) return traVe({}, 503);
      if (done === true) await rotateLegacyAuthPassword(supabase, taiKhoan, hash);
      return traVe({ thanh_cong: done === true });
    }

    // ---------------------------------------------------------
    // 1. ĐĂNG NHẬP: kiểm tra mật khẩu, khoá tài khoản sau 5 lần sai
    //    (toàn bộ xử lý ở SERVER, không phụ thuộc client báo cáo trung thực)
    // ---------------------------------------------------------
    if (action === 'dang_nhap') {
      const matKhau = (body?.mat_khau ?? '').toString();

      const { data: ban, error } = await supabase
        .from('tai_khoan_dang_nhap')
        .select('mat_khau_hash, salt, sdt, so_lan_sai, recovery_email')
        .eq('tai_khoan', taiKhoan)
        .maybeSingle();

      if (error) return traVe({}, 503);

      if (!ban) {
        const laGiangVien = taiKhoan === 'vnuf2026admin';
        const hopLe = laGiangVien || roster.includes(await hashMsv(taiKhoan));
        const matKhauBanDau = laGiangVien ? 'admin' : taiKhoan;
        if (!hopLe || matKhau !== matKhauBanDau) {
          return traVe({ ket_qua: 'sai' });
        }
        return traVe({ ket_qua: 'chua_co' });
      }

      const soLanSaiHienTai = ban.so_lan_sai ?? 0;
      if (soLanSaiHienTai >= SO_LAN_SAI_TOI_DA) {
        return traVe({ ket_qua: 'khoa', so_lan_sai: soLanSaiHienTai });
      }

      const hashNhap = await hashMatKhau(matKhau, ban.salt ?? '');
      const dung = hashNhap === ban.mat_khau_hash;

      if (dung) {
        if (soLanSaiHienTai !== 0) {
          await supabase
            .from('tai_khoan_dang_nhap')
            .update({ so_lan_sai: 0 })
            .eq('tai_khoan', taiKhoan);
        }
        const refreshToken = await issueLegacyRefreshToken(
          supabase, taiKhoan, ban.mat_khau_hash);
        return traVe({
          ket_qua: 'dung',
          refresh_token: refreshToken,
          sdt_an: ban.sdt ? anSdt(ban.sdt) : null,
          ai_token: await issueAiToken(taiKhoan, ban.mat_khau_hash),
          thieu_email_khoi_phuc: taiKhoan !== 'vnuf2026admin' &&
            !ban.recovery_email,
        });
      } else {
        const soLanSaiMoi = soLanSaiHienTai + 1;
        await supabase
          .from('tai_khoan_dang_nhap')
          .update({ so_lan_sai: soLanSaiMoi })
          .eq('tai_khoan', taiKhoan);
        return traVe({
          ket_qua: soLanSaiMoi >= SO_LAN_SAI_TOI_DA ? 'khoa' : 'sai',
          so_lan_sai: soLanSaiMoi,
        });
      }
    }

    if (action === 'cap_nhat_email_khoi_phuc') {
      const recoveryEmail = typeof body?.email_khoi_phuc === 'string'
        ? body.email_khoi_phuc.trim().toLowerCase() : '';
      if (!emailValid(recoveryEmail) || taiKhoan === 'vnuf2026admin') {
        return traVe({}, 400);
      }
      const oldPassword = body?.mat_khau_cu;
      if (typeof oldPassword !== 'string' || !oldPassword) return traVe({}, 403);
      const { data: account, error } = await supabase
        .from('tai_khoan_dang_nhap')
        .select('mat_khau_hash,salt,so_lan_sai,recovery_email')
        .eq('tai_khoan', taiKhoan).maybeSingle();
      if (error) return traVe({}, 503);
      if (!account || (account.so_lan_sai ?? 0) >= SO_LAN_SAI_TOI_DA) {
        return traVe({}, 403);
      }
      if (await hashMatKhau(oldPassword, account.salt ?? '') !==
          account.mat_khau_hash) {
        await supabase.from('tai_khoan_dang_nhap')
          .update({ so_lan_sai: (account.so_lan_sai ?? 0) + 1 })
          .eq('tai_khoan', taiKhoan).eq('mat_khau_hash', account.mat_khau_hash);
        return traVe({}, 403);
      }
      if (account.recovery_email) {
        return traVe({ thanh_cong: account.recovery_email === recoveryEmail });
      }
      const { data: updated, error: updateError } = await supabase
        .from('tai_khoan_dang_nhap')
        .update({ recovery_email: recoveryEmail })
        .eq('tai_khoan', taiKhoan).is('recovery_email', null)
        .eq('mat_khau_hash', account.mat_khau_hash)
        .select('tai_khoan').maybeSingle();
      if (updateError) return traVe({}, 503);
      return traVe({ thanh_cong: !!updated });
    }

    // ---------------------------------------------------------
    // 2. LẤY SỐ ĐIỆN THOẠI ĐÃ CHE (bước 1 của "Quên mật khẩu")
    // ---------------------------------------------------------
    if (action === 'lay_sdt_an') {
      const { data: ban, error } = await supabase
        .from('tai_khoan_dang_nhap')
        .select('sdt')
        .eq('tai_khoan', taiKhoan)
        .maybeSingle();

      if (error) return traVe({}, 503);
      if (!ban || !ban.sdt) {
        return traVe({ ton_tai: false });
      }
      return traVe({ ton_tai: true, sdt_an: anSdt(ban.sdt) });
    }

    // ---------------------------------------------------------
    // 3. ĐẶT MẬT KHẨU: kích hoạt lần đầu hoặc đổi bằng mật khẩu cũ.
    //    Khôi phục bằng mã dùng action riêng và giao dịch SQL một lần.
    //    Mật khẩu MỚI được hash NGAY TẠI SERVER bằng salt mới sinh ra ở đây
    //    — client chỉ gửi mật khẩu dạng chữ thường qua HTTPS, không tự tính
    //    hash rồi gửi hash lên (tránh client "áp đặt" hash tuỳ ý).
    // ---------------------------------------------------------
    if (action === 'dat_mat_khau') {
      const matKhauMoi = (body?.mat_khau_moi ?? '').toString();
      const sdt = body?.sdt ? (body.sdt as string).toString().trim() : null;
      const recoveryEmail = typeof body?.email_khoi_phuc === 'string'
        ? body.email_khoi_phuc.trim().toLowerCase() : null;
      if (matKhauMoi.length < 6 || matKhauMoi.length > 128 ||
          matKhauMoi === taiKhoan ||
          (taiKhoan === 'vnuf2026admin' && matKhauMoi === 'admin') ||
          (sdt !== null && !/^\d{10,15}$/.test(sdt)) ||
          (recoveryEmail !== null && !emailValid(recoveryEmail))) {
        return traVe({}, 400);
      }
      const { data: existing, error: lookupError } = await supabase
        .from('tai_khoan_dang_nhap')
        .select('mat_khau_hash,salt,so_lan_sai')
        .eq('tai_khoan', taiKhoan).maybeSingle();
      if (lookupError) return traVe({}, 503);
      const saltMoi = taoSalt();
      const hashMoi = await hashMatKhau(matKhauMoi, saltMoi);
      if (existing) {
        if ((existing.so_lan_sai ?? 0) >= SO_LAN_SAI_TOI_DA) {
          return traVe({}, 403);
        }
        const oldPassword = body?.mat_khau_cu;
        const oldHash = typeof oldPassword === 'string'
          ? await hashMatKhau(oldPassword, existing.salt ?? '') : '';
        if (oldHash !== existing.mat_khau_hash) {
          await supabase.from('tai_khoan_dang_nhap')
            .update({ so_lan_sai: (existing.so_lan_sai ?? 0) + 1 })
            .eq('tai_khoan', taiKhoan).eq('mat_khau_hash', existing.mat_khau_hash);
          return traVe({}, 403);
        }
        const changes: Record<string, unknown> = {
          mat_khau_hash: hashMoi, salt: saltMoi, so_lan_sai: 0,
        };
        if (sdt) changes.sdt = sdt;
        if (recoveryEmail) changes.recovery_email = recoveryEmail;
        const { data: changed, error } = await supabase
          .from('tai_khoan_dang_nhap').update(changes)
          .eq('tai_khoan', taiKhoan)
          .eq('mat_khau_hash', existing.mat_khau_hash)
          .select('tai_khoan').maybeSingle();
        if (error) return traVe({}, 503);
        if (!changed) return traVe({}, 409);
        const cancelled = await supabase
          .from('legacy_password_recovery_requests')
          .update({ status: 'expired', code_hash: null })
          .eq('account_id', taiKhoan).in('status', ['pending', 'issued']);
        if (cancelled.error) console.error('Could not expire recovery requests', cancelled.error);
      } else {
        const laGiangVien = taiKhoan === 'vnuf2026admin';
        const allowed = laGiangVien || roster.includes(await hashMsv(taiKhoan));
        const expected = laGiangVien ? 'admin' : taiKhoan;
        if (!allowed || body?.mat_khau_ban_dau !== expected ||
            !recoveryEmail) return traVe({}, 403);
        const { error } = await supabase.from('tai_khoan_dang_nhap').insert({
          tai_khoan: taiKhoan, mat_khau_hash: hashMoi, salt: saltMoi,
          so_lan_sai: 0, recovery_email: recoveryEmail,
          ...(sdt ? { sdt } : {}),
        });
        if (error) return traVe({}, error.code === '23505' ? 409 : 503);
      }
      await rotateLegacyAuthPassword(supabase, taiKhoan, hashMoi);
      return traVe({ thanh_cong: true });
    }

    return traVe({ loi: `Không hỗ trợ action "${action}"` }, 400);
  } catch (e) {
    console.error('Account function failed', e);
    return traVe({}, 503);
  }
});
