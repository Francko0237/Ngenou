/**
 * Edge Function Supabase : publish-release
 *
 * Rôle : Point d'entrée sécurisé pour créer / mettre à jour une release
 *        dans `public.app_releases` et ses `public.release_features`
 *        sans JAMAIS exposer la clé `service_role` côté script ou client.
 *
 * Authentification (l'une des deux méthodes requise) :
 *   1. Header `x-publish-token: <PUBLISH_RELEASE_TOKEN>`
 *      (secret dédié et révocable défini via `supabase secrets set`)
 *   2. Header `Authorization: Bearer <USER_JWT>` d'un compte ayant
 *      `public.profiles.role = 'admin'`.
 *
 * Endpoint : POST /functions/v1/publish-release
 * Déploiement recommandé :
 *   supabase functions deploy publish-release --no-verify-jwt
 *   (la fonction vérifie strictement le token ou le JWT admin côté serveur)
 */

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-publish-token",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

interface FeatureInput {
  title: string;
  title_en?: string | null;
  body?: string;
  body_en?: string | null;
  description?: string;
  image_url?: string | null;
  icon?: string;
  sort_order?: number;
}

interface ReleasePayload {
  version_name: string;
  version_code: number;
  title: string;
  title_en?: string | null;
  notes?: string;
  notes_en?: string | null;
  apk_url?: string;
  windows_url?: string;
  linux_url?: string;
  apk_size?: string | null;
  windows_size?: string | null;
  linux_size?: string | null;
  force_update?: boolean;
  is_published?: boolean;
  published_at?: string;
  features?: FeatureInput[];
}

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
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

function isValidOptionalUrl(value: unknown): boolean {
  if (value === undefined || value === null || value === "") return true;
  if (typeof value !== "string") return false;
  try {
    const parsed = new URL(value);
    return parsed.protocol === "https:" || parsed.protocol === "http:";
  } catch {
    return false;
  }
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
  // Les nouvelles clés sb_secret_* doivent être envoyées uniquement dans `apikey`.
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

  // ── Vérification d'identité ──────────────────────────────────────────────
  const auth = await authorizeRequest(req, supabaseUrl, serverKey);
  if (!auth.authorized) {
    return errorResponse(auth.error ?? "Unauthorized", auth.status ?? 401);
  }

  // ── Validation du payload ────────────────────────────────────────────────
  let payload: ReleasePayload;
  try {
    payload = await req.json() as ReleasePayload;
  } catch {
    return errorResponse("Invalid JSON body", 400);
  }

  const versionName = typeof payload.version_name === "string"
    ? payload.version_name.trim()
    : "";
  const versionCode = payload.version_code;
  const title = typeof payload.title === "string" ? payload.title.trim() : "";
  const notes = typeof payload.notes === "string" ? payload.notes : "";

  if (!versionName) {
    return errorResponse("'version_name' must be a non-empty string", 400);
  }
  if (
    typeof versionCode !== "number" ||
    !Number.isInteger(versionCode) ||
    versionCode <= 0
  ) {
    return errorResponse("'version_code' must be a positive integer", 400);
  }
  if (!title) {
    return errorResponse("'title' must be a non-empty string", 400);
  }
  if (
    !isValidOptionalUrl(payload.apk_url) ||
    !isValidOptionalUrl(payload.windows_url) ||
    !isValidOptionalUrl(payload.linux_url)
  ) {
    return errorResponse("Release URLs must be valid http(s) URLs", 400);
  }
  if (payload.features !== undefined && !Array.isArray(payload.features)) {
    return errorResponse("'features' must be an array", 400);
  }

  const publishedAt =
    typeof payload.published_at === "string" && payload.published_at.trim()
      ? payload.published_at.trim()
      : new Date().toISOString();
  if (Number.isNaN(Date.parse(publishedAt))) {
    return errorResponse("'published_at' must be a valid ISO date string", 400);
  }

  const releaseRow: Record<string, unknown> = {
    version_name: versionName,
    version_code: versionCode,
    title,
    notes,
    force_update: Boolean(payload.force_update ?? false),
    is_published: payload.is_published ?? true,
    published_at: publishedAt,
    updated_at: new Date().toISOString(),
  };

  if (typeof payload.title_en === "string") {
    releaseRow.title_en = payload.title_en.trim();
  } else if (payload.title_en === null) {
    releaseRow.title_en = null;
  }
  if (typeof payload.notes_en === "string") {
    releaseRow.notes_en = payload.notes_en.trim();
  } else if (payload.notes_en === null) {
    releaseRow.notes_en = null;
  }
  if (typeof payload.apk_url === "string") releaseRow.apk_url = payload.apk_url.trim();
  if (typeof payload.windows_url === "string") {
    releaseRow.windows_url = payload.windows_url.trim();
  }
  if (typeof payload.linux_url === "string") releaseRow.linux_url = payload.linux_url.trim();
  if (payload.apk_size !== undefined) releaseRow.apk_size = payload.apk_size;
  if (payload.windows_size !== undefined) releaseRow.windows_size = payload.windows_size;
  if (payload.linux_size !== undefined) releaseRow.linux_size = payload.linux_size;

  const adminHeaders = buildAdminHeaders(serverKey);

  // ── Upsert dans `public.app_releases` (par `version_code`) ───────────────
  const upsertRes = await fetch(
    `${supabaseUrl}/rest/v1/app_releases?on_conflict=version_code`,
    {
      method: "POST",
      headers: {
        ...adminHeaders,
        Prefer: "resolution=merge-duplicates,return=representation",
      },
      body: JSON.stringify(releaseRow),
    },
  );
  if (!upsertRes.ok) {
    const errText = await upsertRes.text();
    console.error("app_releases upsert failed:", upsertRes.status, errText);
    return errorResponse(
      `Failed to save app_releases (${upsertRes.status}): ${errText}`,
      502,
    );
  }

  const savedRows = await upsertRes.json() as Array<{ id: string }>;
  const releaseId = savedRows[0]?.id;
  if (!releaseId) {
    return errorResponse("Release saved without returned id", 502);
  }

  // ── Remplacement idempotent de `public.release_features` ─────────────────
  let featuresCount = 0;
  if (payload.features !== undefined) {
    const delRes = await fetch(
      `${supabaseUrl}/rest/v1/release_features?release_id=eq.${encodeURIComponent(releaseId)}`,
      {
        method: "DELETE",
        headers: adminHeaders,
      },
    );
    if (!delRes.ok) {
      const errText = await delRes.text();
      console.error("release_features delete failed:", delRes.status, errText);
      return errorResponse(
        `Failed to reset release_features (${delRes.status}): ${errText}`,
        502,
      );
    }

    const featuresPayload = payload.features
      .filter((f) => f && typeof f.title === "string" && f.title.trim().length > 0)
      .map((f, index) => ({
        release_id: releaseId,
        title: f.title.trim(),
        title_en: typeof f.title_en === "string" ? f.title_en.trim() : null,
        body: typeof f.body === "string"
          ? f.body
          : (typeof f.description === "string" ? f.description : ""),
        body_en: typeof f.body_en === "string" ? f.body_en.trim() : null,
        description: typeof f.description === "string" ? f.description : "",
        image_url: f.image_url ?? null,
        icon: typeof f.icon === "string" && f.icon.trim() ? f.icon.trim() : "star",
        sort_order: typeof f.sort_order === "number" ? f.sort_order : index,
      }));

    if (featuresPayload.length > 0) {
      const featRes = await fetch(`${supabaseUrl}/rest/v1/release_features`, {
        method: "POST",
        headers: adminHeaders,
        body: JSON.stringify(featuresPayload),
      });
      if (!featRes.ok) {
        const errText = await featRes.text();
        console.error("release_features insert failed:", featRes.status, errText);
        return errorResponse(
          `Failed to save release_features (${featRes.status}): ${errText}`,
          502,
        );
      }
      featuresCount = featuresPayload.length;
    }
  }

  return jsonResponse({
    ok: true,
    release_id: releaseId,
    version_name: versionName,
    version_code: versionCode,
    features_count: featuresCount,
    auth_mode: auth.mode,
  });
});
