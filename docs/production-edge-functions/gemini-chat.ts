import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createClient } from 'jsr:@supabase/supabase-js@2';

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Cache-Control": "no-store",
};

const endpoint = 'https://ocuqykkbohdkvbndutlc.supabase.co';
const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
const service = createClient(endpoint, serviceKey, {
  auth: { persistSession: false, autoRefreshToken: false },
});
const auth = createClient(endpoint, Deno.env.get('SUPABASE_ANON_KEY') ?? '', {
  auth: { persistSession: false, autoRefreshToken: false },
}).auth;

function reply(message: string, status: number) {
  return new Response(message, {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'text/plain; charset=utf-8' },
  });
}

function decodeBase64Url(value: string): Uint8Array {
  const base64 = value.replace(/-/g, '+').replace(/_/g, '/');
  return Uint8Array.from(atob(base64.padEnd(Math.ceil(base64.length / 4) * 4, '=')),
    char => char.charCodeAt(0));
}

async function legacyAccount(token: string): Promise<string | null> {
  const pieces = token.split('.');
  if (pieces.length !== 3 || !['v1', 'v2'].includes(pieces[0]) ||
      token.length > 1000) return null;
  try {
    const payload = JSON.parse(new TextDecoder().decode(decodeBase64Url(pieces[1])));
    if (typeof payload.sub !== 'string' || payload.sub.length < 1 ||
        payload.sub.length > 128 ||
        (pieces[0] === 'v1' ? !/^[0-9a-f]{64}$/.test(payload.ph) :
          !/^[A-Za-z0-9_-]{43}$/.test(payload.rev)) ||
        typeof payload.exp !== 'number' ||
        payload.exp <= Date.now() || payload.exp > Date.now() + 14 * 24 * 60 * 60 * 1000) {
      return null;
    }
    const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(serviceKey),
      { name: 'HMAC', hash: 'SHA-256' }, false, ['verify']);
    const valid = await crypto.subtle.verify('HMAC', key, decodeBase64Url(pieces[2]),
      new TextEncoder().encode(`${pieces[0]}.${pieces[1]}`));
    if (!valid) return null;
    const { data, error } = await service.from('tai_khoan_dang_nhap')
      .select('mat_khau_hash,so_lan_sai').eq('tai_khoan', payload.sub).maybeSingle();
    if (error || !data || (data.so_lan_sai ?? 0) >= 5) return null;
    if (pieces[0] === 'v1') {
      // Existing sessions expire naturally within 14 days. New sessions use
      // v2 and never include the password hash in the readable payload.
      if (data.mat_khau_hash !== payload.ph) return null;
    } else {
      const validRevision = await crypto.subtle.verify('HMAC', key,
        decodeBase64Url(payload.rev),
        new TextEncoder().encode(`rev:${payload.sub}:${data.mat_khau_hash}`));
      if (!validRevision) return null;
    }
    return payload.sub;
  } catch {
    return null;
  }
}

async function accountForRequest(req: Request): Promise<string | null> {
  const token = req.headers.get('Authorization')?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return null;
  if (token.startsWith('v1.') || token.startsWith('v2.')) {
    const account = await legacyAccount(token);
    return account ? `legacy:${account}` : null;
  }
  const { data, error } = await auth.getUser(token);
  if (error || !data.user) return null;
  const { data: profile, error: profileError } = await service.from('app_profiles')
    .select('role,status').eq('id', data.user.id).maybeSingle();
  if (profileError || profile?.status !== 'active' ||
      !['student', 'teacher', 'owner'].includes(profile.role)) return null;
  return `auth:${data.user.id}`;
}

function getKeys(): string[] {
  return [
    Deno.env.get("GEMINI_KEY_1"),
    Deno.env.get("GEMINI_KEY_2"),
    Deno.env.get("GEMINI_KEY_3"),
  ].filter((k): k is string => !!k && k.trim().length > 0);
}

// ============================================================
// PHẦN MỚI: PHIÊN ÂM ÂM THANH (Gemini 3.5 Transcribe)
// ============================================================

// Bước 1+2: Upload audio lên Files API bằng resumable upload,
// trả về file URI để dùng cho bước phiên âm.
async function uploadAudioToFilesAPI(
  key: string,
  audioBytes: Uint8Array,
  mimeType: string,
): Promise<{ uri: string; mimeType: string }> {
  // Bước 1: khởi tạo phiên upload, Google trả về 1 URL upload riêng qua header
  const startRes = await fetch(
    "https://generativelanguage.googleapis.com/upload/v1beta/files",
    {
      method: "POST",
      headers: {
        "x-goog-api-key": key,
        "X-Goog-Upload-Protocol": "resumable",
        "X-Goog-Upload-Command": "start",
        "X-Goog-Upload-Header-Content-Length": String(audioBytes.byteLength),
        "X-Goog-Upload-Header-Content-Type": mimeType,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ file: { display_name: `audio_${Date.now()}` } }),
    },
  );

  if (!startRes.ok) {
    throw new Error("Không khởi tạo được upload: " + (await startRes.text()));
  }

  const uploadUrl = startRes.headers.get("x-goog-upload-url");
  if (!uploadUrl) throw new Error("Google không trả về upload URL.");

  // Bước 2: đẩy toàn bộ bytes lên, đánh dấu upload + finalize trong 1 lần
  const uploadRes = await fetch(uploadUrl, {
    method: "POST",
    headers: {
      "Content-Length": String(audioBytes.byteLength),
      "X-Goog-Upload-Offset": "0",
      "X-Goog-Upload-Command": "upload, finalize",
    },
    body: audioBytes,
  });

  if (!uploadRes.ok) {
    throw new Error("Upload audio thất bại: " + (await uploadRes.text()));
  }

  const fileInfo = await uploadRes.json();
  return { uri: fileInfo.file.uri, mimeType: fileInfo.file.mimeType };
}

// Bước 3: gọi Interactions API để phiên âm file đã upload
async function transcribeAudio(
  key: string,
  fileUri: string,
  mimeType: string,
  opts: {
    languageCodes?: string[];
    customVocabulary?: string[];
    smart?: boolean; // true = chế độ "smart" (lọc từ đệm, tự định dạng)
  } = {},
): Promise<string> {
  // Lưu ý: chế độ "smart" KHÔNG tương thích với timestamp/diarization,
  // nên chỉ dùng verbatim khi cần 2 tính năng đó.
  const modeConfig = opts.smart ? "smart" : { type: "verbatim" };

  const body = {
    model: "gemini-3.5-transcribe",
    input: [{ type: "audio", uri: fileUri, mime_type: mimeType }],
    generation_config: {
      transcription_config: {
        language_codes: opts.languageCodes ?? ["vi-VN"],
        custom_vocabulary: opts.customVocabulary ?? [],
        mode: modeConfig,
      },
    },
  };

  const res = await fetch(
    "https://generativelanguage.googleapis.com/v1beta/interactions",
    {
      method: "POST",
      headers: {
        "x-goog-api-key": key,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(body),
    },
  );

  if (!res.ok) {
    throw new Error("Lỗi phiên âm: " + (await res.text()));
  }

  const data = await res.json();

  // Log để xác nhận model & id của interaction đã xử lý request này
  console.log("✅ Interaction ID:", data.id);
  console.log("✅ Model đã dùng:", data.model ?? "gemini-3.5-transcribe (theo request)");

  return data.output_text ?? "";
}

// ============================================================
// SERVER CHÍNH
// ============================================================

serve(async (req) => {
  // Phản hồi mượt mà cho App Flutter
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== 'POST') return reply('Method not allowed', 405);
  if (Deno.env.get('SUPABASE_URL') !== endpoint || !serviceKey) {
    return reply('AI service is not configured', 503);
  }

  try {
    const account = await accountForRequest(req);
    if (!account) return reply('Authentication required', 401);
    const declaredLength = Number(req.headers.get('content-length') ?? 0);
    if (declaredLength > 8_000_000) return reply('Request too large', 413);
    const raw = await req.text();
    if (new TextEncoder().encode(raw).byteLength > 8_000_000) {
      return reply('Request too large', 413);
    }
    let payload: Record<string, unknown>;
    try {
      payload = JSON.parse(raw);
      if (!payload || typeof payload !== 'object' || Array.isArray(payload)) {
        return reply('Invalid request', 400);
      }
    } catch {
      return reply('Invalid JSON', 400);
    }

    // Gom key, lọc bỏ những khóa rỗng
    const keys = getKeys();
    if (keys.length === 0) {
      return reply('AI service is not configured', 503);
    }

    if (payload.action === 'transcribe') {
      if (typeof payload.audio_base64 !== 'string' ||
          payload.audio_base64.length > 6_000_000 ||
          typeof payload.mime_type !== 'string' ||
          !payload.mime_type.startsWith('audio/')) return reply('Invalid audio', 400);
    } else {
      if (raw.length > 1_600_000 || !Array.isArray(payload.contents) ||
          payload.contents.length === 0 || payload.contents.length > 40 ||
          (payload.systemInstruction != null &&
           typeof payload.systemInstruction !== 'string')) {
        return reply('Invalid chat request', 400);
      }
    }

    const { data: allowed, error: quotaError } = await service.rpc('consume_legacy_ai_quota', {
      p_account_id: account,
    });
    if (quotaError) {
      console.error('AI quota unavailable:', quotaError.message);
      return reply('AI service temporarily unavailable', 503);
    }
    if (allowed !== true) return reply('Rate limit exceeded', 429);

    // ---------- NHÁNH 1: PHIÊN ÂM ÂM THANH ----------
    // App Flutter gửi lên dạng:
    // {
    //   "action": "transcribe",
    //   "audio_base64": "...",       // bytes audio đã encode base64
    //   "mime_type": "audio/m4a",    // đúng định dạng file ghi âm
    //   "language_codes": ["vi-VN"], // optional
    //   "custom_vocabulary": [...],  // optional
    //   "smart": true                // optional, true = văn bản đã lọc sạch
    // }
    if (payload.action === "transcribe") {
      const audio_base64 = payload.audio_base64 as string;
      const mime_type = payload.mime_type as string;
      const language_codes = Array.isArray(payload.language_codes)
        ? payload.language_codes.filter((value): value is string => typeof value === 'string')
        : undefined;
      const custom_vocabulary = Array.isArray(payload.custom_vocabulary)
        ? payload.custom_vocabulary.filter((value): value is string => typeof value === 'string')
        : undefined;
      const smart = payload.smart === true;

      if (!audio_base64 || !mime_type) {
        throw new Error("Thiếu audio_base64 hoặc mime_type trong request.");
      }

      const audioBytes = Uint8Array.from(atob(audio_base64), (c) => c.charCodeAt(0));

      let lastError: unknown = null;

      // Cơ chế luân chuyển key: thử lần lượt tới khi có key chạy được
      for (const key of keys) {
        try {
          console.log("🎙️ Đang upload audio lên Files API...");
          const { uri, mimeType } = await uploadAudioToFilesAPI(key, audioBytes, mime_type);

          console.log("📝 Đang phiên âm...");
          const transcript = await transcribeAudio(key, uri, mimeType, {
            languageCodes: language_codes,
            customVocabulary: custom_vocabulary,
            smart,
          });

          return new Response(JSON.stringify({ transcript }), {
            headers: { ...corsHeaders, "Content-Type": "application/json" },
          });
        } catch (err) {
          console.warn("⚠️ Key này lỗi, tự động thử key tiếp theo...", err);
          lastError = err;
          continue;
        }
      }

      throw new Error("Tất cả key đều lỗi khi phiên âm: " + String(lastError));
    }

    // ---------- NHÁNH 2: CHAT STREAMING (giữ nguyên như cũ) ----------
    const { contents, systemInstruction } = payload;

    // Model đang hoạt động ổn định - KHÔNG đổi sang gemini-1.5-* vì
    // dòng Gemini 1.5 đã bị Google khai tử (trả về 404 vĩnh viễn).
    const MODEL = "gemini-2.5-flash";
    console.log("🔥 ĐANG CHẠY MODEL:", MODEL);

    const chatBody = {
      contents,
      systemInstruction: systemInstruction
        ? { parts: [{ text: systemInstruction }] }
        : undefined,
      generationConfig: { maxOutputTokens: 1200 },
    };

    let response: Response | undefined;
    let success = false;
    let errorData: string | null = null;

    for (const key of keys) {
      const url = `https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:streamGenerateContent?alt=sse&key=${key}`;

      response = await fetch(url, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(chatBody),
      });

      if (response.ok) {
        success = true;
        break;
      } else if (response.status === 429) {
        console.warn("⚠️ Key này đã hết lượt, tự động nhảy sang Key tiếp theo...");
        await response.text();
        continue;
      } else {
        await response.text();
        console.error("Gemini upstream rejected request:", response.status);
        break;
      }
    }

    if (!success || !response || !response.body) {
      console.error('Gemini request failed:', response?.status ?? 0,
        errorData?.slice(0, 200) ?? '');
      return reply('AI service temporarily unavailable', 502);
    }

    const reader = response.body.getReader();
    const decoder = new TextDecoder();
    let buffer = "";

    const stream = new ReadableStream({
      async start(controller) {
        const encoder = new TextEncoder();
        while (true) {
          const { done, value } = await reader.read();
          if (done) break;
          buffer += decoder.decode(value, { stream: true });

          const lines = buffer.split("\n");
          buffer = lines.pop() ?? "";

          for (const line of lines) {
            const trimmed = line.trim();
            if (!trimmed.startsWith("data:")) continue;
            const jsonStr = trimmed.slice(5).trim();
            if (!jsonStr || jsonStr === "[DONE]") continue;
            try {
              const parsed = JSON.parse(jsonStr);
              const text = parsed?.candidates?.[0]?.content?.parts?.[0]?.text;
              if (text) controller.enqueue(encoder.encode(text));
            } catch (_e) {
              // bỏ qua an toàn
            }
          }
        }
        controller.close();
      },
    });

    return new Response(stream, {
      headers: { ...corsHeaders, "Content-Type": "text/plain; charset=utf-8" },
    });
  } catch (error: any) {
    console.error('AI proxy failed:', String(error));
    return reply('AI service temporarily unavailable', 503);
  }
});
