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

Deno.serve(async req => {
  if (req.method === 'OPTIONS') return reply({});
  if (req.method !== 'POST') return reply({}, 405);
  if (Deno.env.get('SUPABASE_URL') !== endpoint) return reply({}, 503);
  try {
    const body = await req.json().catch(() => null);
    const id = body?.tai_khoan;
    if (typeof id !== 'string' || !id || id.length > 128) return reply({}, 400);
    const service = createClient(endpoint, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, options);
    const auth = createClient(endpoint, Deno.env.get('SUPABASE_ANON_KEY')!, options).auth;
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
