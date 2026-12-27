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

const SO_LAN_SAI_TOI_DA = 5;

function corsHeaders() {
  return {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers':
      'authorization, x-client-info, apikey, content-type',
    'Content-Type': 'application/json; charset=utf-8',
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

// The token grants only access to the AI proxy. It is bound to the current
// legacy password hash, so changing the password invalidates old tokens.
async function issueAiToken(accountId: string, passwordHash: string): Promise<string> {
  const payload = base64Url(new TextEncoder().encode(JSON.stringify({
    sub: accountId, ph: passwordHash, exp: Date.now() + 14 * 24 * 60 * 60 * 1000,
  })));
  const message = `v1.${payload}`;
  const secret = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!secret) throw new Error('AI signing key unavailable');
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const signature = new Uint8Array(await crypto.subtle.sign('HMAC', key,
    new TextEncoder().encode(message)));
  return `${message}.${base64Url(signature)}`;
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

    if (!taiKhoan) {
      return traVe({ loi: 'Thiếu tai_khoan' }, 400);
    }

    // ---------------------------------------------------------
    // 1. ĐĂNG NHẬP: kiểm tra mật khẩu, khoá tài khoản sau 5 lần sai
    //    (toàn bộ xử lý ở SERVER, không phụ thuộc client báo cáo trung thực)
    // ---------------------------------------------------------
    if (action === 'dang_nhap') {
      const matKhau = (body?.mat_khau ?? '').toString();

      const { data: ban, error } = await supabase
        .from('tai_khoan_dang_nhap')
        .select('mat_khau_hash, salt, sdt, so_lan_sai')
        .eq('tai_khoan', taiKhoan)
        .maybeSingle();

      if (error) return traVe({ loi: error.message }, 500);

      if (!ban) {
        // Chưa từng thiết lập mật khẩu trên server -> client tự xử lý luồng
        // "thiết lập lần đầu" (không phải lỗi).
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
        return traVe({
          ket_qua: 'dung',
          sdt_an: ban.sdt ? anSdt(ban.sdt) : null,
          ai_token: await issueAiToken(taiKhoan, ban.mat_khau_hash),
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

    // ---------------------------------------------------------
    // 2. LẤY SỐ ĐIỆN THOẠI ĐÃ CHE (bước 1 của "Quên mật khẩu")
    // ---------------------------------------------------------
    if (action === 'lay_sdt_an') {
      const { data: ban, error } = await supabase
        .from('tai_khoan_dang_nhap')
        .select('sdt')
        .eq('tai_khoan', taiKhoan)
        .maybeSingle();

      if (error) return traVe({ loi: error.message }, 500);
      if (!ban || !ban.sdt) {
        return traVe({ ton_tai: false });
      }
      return traVe({ ton_tai: true, sdt_an: anSdt(ban.sdt) });
    }

    // ---------------------------------------------------------
    // 3. ĐẶT MẬT KHẨU (dùng chung cho: thiết lập lần đầu, đổi mật khẩu khi
    //    đã đăng nhập, và đặt lại mật khẩu sau khi xác thực OTP thành công).
    //    Mật khẩu MỚI được hash NGAY TẠI SERVER bằng salt mới sinh ra ở đây
    //    — client chỉ gửi mật khẩu dạng chữ thường qua HTTPS, không tự tính
    //    hash rồi gửi hash lên (tránh client "áp đặt" hash tuỳ ý).
    // ---------------------------------------------------------
    if (action === 'dat_mat_khau') {
      const matKhauMoi = (body?.mat_khau_moi ?? '').toString();
      const sdt = body?.sdt ? (body.sdt as string).toString().trim() : null;

      if (matKhauMoi.length < 4) {
        return traVe({ loi: 'Mật khẩu cần tối thiểu 4 ký tự' }, 400);
      }

      const saltMoi = taoSalt();
      const hashMoi = await hashMatKhau(matKhauMoi, saltMoi);

      const banGhi: Record<string, unknown> = {
        tai_khoan: taiKhoan,
        mat_khau_hash: hashMoi,
        salt: saltMoi,
        so_lan_sai: 0,
      };
      if (sdt) banGhi.sdt = sdt;

      const { error } = await supabase
        .from('tai_khoan_dang_nhap')
        .upsert(banGhi);

      if (error) return traVe({ loi: error.message }, 500);
      return traVe({ thanh_cong: true });
    }

    return traVe({ loi: `Không hỗ trợ action "${action}"` }, 400);
  } catch (e) {
    return traVe({ loi: String(e) }, 500);
  }
});
