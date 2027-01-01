import { createClient } from 'jsr:@supabase/supabase-js@2';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Content-Type': 'application/json; charset=utf-8',
  'Cache-Control': 'no-store',
};
function reply(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: cors });
}
function optionalTableMissing(error: { code?: string }) {
  return error.code === '42P01' || error.code === 'PGRST205';
}
function configuredKey(variable: string, name: string) {
  try {
    const keys = JSON.parse(Deno.env.get(variable) ?? '{}');
    const key = keys[name];
    return typeof key === 'string' ? key : null;
  } catch {
    return null;
  }
}

async function processOne(
  service: ReturnType<typeof createClient>, userId: string,
  isTestProject: boolean,
): Promise<{ status: number; body: Record<string, unknown> }> {
  const { data: claim, error: claimError } = await service
    .rpc('claim_due_account_deletion', { p_user_id: userId });
  if (claimError) return { status: 503, body: { error: 'claim_failed' } };
  if (!claim) {
    return { status: 409, body: { error: 'not_due_or_already_claimed' } };
  }
  const accountId = claim.account_id as string | null;

  try {
    // Stop new writes while removing data. Existing access tokens will be
    // rejected by active-profile RLS on subsequent requests.
    const suspended = await service.from('app_profiles')
      .update({ status: 'suspended' }).eq('id', userId);
    if (suspended.error) throw suspended.error;
    if (accountId) {
      const journal = await service.from('nhat_ky_thuc_tap')
        .delete().eq('maSV', accountId);
      if (journal.error) throw journal.error;
      const recovery = await service.from('legacy_password_recovery_requests')
        .delete().eq('account_id', accountId);
      if (recovery.error && !optionalTableMissing(recovery.error)) throw recovery.error;
      const quota = await service.from('ai_legacy_quota')
        .delete().eq('account_id', accountId);
      if (quota.error && !optionalTableMissing(quota.error)) throw quota.error;
      // The test project has an unrelated id-only placeholder table. The
      // production project stores legacy MSV/password records by tai_khoan.
      if (!isTestProject) {
        const legacy = await service.from('tai_khoan_dang_nhap')
          .delete().eq('tai_khoan', accountId);
        if (legacy.error) throw legacy.error;
      }
    }
    // An owner may have issued recovery codes for other users. Keep those
    // requests but remove the reference to the departing owner.
    const approval = await service.from('legacy_password_recovery_requests')
      .update({ approved_by: null }).eq('approved_by', userId);
    if (approval.error && !optionalTableMissing(approval.error)) throw approval.error;
    if (isTestProject) {
      const testApproval = await service.from('password_recovery_requests')
        .update({ approved_by: null }).eq('approved_by', userId);
      if (testApproval.error) throw testApproval.error;
    }
    const deleted = await service.auth.admin.deleteUser(userId);
    if (deleted.error) throw deleted.error;
    // FK cascades remove the profile, activity, reports and request row.
    return { status: 200, body: { deleted: true } };
  } catch (error) {
    console.error('Account deletion failed for user', userId,
      error instanceof Error ? error.message : String(error));
    await service.from('app_account_deletion_requests')
      .update({ status: 'failed' }).eq('user_id', userId)
      .eq('status', 'processing');
    return { status: 503, body: { error: 'deletion_failed' } };
  }
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (request.method !== 'POST') return reply({}, 405);
  const url = Deno.env.get('SUPABASE_URL');
  const serviceKey = configuredKey('SUPABASE_SECRET_KEYS', 'default') ??
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const anonKey = configuredKey('SUPABASE_PUBLISHABLE_KEYS', 'default') ??
    Deno.env.get('SUPABASE_ANON_KEY');
  if (!url || !serviceKey || !anonKey) return reply({}, 503);
  const isTestProject = new URL(url).hostname ===
    'mfibuagolgouellgeozb.supabase.co';
  const service = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  let body: { action?: string; user_id?: string };
  try { body = await request.json(); } catch { return reply({}, 400); }

  if (body.action === 'process_due') {
    const cronKey = configuredKey('SUPABASE_SECRET_KEYS', 'account_deletion_cron');
    if (!cronKey || request.headers.get('apikey') !== cronKey) {
      return reply({}, 403);
    }
    const { data: due, error } = await service
      .from('app_account_deletion_requests')
      .select('user_id').lte('delete_after', new Date().toISOString())
      .in('status', ['requested', 'failed', 'processing'])
      .neq('role', 'owner').order('delete_after').limit(50);
    if (error) return reply({}, 503);
    let deleted = 0;
    let failed = 0;
    for (const row of due ?? []) {
      const result = await processOne(service, row.user_id, isTestProject);
      if (result.body.deleted === true) deleted++;
      else if (result.status === 503) failed++;
    }
    return reply({ checked: due?.length ?? 0, deleted, failed });
  }

  const token = request.headers.get('Authorization')?.match(/^Bearer (.+)$/i)?.[1];
  if (!token) return reply({}, 401);
  const auth = createClient(url, anonKey,
    { auth: { persistSession: false, autoRefreshToken: false } }).auth;
  const { data: verified, error: authError } = await auth.getUser(token);
  if (authError || !verified.user) return reply({}, 401);
  const { data: owner, error: ownerError } = await service.from('app_profiles')
    .select('role,status').eq('id', verified.user.id).maybeSingle();
  if (ownerError) return reply({}, 503);
  if (owner?.role !== 'owner' || owner.status !== 'active') return reply({}, 403);
  if (body.action === 'list') {
    const { data, error } = await service.from('app_account_deletion_requests')
      .select('user_id,account_id,role,status,requested_at,delete_after')
      .in('status', ['requested', 'processing', 'failed'])
      .order('requested_at', { ascending: false }).limit(100);
    return error ? reply({}, 503) : reply({ requests: data ?? [] });
  }
  if (body.action !== 'process' || typeof body.user_id !== 'string' ||
      !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(body.user_id)) {
    return reply({}, 400);
  }
  if (body.user_id === verified.user.id) return reply({}, 403);
  const result = await processOne(service, body.user_id, isTestProject);
  return reply(result.body, result.status);
});
