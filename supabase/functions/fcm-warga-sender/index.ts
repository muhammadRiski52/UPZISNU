// Sends only public announcements queued from public.notifikasi to Warga devices.
// Required Edge Function secrets:
//   SUPABASE_URL (provided by Supabase runtime)
//   SUPABASE_SERVICE_ROLE_KEY (provided by Supabase runtime; never put in Flutter)
//   FCM_SERVICE_ACCOUNT_JSON (Firebase service-account JSON, stored only as a Supabase secret)
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-fcm-sender-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

async function accessToken(account: Record<string, unknown>): Promise<string> {
  const email = String(account.client_email ?? "");
  const privateKeyPem = String(account.private_key ?? "");
  const projectId = String(account.project_id ?? "");
  if (!email || !privateKeyPem || !projectId) {
    throw new Error("Firebase service account is missing required fields");
  }
  const now = Math.floor(Date.now() / 1000);
  const b64url = (bytes: Uint8Array) =>
    btoa(String.fromCharCode(...bytes)).replace(/=/g, "").replace(/\+/g, "-").replace(/\//g, "_");
  const enc = new TextEncoder();
  const header = b64url(enc.encode(JSON.stringify({ alg: "RS256", typ: "JWT" })));
  const claims = b64url(enc.encode(JSON.stringify({
    iss: email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  })));
  const unsigned = `${header}.${claims}`;
  const pem = privateKeyPem.replace(/-----BEGIN PRIVATE KEY-----|-----END PRIVATE KEY-----|\s/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const signature = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, enc.encode(unsigned)));
  const assertion = `${unsigned}.${b64url(signature)}`;
  const response = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  const result = await response.json();
  if (!response.ok || typeof result.access_token !== "string") {
    throw new Error(`Google OAuth token request failed (${response.status})`);
  }
  return result.access_token;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  // This secret is for the database webhook/cron caller, not a user JWT.
  const senderSecret = Deno.env.get("FCM_SENDER_SECRET");
  if (!senderSecret || req.headers.get("x-fcm-sender-secret") !== senderSecret) {
    return json({ error: "Unauthorized" }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRole = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const serviceAccountJson = Deno.env.get("FCM_SERVICE_ACCOUNT_JSON");
  if (!supabaseUrl || !serviceRole || !serviceAccountJson) {
    return json({ error: "Backend secrets are not configured" }, 500);
  }

  let account: Record<string, unknown>;
  try {
    account = JSON.parse(serviceAccountJson);
  } catch {
    return json({ error: "FCM_SERVICE_ACCOUNT_JSON is not valid JSON" }, 500);
  }

  try {
    const projectId = String(account.project_id ?? "");
    const access = await accessToken(account);
    const admin = createClient(supabaseUrl, serviceRole, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    // Fetch queue IDs first, then join notification rows by ID. This avoids
    // relying on ambiguous PostgREST relationship metadata for the FK.
    const { data: rows, error: fetchError } = await admin
      .from("fcm_warga_outbox")
      .select("id, notifikasi_id, attempts")
      .is("sent_at", null)
      .order("id", { ascending: true })
      .limit(20);
    if (fetchError) throw fetchError;
    if (!rows?.length) return json({ processed: 0, sent: 0, failed: 0 });

    const notificationIds = rows.map((row) => row.notifikasi_id);
    const { data: notifications, error: notificationError } = await admin
      .from("notifikasi")
      .select("id, pesan")
      .in("id", notificationIds);
    if (notificationError) throw notificationError;
    const messageById = new Map((notifications ?? []).map((n) => [String(n.id), n.pesan]));

    const { data: devices, error: deviceError } = await admin
      .from("warga_fcm_device_tokens")
      .select("id, token");
    if (deviceError) throw deviceError;

    let sent = 0;
    let failed = 0;
    for (const row of rows) {
      const message = messageById.get(String(row.notifikasi_id));
      if (typeof message !== "string" || !message.trim()) {
        await admin.from("fcm_warga_outbox").update({
          attempts: Number(row.attempts) + 1,
          last_error: "Public notification message missing",
        }).eq("id", row.id);
        failed++;
        continue;
      }

      let itemSuccess = true;
      const deadDeviceIds: string[] = [];
      for (const device of devices ?? []) {
        const response = await fetch(
          `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(projectId)}/messages:send`,
          {
            method: "POST",
            headers: { Authorization: `Bearer ${access}`, "Content-Type": "application/json" },
            body: JSON.stringify({ message: {
              token: device.token,
              notification: { title: "Informasi UPZISNU", body: message.trim().slice(0, 500) },
              data: { type: "public_announcement", notification_id: String(row.notifikasi_id) },
              android: { priority: "normal", notification: { channel_id: "default" } },
            } }),
          },
        );
        if (response.ok) continue;
        const errorBody = await response.text();
        if (response.status === 404 || errorBody.includes("UNREGISTERED")) {
          deadDeviceIds.push(String(device.id));
          continue;
        }
        itemSuccess = false;
        console.error(`FCM send failed for queue ${row.id}: HTTP ${response.status}`);
      }

      if (deadDeviceIds.length) {
        await admin.from("warga_fcm_device_tokens").delete().in("id", deadDeviceIds);
      }
      const update = itemSuccess
        ? { sent_at: new Date().toISOString(), attempts: Number(row.attempts) + 1, last_error: null }
        : { attempts: Number(row.attempts) + 1, last_error: "One or more FCM sends failed; retry scheduled" };
      const { error: updateError } = await admin.from("fcm_warga_outbox").update(update).eq("id", row.id);
      if (updateError) throw updateError;
      if (itemSuccess) sent++;
      else failed++;
    }
    return json({ processed: rows.length, sent, failed });
  } catch (error) {
    console.error("FCM sender batch failed:", error instanceof Error ? error.message : "unknown error");
    return json({ error: "Sender failed; check Edge Function logs" }, 500);
  }
});
