/**
 * Cloudflare Worker : ngenou-media-upload
 *
 * Rôle : Point d'upload sécurisé vers le bucket R2 `ngenou-media`
 *        (`https://media.ngenou.top`) pour :
 *        - scope = "posts" : images de publications (max 5 Mo, jpeg/png/webp)
 *        - scope = "chat"  : fichiers de conversations DMs & groupes
 *                            (voice, audio, image, PDF, documents, max 5 Mo)
 *
 * Sécurité :
 *  - Vérifie le JWT utilisateur Supabase via `/auth/v1/user` avec la clé
 *    publishable (aucun secret sensible dans le Worker ni dans Flutter).
 *  - Valide strictement les extensions, types MIME, tailles et dossiers.
 *  - Force la clé R2 avec `userId` authentifié + horodatage + UUID court.
 */

const POST_MAX_BYTES = 5 * 1024 * 1024; // 5 Mo
const CHAT_MAX_BYTES = 5 * 1024 * 1024; // 5 Mo max (tout fichier)

const POST_ALLOWED_EXT_MIME = new Map([
  ["jpg", "image/jpeg"],
  ["jpeg", "image/jpeg"],
  ["png", "image/png"],
  ["webp", "image/webp"],
]);

const CHAT_ALLOWED_EXT_MIME = new Map([
  // Images
  ["jpg", "image/jpeg"],
  ["jpeg", "image/jpeg"],
  ["png", "image/png"],
  ["webp", "image/webp"],
  ["gif", "image/gif"],
  // Audio / Voice
  ["mp3", "audio/mpeg"],
  ["m4a", "audio/mp4"],
  ["wav", "audio/wav"],
  ["aac", "audio/aac"],
  ["ogg", "audio/ogg"],
  ["webm", "audio/webm"],
  // Documents
  ["pdf", "application/pdf"],
  ["doc", "application/msword"],
  [
    "docx",
    "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
  ],
  ["ppt", "application/vnd.ms-powerpoint"],
  [
    "pptx",
    "application/vnd.openxmlformats-officedocument.presentationml.presentation",
  ],
  ["xls", "application/vnd.ms-excel"],
  [
    "xlsx",
    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
  ],
  ["txt", "text/plain; charset=utf-8"],
  ["zip", "application/zip"],
]);

const INLINE_EXTS = new Set([
  "jpg",
  "jpeg",
  "png",
  "webp",
  "gif",
  "mp3",
  "m4a",
  "wav",
  "aac",
  "ogg",
  "webm",
  "pdf",
]);

const BLOCKED_EXTS = new Set([
  "html",
  "htm",
  "svg",
  "js",
  "mjs",
  "cjs",
  "exe",
  "msi",
  "bat",
  "cmd",
  "ps1",
  "sh",
  "apk",
  "dll",
  "php",
]);

const CHAT_FOLDER_RE = /^(dm|groups\/[a-zA-Z0-9_-]{1,80})$/;

function corsHeaders() {
  return {
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "GET, POST, PUT, OPTIONS",
    "Access-Control-Allow-Headers": "Authorization, Content-Type, X-Filename",
    "Access-Control-Max-Age": "86400",
  };
}

function jsonResponse(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders(),
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
    },
  });
}

function logEvent(level, event, details = {}) {
  const entry = JSON.stringify({
    level,
    event,
    ts: new Date().toISOString(),
    ...details,
  });
  if (level === "error") {
    console.error(entry);
  } else {
    console.log(entry);
  }
}

function extractExtension(fileName) {
  const dot = fileName.lastIndexOf(".");
  if (dot <= 0 || dot === fileName.length - 1) return "";
  return fileName.slice(dot + 1).toLowerCase();
}

function sanitizeFileName(rawName) {
  const base = rawName
    .trim()
    .split(/[\\/]/)
    .pop() || "file";
  const cleaned = base
    .replace(/[^a-zA-Z0-9._-]/g, "_")
    .replace(/_+/g, "_")
    .replace(/^\.+/, "");
  return cleaned.slice(0, 100) || "file";
}

function mimeToExt(rawMime) {
  const mime = (rawMime || "").split(";")[0].trim().toLowerCase();
  const reverse = {
    "image/jpeg": "jpg",
    "image/jpg": "jpg",
    "image/png": "png",
    "image/webp": "webp",
    "image/gif": "gif",
    "audio/mpeg": "mp3",
    "audio/mp4": "m4a",
    "audio/x-m4a": "m4a",
    "audio/wav": "wav",
    "audio/x-wav": "wav",
    "audio/aac": "aac",
    "audio/ogg": "ogg",
    "audio/webm": "webm",
    "application/pdf": "pdf",
    "text/plain": "txt",
    "application/zip": "zip",
  };
  return reverse[mime] || "";
}

async function verifySupabaseUser(authHeader, env) {
  if (!authHeader || !authHeader.startsWith("Bearer ")) {
    return { ok: false, status: 401, error: "Missing Bearer Authorization header" };
  }
  const jwt = authHeader.slice("Bearer ".length).trim();
  if (!jwt) {
    return { ok: false, status: 401, error: "Empty Bearer token" };
  }

  let res;
  try {
    res = await fetch(`${env.SUPABASE_URL}/auth/v1/user`, {
      method: "GET",
      headers: {
        apikey: env.SUPABASE_PUBLISHABLE_KEY,
        Authorization: `Bearer ${jwt}`,
      },
      signal: AbortSignal.timeout(8000),
    });
  } catch (err) {
    logEvent("error", "auth_upstream_error", { message: String(err) });
    return { ok: false, status: 503, error: "Auth verification unavailable" };
  }

  if (!res.ok) {
    return { ok: false, status: 401, error: "Invalid or expired session" };
  }

  let data;
  try {
    data = await res.json();
  } catch {
    return { ok: false, status: 401, error: "Invalid auth response" };
  }

  if (!data || typeof data.id !== "string" || !data.id.trim()) {
    return { ok: false, status: 401, error: "User id missing from session" };
  }

  return { ok: true, userId: data.id.trim() };
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: corsHeaders() });
    }

    if (request.method === "GET" && url.pathname === "/health") {
      return jsonResponse({ ok: true, service: "ngenou-media-upload" });
    }

    if (
      (request.method !== "PUT" && request.method !== "POST") ||
      url.pathname !== "/upload"
    ) {
      return jsonResponse({ error: "Not found" }, 404);
    }

    const auth = await verifySupabaseUser(
      request.headers.get("Authorization"),
      env,
    );
    if (!auth.ok) {
      logEvent("info", "upload_rejected_auth", { status: auth.status });
      return jsonResponse({ error: auth.error }, auth.status);
    }

    const scope = (url.searchParams.get("scope") || "").trim().toLowerCase();
    if (scope !== "posts" && scope !== "chat") {
      return jsonResponse(
        { error: "Invalid scope. Expected 'posts' or 'chat'." },
        400,
      );
    }

    const rawFileName =
      url.searchParams.get("filename") ||
      request.headers.get("X-Filename") ||
      "";
    const sanitizedName = sanitizeFileName(rawFileName);
    const reqMime = request.headers.get("Content-Type") || "";

    let ext = extractExtension(sanitizedName);
    if (BLOCKED_EXTS.has(ext)) {
      return jsonResponse({ error: `File type '.${ext}' is not allowed.` }, 415);
    }
    if (!ext) {
      ext = mimeToExt(reqMime);
    }

    const maxBytes = scope === "posts" ? POST_MAX_BYTES : CHAT_MAX_BYTES;
    const allowedMap =
      scope === "posts" ? POST_ALLOWED_EXT_MIME : CHAT_ALLOWED_EXT_MIME;

    const canonicalContentType = allowedMap.get(ext);
    if (!canonicalContentType) {
      return jsonResponse(
        { error: `Unsupported file type '${ext || reqMime}' for scope '${scope}'.` },
        415,
      );
    }

    const contentLengthHeader = request.headers.get("Content-Length");
    if (contentLengthHeader) {
      const declared = Number.parseInt(contentLengthHeader, 10);
      if (Number.isFinite(declared) && declared > maxBytes) {
        return jsonResponse(
          { error: `File exceeds maximum allowed size (${maxBytes} bytes).` },
          413,
        );
      }
    }

    let folder = "dm";
    if (scope === "chat") {
      const requestedFolder = (url.searchParams.get("folder") || "dm")
        .trim()
        .replace(/^\/+|\/+$/g, "");
      if (requestedFolder.includes("..") || !CHAT_FOLDER_RE.test(requestedFolder)) {
        return jsonResponse({ error: "Invalid chat folder." }, 400);
      }
      folder = requestedFolder;
    }

    let buf;
    try {
      buf = await request.arrayBuffer();
    } catch (err) {
      logEvent("error", "upload_read_body_failed", { message: String(err) });
      return jsonResponse({ error: "Failed to read request body." }, 400);
    }

    if (!buf || buf.byteLength === 0) {
      return jsonResponse({ error: "Empty file body." }, 400);
    }
    if (buf.byteLength > maxBytes) {
      return jsonResponse(
        { error: `File exceeds maximum allowed size (${maxBytes} bytes).` },
        413,
      );
    }

    const now = Date.now();
    const shortId = crypto.randomUUID().replace(/-/g, "").slice(0, 12);
    const key =
      scope === "posts"
        ? `posts/${auth.userId}/${now}_${shortId}.${ext}`
        : `chat/${folder}/${auth.userId}/${now}_${shortId}_${sanitizedName.includes(".") ? sanitizedName : `${sanitizedName}.${ext}`}`;

    const disposition = INLINE_EXTS.has(ext)
      ? `inline; filename="${sanitizedName}"`
      : `attachment; filename="${sanitizedName}"`;

    try {
      await env.MEDIA_BUCKET.put(key, buf, {
        httpMetadata: {
          contentType: canonicalContentType,
          cacheControl: "public, max-age=31536000, immutable",
          contentDisposition: disposition,
        },
        customMetadata: {
          uploadedBy: auth.userId,
          scope,
        },
      });
    } catch (err) {
      logEvent("error", "r2_put_failed", {
        scope,
        key,
        message: String(err),
      });
      return jsonResponse({ error: "Storage upload failed." }, 502);
    }

    const baseUrl = (env.PUBLIC_MEDIA_BASE_URL || "https://media.ngenou.top").replace(
      /\/+$/,
      "",
    );
    const publicUrl = `${baseUrl}/${key}`;

    logEvent("info", "upload_succeeded", {
      scope,
      userId: auth.userId,
      size: buf.byteLength,
      contentType: canonicalContentType,
      key,
    });

    return jsonResponse(
      {
        url: publicUrl,
        key,
        size: buf.byteLength,
        contentType: canonicalContentType,
      },
      201,
    );
  },
};
