// Database webhook: only a shared secret held by Supabase may trigger sends.
const encoder = new TextEncoder();
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { 'Content-Type': 'application/json' },
});
const b64url = (bytes: Uint8Array) =>
  btoa(Array.from(bytes, b => String.fromCharCode(b)).join(''))
    .replace(/=/g, '').replace(/\+/g, '-').replace(/\//g, '_');
const encode = (value: unknown) => b64url(encoder.encode(JSON.stringify(value)));

async function equalSecret(a: string, b: string): Promise<boolean> {
  const [x, y] = await Promise.all([a, b].map(v => crypto.subtle.digest('SHA-256', encoder.encode(v))));
  const left = new Uint8Array(x), right = new Uint8Array(y);
  let diff = 0;
  for (let i = 0; i < left.length; i++) diff |= left[i] ^ right[i];
  return diff === 0;
}

async function accessToken(account: { client_email: string; private_key: string }): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const unsigned = encode({ alg: 'RS256', typ: 'JWT' }) + '.' + encode({
    iss: account.client_email,
    scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600,
  });
  const pem = account.private_key.replace(/-----[^-]+-----/g, '').replace(/\s/g, '');
  const key = await crypto.subtle.importKey('pkcs8',
    Uint8Array.from(atob(pem), c => c.charCodeAt(0)),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const signature = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, encoder.encode(unsigned));
  const response = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: unsigned + '.' + b64url(new Uint8Array(signature)),
    }),
  });
  if (!response.ok) throw new Error('OAuth failed');
  const token = await response.json();
  if (!token.access_token) throw new Error('Missing token');
  return token.access_token;
}

Deno.serve(async req => {
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405);
  const secret = Deno.env.get('BAI_TAP_WEBHOOK_SECRET');
  if (!secret || !await equalSecret(req.headers.get('x-webhook-secret') ?? '', secret)) {
    return json({ error: 'Unauthorized' }, 401);
  }
  try {
    const event = await req.json();
    if (!['INSERT', 'UPDATE'].includes(event.type) || event.schema !== 'public' || !event.record?.id) {
      return json({ error: 'Unexpected event' }, 400);
    }
    const projectUrl = Deno.env.get('SUPABASE_URL');
    const topics = projectUrl === 'https://mfibuagolgouellgeozb.supabase.co'
      ? {
        student: 'vnuf-test-bai-tap-moi',
        teacher: 'vnuf-test-giang-vien',
        system: 'vnuf-test-he-thong',
      }
      : projectUrl === 'https://ocuqykkbohdkvbndutlc.supabase.co'
      ? {
        student: 'bai-tap-moi',
        teacher: 'vnuf-giang-vien',
        system: 'vnuf-he-thong',
      }
      : null;
    if (!topics) throw new Error('Unexpected Supabase project');
    // Chỉ gửi nội dung chung. Các phản hồi cá nhân được xem trong ứng dụng.
    const thongBao: Record<string, { topic: string; title: string; body: string; destination: string }> = {
      ngan_hang_bai_tap: { topic: topics.student, title: 'Bài tập mới', body: 'Giảng viên vừa đăng bài tập mới. Mở VNUF để xem.', destination: 'bai_tap' },
      bieu_mau_chung_tu: { topic: topics.student, title: 'Biểu mẫu mới', body: 'Giảng viên vừa cập nhật biểu mẫu. Mở VNUF để xem.', destination: 'bieu_mau' },
      cam_nang_thuc_tap: { topic: topics.student, title: 'Cẩm nang mới', body: 'Giảng viên vừa thêm cẩm nang. Mở VNUF để xem.', destination: 'cam_nang' },
      tien_do_thuc_tap: { topic: topics.student, title: 'Tiến độ mới', body: 'Giảng viên vừa cập nhật tiến độ thực tập.', destination: 'tien_do' },
      nhat_ky_thuc_tap: { topic: topics.teacher, title: 'Nhật ký mới', body: 'Có nhật ký thực tập mới. Mở VNUF để xem.', destination: 'duyet_nhat_ky' },
      thong_bao_nha_phat_hanh: { topic: topics.system, title: 'Thông báo VNUF', body: 'Nhà phát hành vừa đăng thông báo mới. Mở VNUF để xem.', destination: 'he_thong' },
    };
    const tin = thongBao[event.table];
    if (!tin || !Object.hasOwn(thongBao, event.table)) {
      return json({ error: 'Unexpected table' }, 400);
    }
    if (event.table === 'thong_bao_nha_phat_hanh') {
      // Mỗi thông báo phát hành được xuất bản bằng một bản ghi mới.
      if (event.type !== 'INSERT') return json({ skipped: true });
      tin.title = String(event.record.tieu_de ?? tin.title).slice(0, 100);
      tin.body = String(event.record.noi_dung ?? tin.body).slice(0, 500);
    }
    if (event.type === 'UPDATE') {
      if (!event.old_record || Object.keys(event.old_record).length <= 1) {
        return json({ skipped: true, reason: 'Previous values unavailable' });
      }
      const fields: Record<string, string[]> = {
        ngan_hang_bai_tap: ['tieuDe', 'noiDung', 'monHoc'],
        bieu_mau_chung_tu: ['tenBieuMau', 'noiDung', 'duongDan'],
        cam_nang_thuc_tap: ['tieuDe', 'noiDung', 'duongDan'],
        tien_do_thuc_tap: ['tuan', 'noiDung', 'trangThai'],
        nhat_ky_thuc_tap: ['trangThai'],
      };
      if (!Object.hasOwn(fields, event.table) ||
          !fields[event.table].some(key => JSON.stringify(event.record[key]) !== JSON.stringify(event.old_record?.[key]))) {
        return json({ skipped: true });
      }
      if (event.table === 'nhat_ky_thuc_tap') return json({ skipped: true });
      tin.title = 'Nội dung học tập được cập nhật';
      tin.body = 'Giảng viên vừa cập nhật nội dung. Mở VNUF để xem.';
    }
    const account = JSON.parse(Deno.env.get('FIREBASE_SERVICE_ACCOUNT') ?? '');
    if (account.project_id !== 'vnuf-app') throw new Error('Unexpected project');
    const token = await accessToken(account);
    const response = await fetch(
      `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ message: {
          topic: tin.topic,
          notification: { title: tin.title, body: tin.body },
          data: { destination: tin.destination, loai: tin.destination === 'he_thong' ? 'he_thong' : 'noi_dung_moi',
            event_id: String(event.record.id), event_type: event.type,
            event_version: String(event.record.updated_at ?? '') },
          android: { notification: { channel_id: 'vnuf_assignments' } },
        } }),
      });
    if (!response.ok) throw new Error('FCM failed: ' + response.status);
    return json({ sent: true });
  } catch (error) {
    console.error('Không gửi được thông báo:', error instanceof Error ? error.message : 'unknown');
    return json({ error: 'Send failed' }, 502);
  }
});
