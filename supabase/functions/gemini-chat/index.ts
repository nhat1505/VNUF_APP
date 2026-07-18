// ==========================================
// EDGE FUNCTION: gemini-chat
// ==========================================
// Proxy giữa app Flutter và Gemini API. Toàn bộ 3 API key Gemini chỉ tồn
// tại ở đây (dưới dạng secrets của Supabase), KHÔNG còn nhúng trong app.
//
// Luồng xử lý:
// 1. Nhận { systemInstruction, contents } từ app (đúng format Gemini REST).
// 2. Thử lần lượt từng key trong GEMINI_KEY_1 / _2 / _3.
// 3. CHỈ khi 1 key trả về HTTP OK mới bắt đầu forward stream cho app -
//    tránh tình trạng nối lẫn nội dung của 2 lần gọi AI khác nhau khi
//    phải đổi key giữa chừng (bug đã gặp ở bản gọi thẳng SDK từ client).
// 4. Server chỉ trả về phần TEXT thuần đã trích từ SSE của Gemini (không
//    trả nguyên JSON) để phía Dart client parse cực đơn giản.
//
// Deploy:
//   supabase functions deploy gemini-chat
//   supabase secrets set GEMINI_KEY_1=xxx GEMINI_KEY_2=yyy GEMINI_KEY_3=zzz
//
// Test nhanh (sau khi deploy):
//   curl -X POST 'https://<project-ref>.supabase.co/functions/v1/gemini-chat' \
//     -H "Authorization: Bearer <anon-key>" \
//     -H "Content-Type: application/json" \
//     -d '{"contents":[{"role":"user","parts":[{"text":"Xin chào"}]}]}'

import { serve } from "https://deno.land/std@0.224.0/http/server.ts";

const MODEL = "gemini-2.5-flash";

const GEMINI_KEYS = [
  Deno.env.get("GEMINI_KEY_1"),
  Deno.env.get("GEMINI_KEY_2"),
  Deno.env.get("GEMINI_KEY_3"),
].filter((k): k is string => !!k && k.trim().length > 0);

const CORS_HEADERS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

interface YeuCauChat {
  systemInstruction?: string;
  contents?: unknown[];
}

serve(async (req: Request) => {
  // Trình duyệt / một số client sẽ gửi preflight OPTIONS trước.
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }

  if (req.method !== "POST") {
    return new Response("Chỉ hỗ trợ phương thức POST", {
      status: 405,
      headers: CORS_HEADERS,
    });
  }

  if (GEMINI_KEYS.length === 0) {
    return new Response(
      "Server chưa cấu hình GEMINI_KEY_1/2/3 (supabase secrets set ...)",
      { status: 500, headers: CORS_HEADERS },
    );
  }

  let body: YeuCauChat;
  try {
    body = await req.json();
  } catch {
    return new Response("Body không phải JSON hợp lệ", {
      status: 400,
      headers: CORS_HEADERS,
    });
  }

  const { systemInstruction, contents } = body;
  if (!contents || !Array.isArray(contents) || contents.length === 0) {
    return new Response("Thiếu trường 'contents' (mảng rỗng hoặc không có)", {
      status: 400,
      headers: CORS_HEADERS,
    });
  }

  const payload: Record<string, unknown> = { contents };
  if (systemInstruction && systemInstruction.trim().length > 0) {
    payload.systemInstruction = { parts: [{ text: systemInstruction }] };
  }

  // Thử lần lượt từng key. Chỉ "chốt" dùng 1 key khi Gemini trả HTTP OK -
  // lúc đó mới bắt đầu forward stream, không bao giờ trộn 2 lần gọi.
  let upstream: Response | null = null;
  let loiCuoiCung = "";

  for (const key of GEMINI_KEYS) {
    try {
      const resp = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:streamGenerateContent?alt=sse&key=${key}`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify(payload),
        },
      );

      if (resp.ok && resp.body) {
        upstream = resp;
        break;
      }

      loiCuoiCung = `HTTP ${resp.status}: ${await resp.text().catch(() => "")}`;
    } catch (e) {
      loiCuoiCung = String(e);
    }
  }

  if (!upstream || !upstream.body) {
    console.error("Tất cả API key Gemini đều lỗi:", loiCuoiCung);
    return new Response(
      `Hệ thống AI hiện đang quá tải hoặc cấu hình key sai: ${loiCuoiCung}`,
      { status: 502, headers: CORS_HEADERS },
    );
  }

  // Đọc SSE gốc từ Gemini, chỉ trích xuất phần text và phát lại dạng
  // plain-text stream đơn giản cho app Flutter.
  const reader = upstream.body.getReader();
  const decoder = new TextDecoder();
  const encoder = new TextEncoder();

  const stream = new ReadableStream<Uint8Array>({
    async start(controller) {
      let buffer = "";
      try {
        while (true) {
          const { done, value } = await reader.read();
          if (done) break;
          buffer += decoder.decode(value, { stream: true });

          const dongDuLieu = buffer.split("\n");
          buffer = dongDuLieu.pop() ?? "";

          for (const dong of dongDuLieu) {
            const line = dong.trim();
            if (!line.startsWith("data:")) continue;
            const jsonStr = line.slice(5).trim();
            if (!jsonStr || jsonStr === "[DONE]") continue;

            try {
              const parsed = JSON.parse(jsonStr);
              const text = parsed?.candidates?.[0]?.content?.parts?.[0]?.text;
              if (typeof text === "string" && text.length > 0) {
                controller.enqueue(encoder.encode(text));
              }
            } catch {
              // Bỏ qua dòng JSON lỗi/không đầy đủ, không làm hỏng cả stream.
            }
          }
        }
      } catch (e) {
        console.error("Lỗi khi đọc stream từ Gemini:", e);
      } finally {
        controller.close();
      }
    },
  });

  return new Response(stream, {
    headers: {
      ...CORS_HEADERS,
      "Content-Type": "text/plain; charset=utf-8",
      "Cache-Control": "no-cache",
    },
  });
});