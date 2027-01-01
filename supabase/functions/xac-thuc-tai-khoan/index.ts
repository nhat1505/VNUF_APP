import { createClient } from 'jsr:@supabase/supabase-js@2';
import roster from './msv.json' with { type: 'json' };

const endpoint = 'https://mfibuagolgouellgeozb.supabase.co';
const headers = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Content-Type': 'application/json',
  'Cache-Control': 'no-store',
};
const reply = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), { headers, status });
const denied = () => reply({ket_qua: 'sai'});
const options = { auth: { persistSession: false, autoRefreshToken: false } };
const emailValid = (value: string) =>
  /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value) && value.length <= 254;

async function codeDigest(accountId: string, code: string, serverKey: string) {
  const key = await crypto.subtle.importKey(
    'raw', new TextEncoder().encode(serverKey),
    { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'],
  );
  const signature = await crypto.subtle.sign(
    'HMAC', key, new TextEncoder().encode(`${accountId}:${code}`),
  );
  return Array.from(new Uint8Array(signature), byte =>
    byte.toString(16).padStart(2, '0')).join('');
}

Deno.serve(async req => {
  if (req.method === 'OPTIONS') return reply({});
  if (req.method !== 'POST') return reply({}, 405);
  if (Deno.env.get('SUPABASE_URL') !== endpoint) return reply({}, 503);
  try {
    const body = await req.json().catch(() => null);
    if (!body || typeof body !== 'object') return reply({}, 400);
    const action = body.action;
    const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
    if (!serviceKey || !anonKey) return reply({}, 503);
    const service = createClient(endpoint, serviceKey, options);
    const auth = createClient(endpoint, anonKey, options).auth;

    if (action === 'thong_tin_ho_so') {
      const token = req.headers.get('Authorization')?.match(/^Bearer (.+)$/i)?.[1];
      if (!token) return reply({}, 401);
      const { data: verified, error: authError } = await auth.getUser(token);
      if (authError || !verified.user) return reply({}, 401);
      const { data: profile, error } = await service.from('app_profiles')
        .select('account_id,recovery_email,status,role')
        .eq('id', verified.user.id).maybeSingle();
      if (error) return reply({}, 503);
      if (!profile || profile.status !== 'active') return reply({}, 403);
      if (profile.account_id && profile.account_id !== body.tai_khoan) {
        return reply({}, 403);
      }
      return reply({ email_khoi_phuc: profile.recovery_email ?? '',
        co_the_doi_email: profile.role !== 'owner' && !!profile.account_id });
    }

    if (action === 'doi_email_khoi_phuc') {
      const token = req.headers.get('Authorization')?.match(/^Bearer (.+)$/i)?.[1];
      const nextEmail = typeof body.email_khoi_phuc === 'string'
        ? body.email_khoi_phuc.trim().toLowerCase() : '';
      if (!token) return reply({}, 401);
      if (!emailValid(nextEmail) || typeof body.mat_khau_cu !== 'string' ||
          !body.mat_khau_cu) return reply({}, 400);
      const { data: verified, error: authError } = await auth.getUser(token);
      if (authError || !verified.user) return reply({}, 401);
      const { data: profile, error } = await service.from('app_profiles')
        .select('email,role,status').eq('id', verified.user.id).maybeSingle();
      if (error) return reply({}, 503);
      if (!profile || profile.status !== 'active' || profile.role === 'owner') {
        return reply({}, 403);
      }
      const signed = await auth.signInWithPassword({
        email: profile.email, password: body.mat_khau_cu,
      });
      if (signed.error || signed.data.user?.id !== verified.user.id) {
        return reply({}, 403);
      }
      const changed = await service.from('app_profiles')
        .update({ recovery_email: nextEmail })
        .eq('id', verified.user.id).eq('status', 'active')
        .select('id').maybeSingle();
      return changed.error ? reply({}, 503)
        : reply({ thanh_cong: !!changed.data });
    }

    if (['danh_sach_khoi_phuc', 'duyet_khoi_phuc', 'cap_lai_ma_khoi_phuc',
      'tu_choi_khoi_phuc'].includes(action)) {
      const token = req.headers.get('Authorization')?.match(/^Bearer (.+)$/i)?.[1];
      if (!token) return reply({}, 401);
      const { data: verified, error: authError } = await auth.getUser(token);
      if (authError || !verified.user) return reply({}, 401);
      const { data: owner, error: ownerError } = await service
        .from('app_profiles').select('role,status').eq('id', verified.user.id).maybeSingle();
      if (ownerError) return reply({}, 503);
      if (owner?.role !== 'owner' || owner.status !== 'active') return reply({}, 403);

      if (action === 'danh_sach_khoi_phuc') {
        const { data, error } = await service.from('password_recovery_requests')
          .select('id,account_id,recovery_email,status,requested_at,issued_at,code_expires_at')
          .in('status', ['pending', 'issued', 'processing'])
          .order('requested_at', { ascending: false }).limit(100);
        return error ? reply({}, 503) : reply({ yeu_cau: data });
      }
      const requestId = body.request_id;
      if (typeof requestId !== 'string' || !/^[0-9a-f-]{36}$/i.test(requestId)) {
        return reply({}, 400);
      }
      const { data: request, error } = await service.from('password_recovery_requests')
        .select('id,account_id,recovery_email,status,requested_at,issued_at')
        .eq('id', requestId).maybeSingle();
      if (error) return reply({}, 503);
      if (!request) return reply({}, 404);
      if (action === 'tu_choi_khoi_phuc') {
        const { data, error: updateError } = await service.from('password_recovery_requests')
          .update({ status: 'denied', code_hash: null, code_expires_at: null })
          .eq('id', requestId).in('status', ['pending', 'issued', 'processing'])
          .select('id').maybeSingle();
        return updateError ? reply({}, 503) : reply({ thanh_cong: !!data });
      }

      const reissue = action === 'cap_lai_ma_khoi_phuc';
      if (request.status !== (reissue ? 'issued' : 'pending')) return reply({}, 409);
      if (!reissue && Date.parse(request.requested_at) < Date.now() - 24 * 60 * 60 * 1000) {
        await service.from('password_recovery_requests')
          .update({ status: 'expired' }).eq('id', requestId).eq('status', 'pending');
        return reply({}, 410);
      }
      if (reissue && Date.parse(request.issued_at) > Date.now() - 60_000) {
        return reply({}, 429);
      }
      const code = String(crypto.getRandomValues(new Uint32Array(1))[0] % 100_000_000)
        .padStart(8, '0');
      const codeHash = await codeDigest(request.account_id, code, serviceKey);
      const now = new Date();
      const expires = new Date(now.getTime() + 10 * 60_000).toISOString();
      const { data: updated, error: updateError } = await service
        .from('password_recovery_requests').update({
          status: 'issued', code_hash: codeHash, attempts: 0,
          issued_at: now.toISOString(), code_expires_at: expires,
          approved_by: verified.user.id,
        }).eq('id', requestId).eq('status', request.status).select('id').maybeSingle();
      if (updateError) return reply({}, 503);
      if (!updated) return reply({}, 409);
      return reply({ thanh_cong: true, ma: code,
        email_khoi_phuc: request.recovery_email, het_han: expires });
    }

    const id = body.tai_khoan;
    if (typeof id !== 'string' || !id || id.length > 128) return reply({}, 400);

    if (action === 'yeu_cau_khoi_phuc') {
      const recoveryEmail = typeof body.email_khoi_phuc === 'string'
        ? body.email_khoi_phuc.trim().toLowerCase() : '';
      if (!emailValid(recoveryEmail)) return reply({}, 400);
      const generic = { thanh_cong: true };
      const { data: target, error } = await service.from('app_profiles')
        .select('id,role,status,recovery_email').eq('account_id', id).maybeSingle();
      if (error) return reply({}, 503);
      if (!target || target.role !== 'student' || target.status !== 'active' ||
          target.recovery_email !== recoveryEmail) return reply(generic);
      const { data: existing, error: existingError } = await service
        .from('password_recovery_requests')
        .select('id,status,requested_at,code_expires_at')
        .eq('account_id', id).order('requested_at', { ascending: false }).limit(1)
        .maybeSingle();
      if (existingError) return reply({}, 503);
      if (existing && ['pending', 'issued', 'processing'].includes(existing.status)) {
        const stale = existing.status === 'pending'
          ? Date.parse(existing.requested_at) < Date.now() - 24 * 60 * 60 * 1000
          : existing.status === 'issued' &&
            Date.parse(existing.code_expires_at) < Date.now();
        if (!stale) return reply(generic);
        await service.from('password_recovery_requests')
          .update({ status: 'expired' }).eq('id', existing.id).eq('status', existing.status);
      }
      if (existing && Date.parse(existing.requested_at) > Date.now() - 15 * 60_000) {
        return reply(generic);
      }
      await service.from('password_recovery_requests').insert({
        account_id: id, user_id: target.id, recovery_email: recoveryEmail,
      });
      return reply(generic);
    }

    if (action === 'nhap_ma_khoi_phuc') {
      const code = body.ma;
      const password = body.mat_khau_moi;
      if (typeof code !== 'string' || !/^\d{8}$/.test(code) ||
          typeof password !== 'string' || password.length < 6 ||
          password.length > 128 || password === id) return reply({}, 400);
      const codeHash = await codeDigest(id, code, serviceKey);
      const { data: userId, error } = await service.rpc('claim_password_recovery', {
        p_account_id: id, p_code_hash: codeHash,
      });
      if (error) return reply({}, 503);
      if (!userId) return reply({ thanh_cong: false });
      let passwordChanged = false;
      try {
        const updated = await service.auth.admin.updateUserById(userId, { password });
        passwordChanged = !updated.error;
      } catch {
        passwordChanged = false;
      }
      if (!passwordChanged) {
        await service.from('password_recovery_requests')
          .update({ status: 'issued' }).eq('account_id', id).eq('status', 'processing');
        return reply({}, 503);
      }
      await service.from('password_recovery_requests')
        .update({ status: 'used', code_hash: null, completed_at: new Date().toISOString() })
        .eq('account_id', id).eq('status', 'processing');
      return reply({ thanh_cong: true });
    }

    const { data: profile, error } = await service.from('app_profiles')
      .select('id,email,status,role').eq('account_id',id).maybeSingle();
    if (error) return reply({}, 503);
    if (profile && profile.status !== 'active') return denied();
    const hash = Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(id))),
      b => b.toString(16).padStart(2,'0')).join('');
    const email = 'sv-' + hash.slice(0,48) + '@vnuf-test.example.com';
    if (!profile && !roster.includes(hash)) return denied();

    if (body.action === 'lay_sdt_an') {
      return reply({ton_tai:false});
    }

    if (body.action === 'dang_nhap') {
      if (typeof body.mat_khau !== 'string' || !body.mat_khau) return denied();
      if (!profile) {
        if (body.mat_khau !== id) return denied();
        return reply({ket_qua:'chua_co'});
      }
      const {data,error: loginError} = await auth.signInWithPassword({email:profile.email,password:body.mat_khau});
      if (loginError || !data.session || data.user.id !== profile.id) return denied();
      return reply({ket_qua:'dung',refresh_token:data.session.refresh_token});
    }
    if (body.action !== 'dat_mat_khau') return denied();
    const password = body.mat_khau_moi;
    if (typeof password !== 'string' || password.length < 6 || password.length > 128 || password === id) return reply({},400);
    if (profile) {
      const token = req.headers.get('Authorization')?.match(/^Bearer (.+)$/i)?.[1];
      if (!token) return denied();
      const {data,error} = await auth.getUser(token);
      if (error || data.user?.id !== profile.id) return denied();
      const updated = await service.auth.admin.updateUserById(profile.id,{password});
      if (updated.error) return reply({},400);
      return reply({thanh_cong:true});
    }
    if (body.mat_khau_ban_dau !== id) return denied();
    const recoveryEmail = typeof body.email_khoi_phuc === 'string'
      ? body.email_khoi_phuc.trim().toLowerCase() : '';
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(recoveryEmail) || recoveryEmail.length > 254) {
      return reply({}, 400);
    }
    const created = await service.auth.admin.createUser({email,password,email_confirm:true});
    const signed = await auth.signInWithPassword({email,password});
    if (signed.error || !signed.data.session || !signed.data.user ||
        (!created.error && signed.data.user.id !== created.data.user?.id)) return denied();
    if (created.error) {
      // Resume an interrupted first enrollment only for the same Auth user.
      const existing = await service.from('app_profiles')
        .select('account_id,status,role').eq('id', signed.data.user.id).maybeSingle();
      if (existing.error || existing.data?.account_id ||
          (existing.data && existing.data.status !== 'pending')) return denied();
    }
    const saved = await service.from('app_profiles').upsert({
      id: signed.data.user.id,
      email,
      account_id: id,
      status: 'active',
      role: 'student',
      phone: typeof body.sdt === 'string' ? body.sdt.slice(0,24) : null,
      recovery_email: recoveryEmail,
    }, {onConflict:'id'}).select('id').maybeSingle();
    if (saved.error || !saved.data) return reply({},409);
    return reply({thanh_cong:true,refresh_token:signed.data.session.refresh_token});
  } catch {
    return reply({},503);
  }
});
