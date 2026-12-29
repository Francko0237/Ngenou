/**
 * Edge Function Supabase : translate-release
 *
 * Rôle : Traduit automatiquement du français vers l'anglais les textes
 *        d'une release (`title`, `notes`, `features[].{title, body}`)
 *        via l'API DeepSeek (`DEEPSEEK_API_KEY` stocké côté serveur).
 *
 * Authentification (l'une des deux méthodes requise) :
 *   1. Header `x-publish-token: <PUBLISH_RELEASE_TOKEN>`
 *   2. Header `Authorization: Bearer <USER_JWT>` d'un compte ayant
 *      `public.profiles.role = 'admin'`.
 *
 * Déploiement : verify_jwt = false (auth strictement vérifiée côté serveur,
 * compatible avec la désactivation des clés JWT legacy).
 */

const DEEPSEEK_API_URL = "https://api.deepseek.com/chat/completions";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-publish-token",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

interface FeatureInput {
  title: string;
  body?: string;
}

interface TranslatePayload {
  title: string;
  notes?: string;
  features?: FeatureInput[];
}

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
  });
}

function errorResponse(message: string, status: number): Response {
  return jsonResponse({ error: message }, status);
}

/** Comparaison en temps constant pour éviter les attaques par timing. */
function timingSafeEqual(a: string, b: string): boolean {
  const enc = new TextEncoder();
  const ab = enc.encode(a);
  const bb = enc.encode(b);
  if (ab.length !== bb.length) return false;
  let diff = 0;
  for (let i = 0; i < ab.length; i++) {
    diff |= ab[i] ^ bb[i];
  }
  return diff === 0;
}

function resolveServerKey(): { key: string; isNewSecretKey: boolean } {
  const secretKeysRaw = Deno.env.get("SUPABASE_SECRET_KEYS")?.trim() ?? "";
  if (secretKeysRaw) {
    try {
      const parsed = JSON.parse(secretKeysRaw) as Record<string, string>;
      const defaultKey = (parsed["default"] ?? Object.values(parsed)[0] ?? "").trim();
      if (defaultKey) {
        return { key: defaultKey, isNewSecretKey: defaultKey.startsWith("sb_secret_") };
      }
    } catch (e) {
      console.error("Failed to parse SUPABASE_SECRET_KEYS:", e);
    }
  }
  const legacyKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")?.trim() ?? "";
  return { key: legacyKey, isNewSecretKey: legacyKey.startsWith("sb_secret_") };
}

function buildAdminHeaders(
  serverKey: { key: string; isNewSecretKey: boolean },
): Record<string, string> {
  const headers: Record<string, string> = {
    apikey: serverKey.key,
    "Content-Type": "application/json",
  };
  if (!serverKey.isNewSecretKey) {
    headers.Authorization = `Bearer ${serverKey.key}`;
  }
  return headers;
}

async function authorizeRequest(
  req: Request,
  supabaseUrl: string,
  serverKey: { key: string; isNewSecretKey: boolean },
): Promise<{ authorized: boolean; mode?: "token" | "admin_jwt"; error?: string; status?: number }> {
  // 1. Authentification par secret dédié `x-publish-token`
  const providedToken = req.headers.get("x-publish-token")?.trim() ?? "";
  const expectedToken = Deno.env.get("PUBLISH_RELEASE_TOKEN")?.trim() ?? "";
  if (providedToken.length > 0) {
    if (expectedToken.length === 0) {
      console.error("PUBLISH_RELEASE_TOKEN secret is not configured");
      return { authorized: false, error: "Server configuration error", status: 500 };
    }
    if (timingSafeEqual(providedToken, expectedToken)) {
      return { authorized: true, mode: "token" };
    }
    return { authorized: false, error: "Invalid publish token", status: 401 };
  }

  // 2. Fallback : JWT utilisateur vérifié + `profiles.role === 'admin'`
  const authHeader = req.headers.get("Authorization")?.trim() ?? "";
  if (!authHeader.startsWith("Bearer ")) {
    return {
      authorized: false,
      error: "Missing x-publish-token or Bearer Authorization header",
      status: 401,
    };
  }
  const jwt = authHeader.slice("Bearer ".length).trim();
  if (!jwt) {
    return { authorized: false, error: "Empty Bearer token", status: 401 };
  }

  const userRes = await fetch(`${supabaseUrl}/auth/v1/user`, {
    headers: {
      apikey: serverKey.key,
      Authorization: `Bearer ${jwt}`,
    },
  });
  if (!userRes.ok) {
    return { authorized: false, error: "Invalid or expired user token", status: 401 };
  }
  const userData = await userRes.json() as { id?: string };
  if (!userData?.id) {
    return { authorized: false, error: "Unable to resolve user", status: 401 };
  }

  const profileRes = await fetch(
    `${supabaseUrl}/rest/v1/profiles?id=eq.${encodeURIComponent(userData.id)}&select=role&limit=1`,
    {
      headers: buildAdminHeaders(serverKey),
    },
  );
  if (!profileRes.ok) {
    console.error("Profile lookup failed:", profileRes.status, await profileRes.text());
    return { authorized: false, error: "Authorization check failed", status: 500 };
  }
  const profiles = await profileRes.json() as Array<{ role?: string }>;
  if (profiles[0]?.role !== "admin") {
    return { authorized: false, error: "Admin role required", status: 403 };
  }

  return { authorized: true, mode: "admin_jwt" };
}

function stripCodeFences(raw: string): string {
  const trimmed = raw.trim();
  if (trimmed.startsWith("```")) {
    return trimmed
      .replace(/^```(?:json)?\s*/i, "")
      .replace(/\s*```$/, "")
      .trim();
  }
  return trimmed;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return errorResponse("Method not allowed", 405);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL")?.trim() ?? "";
  const serverKey = resolveServerKey();
  if (!supabaseUrl || !serverKey.key) {
    console.error("SUPABASE_URL or SUPABASE_SECRET_KEYS/SUPABASE_SERVICE_ROLE_KEY is missing");
    return errorResponse("Server configuration error", 500);
  }

  const auth = await authorizeRequest(req, supabaseUrl, serverKey);
  if (!auth.authorized) {
    return errorResponse(auth.error ?? "Unauthorized", auth.status ?? 401);
  }

  const deepseekKey = Deno.env.get("DEEPSEEK_API_KEY")?.trim() ?? "";
  if (!deepseekKey) {
    console.error("DEEPSEEK_API_KEY secret is not set");
    return errorResponse("Server configuration error", 500);
  }

  let payload: TranslatePayload;
  try {
    payload = await req.json() as TranslatePayload;
  } catch {
    return errorResponse("Invalid JSON body", 400);
  }

  const title = typeof payload.title === "string" ? payload.title.trim() : "";
  const notes = typeof payload.notes === "string" ? payload.notes : "";
  const rawFeatures = payload.features ?? [];

  if (!title) {
    return errorResponse("'title' must be a non-empty string", 400);
  }
  if (!Array.isArray(rawFeatures)) {
    return errorResponse("'features' must be an array", 400);
  }

  const features = rawFeatures.map((f) => ({
    title: typeof f?.title === "string" ? f.title.trim() : "",
    body: typeof f?.body === "string" ? f.body : "",
  }));

  const systemPrompt = [
    "You are a professional French-to-English software release notes translator for the Ngenou educational app.",
    "Translate the provided JSON object from French into natural, clear, idiomatic English.",
    "Rules:",
    "- Preserve bullet points (•), line breaks (\\n), version numbers, and technical terms.",
    "- Keep product names unchanged: 'Ngenou', 'Ngenou Assets'. Translate 'Ngenou IA' as 'Ngenou AI'.",
    "- Preserve the exact same number and order of items in 'features'.",
    "- If an input string is empty, return an empty string for that field.",
    "- Return ONLY a valid JSON object matching exactly this schema:",
    '{"title_en": string, "notes_en": string, "features": [{"title_en": string, "body_en": string}]}',
  ].join("\n");

  let deepseekRes: Response;
  try {
    deepseekRes = await fetch(DEEPSEEK_API_URL, {
      method: "POST",
      headers: {
        "Content-Type": "application/json; charset=utf-8",
        Authorization: `Bearer ${deepseekKey}`,
      },
      body: JSON.stringify({
        model: "deepseek-chat",
        temperature: 0.2,
        max_tokens: 4096,
        stream: false,
        response_format: { type: "json_object" },
        messages: [
          { role: "system", content: systemPrompt },
          { role: "user", content: JSON.stringify({ title, notes, features }) },
        ],
      }),
    });
  } catch (err) {
    console.error("DeepSeek fetch failed:", err);
    return errorResponse("Failed to reach DeepSeek API", 502);
  }

  if (!deepseekRes.ok) {
    const errText = await deepseekRes.text();
    console.error(`DeepSeek error ${deepseekRes.status}: ${errText}`);
    return errorResponse(`DeepSeek API error (${deepseekRes.status})`, 502);
  }

  let rawContent = "";
  try {
    const data = await deepseekRes.json() as {
      choices?: Array<{ message?: { content?: string } }>;
    };
    rawContent = data.choices?.[0]?.message?.content ?? "";
  } catch (err) {
    console.error("Failed to read DeepSeek response:", err);
    return errorResponse("Invalid response from DeepSeek", 502);
  }

  if (!rawContent.trim()) {
    return errorResponse("Empty response from DeepSeek", 502);
  }

  let parsed: {
    title_en?: unknown;
    notes_en?: unknown;
    features?: unknown;
  };
  try {
    parsed = JSON.parse(stripCodeFences(rawContent)) as typeof parsed;
  } catch (err) {
    console.error("Failed to parse DeepSeek JSON:", err, rawContent);
    return errorResponse("Translation returned invalid JSON", 502);
  }

  const titleEn = typeof parsed.title_en === "string" && parsed.title_en.trim()
    ? parsed.title_en.trim()
    : title;
  const notesEn = typeof parsed.notes_en === "string"
    ? parsed.notes_en.trim()
    : notes;

  const translatedFeaturesRaw = Array.isArray(parsed.features) ? parsed.features : [];
  const translatedFeatures = features.map((orig, index) => {
    const item = translatedFeaturesRaw[index] as {
      title_en?: unknown;
      body_en?: unknown;
    } | undefined;
    const fTitleEn = typeof item?.title_en === "string" && item.title_en.trim()
      ? item.title_en.trim()
      : orig.title;
    const fBodyEn = typeof item?.body_en === "string"
      ? item.body_en.trim()
      : orig.body;
    return {
      title_en: fTitleEn,
      body_en: fBodyEn,
    };
  });

  return jsonResponse({
    ok: true,
    title_en: titleEn,
    notes_en: notesEn,
    features: translatedFeatures,
  });
});
