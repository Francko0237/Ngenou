import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
  token_uri?: string;
}

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const FCM_SERVICE_ACCOUNT_RAW = Deno.env.get("FCM_SERVICE_ACCOUNT") ?? "";

let cachedAccessToken: { token: string; expiresAt: number; projectId: string } | null = null;

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes = typeof input === "string" ? new TextEncoder().encode(input) : input;
  let binary = "";
  for (let i = 0; i < bytes.length; i++) binary += String.fromCharCode(bytes[i]);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const cleaned = pem
    .replace(/-----BEGIN PRIVATE KEY-----/g, "")
    .replace(/-----END PRIVATE KEY-----/g, "")
    .replace(/\s+/g, "");
  const binary = atob(cleaned);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes.buffer;
}

async function getFcmAccessToken(): Promise<{ token: string; projectId: string }> {
  if (!FCM_SERVICE_ACCOUNT_RAW) {
    throw new Error("Missing FCM_SERVICE_ACCOUNT secret");
  }
  const sa = JSON.parse(FCM_SERVICE_ACCOUNT_RAW) as ServiceAccount;
  const nowSec = Math.floor(Date.now() / 1000);
  if (cachedAccessToken && cachedAccessToken.expiresAt > nowSec + 60) {
    return { token: cachedAccessToken.token, projectId: cachedAccessToken.projectId };
  }

  const header = base64UrlEncode(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claimSet = base64UrlEncode(
    JSON.stringify({
      iss: sa.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: sa.token_uri || "https://oauth2.googleapis.com/token",
      exp: nowSec + 3600,
      iat: nowSec,
    }),
  );
  const unsignedJwt = `${header}.${claimSet}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToArrayBuffer(sa.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsignedJwt),
  );
  const assertion = `${unsignedJwt}.${base64UrlEncode(new Uint8Array(signature))}`;

  const res = await fetch(sa.token_uri || "https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!res.ok) {
    throw new Error(`OAuth token error: ${res.status} ${await res.text()}`);
  }
  const json = await res.json();
  cachedAccessToken = {
    token: json.access_token,
    expiresAt: nowSec + (json.expires_in ?? 3500),
    projectId: sa.project_id,
  };
  return { token: cachedAccessToken.token, projectId: cachedAccessToken.projectId };
}

function previewMessage(row: Record<string, unknown>): string {
  const type = String(row.message_type ?? "text");
  const body = String(row.body ?? "").trim();
  switch (type) {
    case "image":
      return body && body !== "📷 Image" ? `📷 ${body}` : "📷 Image";
    case "voice":
      return "🎤 Message vocal";
    case "audio":
      return `🎵 ${row.media_name ?? "Audio"}`;
    case "document":
      return `📄 ${row.media_name ?? "Document"}`;
    default:
      return body || "Nouveau message";
  }
}

function channelForType(type: string): string {
  switch (type) {
    case "direct_message":
    case "group_message":
      return "ngenou_notif_message_v1";
    case "post_reaction":
      return "ngenou_notif_reaction_v1";
    case "post_comment":
      return "ngenou_notif_comment_v1";
    case "friend_request":
    case "friend_accepted":
      return "ngenou_notif_friend_v1";
    case "app_update":
    case "new_release":
      return "ngenou_updates_v2";
    default:
      return "ngenou_notif_default_v1";
  }
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") {
    return new Response("Method Not Allowed", { status: 405 });
  }
  if (!FCM_SERVICE_ACCOUNT_RAW) {
    return new Response(
      JSON.stringify({ ok: false, error: "FCM_SERVICE_ACCOUNT not configured" }),
      { status: 503, headers: { "Content-Type": "application/json" } },
    );
  }

  try {
    const body = await req.json();
    const table = String(body?.table ?? "");
    const supabase = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY);

    let recipientIds: string[] = [];
    let title = "Ngenou";
    let text = "";
    let notifType = "social";
    let kind = "social";
    let isCall = false;
    let extraData: Record<string, string> = {};

    const twoMinutesAgo = new Date(Date.now() - 2 * 60 * 1000).toISOString();

    if (table === "direct_messages" && body?.id) {
      const { data: msg } = await supabase
        .from("direct_messages")
        .select("id, sender_id, recipient_id, body, message_type, media_name, is_deleted, created_at")
        .eq("id", body.id)
        .gte("created_at", twoMinutesAgo)
        .maybeSingle();
      if (!msg || msg.is_deleted) return new Response(JSON.stringify({ ok: true, skipped: true }));

      const { data: sender } = await supabase
        .from("public_profiles")
        .select("username")
        .eq("id", msg.sender_id)
        .maybeSingle();

      recipientIds = [msg.recipient_id];
      title = sender?.username || "Ngenou";
      text = previewMessage(msg);
      notifType = "direct_message";
      kind = "dm";
      extraData = { sender_id: msg.sender_id };
    } else if (table === "group_messages" && body?.id) {
      const { data: msg } = await supabase
        .from("group_messages")
        .select("id, group_id, sender_id, body, message_type, media_name, is_deleted, created_at")
        .eq("id", body.id)
        .gte("created_at", twoMinutesAgo)
        .maybeSingle();
      if (!msg || msg.is_deleted) return new Response(JSON.stringify({ ok: true, skipped: true }));

      const [{ data: group }, { data: sender }, { data: members }] = await Promise.all([
        supabase.from("groups").select("name").eq("id", msg.group_id).maybeSingle(),
        supabase.from("public_profiles").select("username").eq("id", msg.sender_id).maybeSingle(),
        supabase
          .from("group_members")
          .select("user_id")
          .eq("group_id", msg.group_id)
          .in("status", ["active", "muted"]),
      ]);

      recipientIds = (members ?? [])
        .map((m) => String(m.user_id))
        .filter((uid) => uid && uid !== msg.sender_id);
      title = group?.name || "Groupe";
      text = `${sender?.username || "Ngenou"} : ${previewMessage(msg)}`;
      notifType = "group_message";
      kind = "group";
      extraData = { group_id: msg.group_id };
    } else if (table === "notifications" && body?.id) {
      const { data: n } = await supabase
        .from("notifications")
        .select("id, user_id, actor_id, type, title, body, target_id, is_read, created_at")
        .eq("id", body.id)
        .gte("created_at", twoMinutesAgo)
        .maybeSingle();
      if (!n || n.is_read || n.type === "direct_message" || n.type === "call_invite") {
        return new Response(JSON.stringify({ ok: true, skipped: true }));
      }
      recipientIds = [n.user_id];
      title = n.title || "Ngenou";
      text = n.body || "";
      notifType = n.type;
      kind = n.type === "app_update" || n.type === "new_release" ? "app_update" : "social";
      extraData = {
        type: n.type,
        ...(n.target_id ? { target_id: String(n.target_id) } : {}),
        ...(n.actor_id ? { actor_id: String(n.actor_id) } : {}),
      };
    } else if (table === "call_participants" && body?.room_id && body?.user_id) {
      const { data: cp } = await supabase
        .from("call_participants")
        .select("room_id, user_id, invited_by, status, created_at")
        .eq("room_id", body.room_id)
        .eq("user_id", body.user_id)
        .eq("status", "ringing")
        .maybeSingle();
      if (!cp || !cp.invited_by) return new Response(JSON.stringify({ ok: true, skipped: true }));

      const [{ data: room }, { data: caller }] = await Promise.all([
        supabase.from("call_rooms").select("id, kind, call_type, title, status").eq("id", cp.room_id).maybeSingle(),
        supabase.from("public_profiles").select("username").eq("id", cp.invited_by).maybeSingle(),
      ]);
      if (!room || room.status === "ended") {
        return new Response(JSON.stringify({ ok: true, skipped: true }));
      }
      const callerName = caller?.username || "Ngenou";
      recipientIds = [cp.user_id];
      title = room.kind === "group" && room.title ? room.title : callerName;
      text = room.call_type === "video"
        ? `${callerName} vous appelle en vidéo…`
        : `${callerName} vous appelle en audio…`;
      notifType = "call_invite";
      kind = "call";
      isCall = true;
      extraData = {
        room_id: room.id,
        call_type: room.call_type,
        caller_name: callerName,
      };
    } else {
      return new Response(JSON.stringify({ ok: true, skipped: true }));
    }

    if (recipientIds.length === 0) {
      return new Response(JSON.stringify({ ok: true, sent: 0 }));
    }

    const { data: tokensRows } = await supabase
      .from("device_tokens")
      .select("token, user_id")
      .in("user_id", recipientIds);
    const tokens = (tokensRows ?? []).map((r) => String(r.token)).filter(Boolean);
    if (tokens.length === 0) {
      return new Response(JSON.stringify({ ok: true, sent: 0, reason: "no_tokens" }));
    }

    const { token: accessToken, projectId } = await getFcmAccessToken();
    const channelId = channelForType(notifType);
    let sent = 0;
    const staleTokens: string[] = [];

    for (const fcmToken of tokens) {
      const message = isCall
        ? {
            token: fcmToken,
            data: {
              __kind: kind,
              type: notifType,
              title,
              body: text,
              ...extraData,
            },
            android: {
              priority: "HIGH",
              ttl: "25s",
            },
          }
        : {
            token: fcmToken,
            notification: {
              title,
              body: text,
            },
            data: {
              __kind: kind,
              type: notifType,
              title,
              body: text,
              ...extraData,
            },
            android: {
              priority: "HIGH",
              notification: {
                channel_id: channelId,
                sound: "default",
              },
            },
          };

      const fcmRes = await fetch(
        `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
        {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            Authorization: `Bearer ${accessToken}`,
          },
          body: JSON.stringify({ message }),
        },
      );
      if (fcmRes.ok) {
        sent++;
      } else {
        const errText = await fcmRes.text();
        if (fcmRes.status === 404 || errText.includes("UNREGISTERED")) {
          staleTokens.push(fcmToken);
        }
      }
    }

    if (staleTokens.length > 0) {
      await supabase.from("device_tokens").delete().in("token", staleTokens);
    }

    return new Response(JSON.stringify({ ok: true, sent, pruned: staleTokens.length }), {
      headers: { "Content-Type": "application/json" },
    });
  } catch (err) {
    return new Response(JSON.stringify({ ok: false, error: String(err) }), {
      status: 500,
      headers: { "Content-Type": "application/json" },
    });
  }
});
