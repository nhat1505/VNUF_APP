// Authenticated Gemini proxy. API keys remain server-side; every call
// requires an active Supabase Auth profile and consumes a server-side quota.
import { createClient } from 'jsr:@supabase/supabase-js@2';

const MODEL = 'gemini-2.5-flash';
const OWNER_KEYS = [
  Deno.env.get('GEMINI_KEY_1'),
  Deno.env.get('GEMINI_KEY_2'),
  Deno.env.get('GEMINI_KEY_3'),
].filter((key): key is string => !!key?.trim());

const HEADERS: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Cache-Control': 'no-store',
};

function reply(message: string, status: number) {
  return new Response(message, {
    status,
    headers: { ...HEADERS, 'Content-Type': 'text/plain; charset=utf-8' },
  });
}

const url = Deno.env.get('SUPABASE_URL')!;
const testEndpoint = 'https://mfibuagolgouellgeozb.supabase.co';
const anonKey = Deno.env.get('SUPABASE_ANON_KEY') ??
  Deno.env.get('SUPABASE_PUBLISHABLE_KEY')!;
const service = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
  auth: { autoRefreshToken: false, persistSession: false },
});
const authClient = createClient(url, anonKey, {
  auth: { autoRefreshToken: false, persistSession: false },
});

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: HEADERS });
  if (req.method !== 'POST') return reply('Method not allowed', 405);
  if (url !== testEndpoint) return reply('Test project configuration required', 503);

  const token = (req.headers.get('Authorization') ?? '').match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return reply('Authentication required', 401);
  const { data: authData, error: authError } = await authClient.auth.getUser(token);
  const user = authData.user;
  if (authError || !user) return reply('Authentication required', 401);

  const { data: profile, error: profileError } = await service.from('app_profiles')
    .select('status,role').eq('id', user.id).maybeSingle();
  if (profileError || profile?.status !== 'active' ||
      !['student', 'teacher', 'owner'].includes(profile.role)) {
    return reply('Account is not active', 403);
  }

  const declaredLength = Number(req.headers.get('content-length') ?? '0');
  if (declaredLength > 1_600_000) return reply('Request too large', 413);
  let raw: string;
  let body: Record<string, unknown>;
  try {
    raw = await req.text();
    if (new TextEncoder().encode(raw).byteLength > 1_600_000) {
      return reply('Request too large', 413);
    }
    body = JSON.parse(raw);
  } catch {
    return reply('Invalid JSON', 400);
  }

  const contents = body.contents;
  const systemInstruction = typeof body.systemInstruction === 'string'
    ? body.systemInstruction
    : '';
  // The app includes the selected accounting chart and, for TT24, its course
  // notes in the system prompt. Keep a byte limit above and a generous
  // character limit here so valid lessons are not rejected as HTTP 400.
  if (!Array.isArray(contents) || contents.length === 0 || contents.length > 40 ||
      systemInstruction.length > 400_000) {
    return reply('Invalid chat request', 400);
  }

  let textCharacters = systemInstruction.length;
  for (const item of contents) {
    if (!item || typeof item !== 'object' || !Array.isArray((item as Record<string, unknown>).parts)) {
      return reply('Invalid chat request', 400);
    }
    for (const part of (item as { parts: unknown[] }).parts) {
      if (part && typeof part === 'object' && typeof (part as Record<string, unknown>).text === 'string') {
        textCharacters += ((part as Record<string, string>).text).length;
      }
    }
  }
  if (textCharacters > 450_000) return reply('Prompt too large', 413);

  if (OWNER_KEYS.length === 0) return reply('AI service is not configured', 503);
  const { data: allowed, error: quotaError } = await service.rpc('consume_ai_quota', {
    p_user_id: user.id,
  });
  if (quotaError) {
    console.error('AI quota check failed:', quotaError.message);
    return reply('AI service temporarily unavailable', 503);
  }
  if (allowed !== true) return reply('Rate limit exceeded', 429);

  const payload: Record<string, unknown> = {
    contents,
    generationConfig: { maxOutputTokens: 1200 },
  };
  if (systemInstruction.trim()) {
    payload.systemInstruction = { parts: [{ text: systemInstruction }] };
  }

  let upstream: Response | null = null;
  for (const key of OWNER_KEYS) {
    try {
      const controller = new AbortController();
      const timeout = setTimeout(() => controller.abort(), 60_000);
      const candidate = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:streamGenerateContent?alt=sse&key=${key}`,
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(payload),
          signal: controller.signal,
        },
      );
      clearTimeout(timeout);
      if (candidate.ok && candidate.body) {
        upstream = candidate;
        break;
      }
      console.error('Gemini upstream rejected request:', candidate.status);
      await candidate.body?.cancel();
    } catch (error) {
      console.error('Gemini upstream request failed:', String(error));
    }
  }

  if (!upstream?.body) return reply('AI service temporarily unavailable', 502);

  const reader = upstream.body.getReader();
  const decoder = new TextDecoder();
  const encoder = new TextEncoder();
  const stream = new ReadableStream<Uint8Array>({
    async start(controller) {
      let buffer = '';
      try {
        while (true) {
          const { done, value } = await reader.read();
          if (done) break;
          buffer += decoder.decode(value, { stream: true });
          const lines = buffer.split('\n');
          buffer = lines.pop() ?? '';
          for (const line of lines) {
            const trimmed = line.trim();
            if (!trimmed.startsWith('data:')) continue;
            const jsonText = trimmed.slice(5).trim();
            if (!jsonText || jsonText === '[DONE]') continue;
            try {
              const parsed = JSON.parse(jsonText);
              const text = parsed?.candidates?.[0]?.content?.parts?.[0]?.text;
              if (typeof text === 'string' && text.length) controller.enqueue(encoder.encode(text));
            } catch {
              // Ignore incomplete or malformed SSE frames.
            }
          }
        }
      } catch (error) {
        console.error('Gemini response stream failed:', String(error));
      } finally {
        try { await reader.cancel(); } catch { /* already closed */ }
        controller.close();
      }
    },
  });

  return new Response(stream, {
    headers: {
      ...HEADERS,
      'Content-Type': 'text/plain; charset=utf-8',
      'X-Content-Type-Options': 'nosniff',
    },
  });
});
