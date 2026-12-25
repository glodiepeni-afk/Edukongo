// EduKongo OpenPay callback. Deploy with verify_jwt = false.
// Diagnostic logs deliberately exclude secrets, signatures and payment payload contents.
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

function hex(bytes: Uint8Array) { return [...bytes].map((b) => b.toString(16).padStart(2, "0")).join(""); }
function constantTimeEqual(a: string, b: string) {
  if (a.length !== b.length) return false;
  let out = 0;
  for (let i = 0; i < a.length; i++) out |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return out === 0;
}
async function hmac(secret: string, value: string) {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return hex(new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(value))));
}

Deno.serve(async (req) => {
  let phase = "request";
  try {
    if (req.method !== "POST") return json({ error: "Méthode non autorisée" }, 405);

    phase = "configuration";
    const secret = Deno.env.get("OPENPAY_CALLBACK_SECRET");
    const apiKey = Deno.env.get("OPENPAY_API_KEY");
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!secret || !apiKey || !supabaseUrl || !service) {
      console.error("[EduKongo callback] Configuration serveur incomplète", {
        hasCallbackSecret: Boolean(secret), hasOpenPayApiKey: Boolean(apiKey),
        hasSupabaseUrl: Boolean(supabaseUrl), hasServiceRoleKey: Boolean(service)
      });
      return json({ error: "Configuration serveur incomplète" }, 500);
    }

    phase = "signature";
    const raw = await req.text();
    const timestamp = req.headers.get("X-OpenPay-Timestamp") ?? "";
    const signature = req.headers.get("X-OpenPay-Signature") ?? "";
    const seconds = Number(timestamp);
    if (!/^\d+$/.test(timestamp) || !Number.isFinite(seconds) ||
        Math.abs(Date.now() / 1000 - seconds) > 300) {
      console.warn("[EduKongo callback] Horodatage absent ou invalide");
      return json({ error: "Horodatage invalide" }, 401);
    }
    const expected = "sha256=" + await hmac(secret, timestamp + "." + raw);
    if (!constantTimeEqual(signature, expected)) {
      console.warn("[EduKongo callback] Signature invalide");
      return json({ error: "Signature invalide" }, 401);
    }

    phase = "payload";
    const payload = JSON.parse(raw);
    if (!payload || typeof payload !== "object" || Array.isArray(payload)) {
      console.warn("[EduKongo callback] Format JSON inattendu");
      return json({ error: "Format de notification invalide" }, 400);
    }
    if (payload.type !== "payment" || typeof payload.reference !== "string") {
      console.info("[EduKongo callback] Notification ignorée : type ou référence non reconnu");
      return json({ success: true, ignored: true });
    }

    phase = "openpay_verification";
    const verify = await fetch("https://api.openpay-cg.com/v1/transaction/status/" +
      encodeURIComponent(payload.reference), {
        headers: { "XO-API-KEY": apiKey, "Accept": "application/json" }
      });
    const verified = await verify.json().catch(() => null);
    if (!verify.ok || !verified || verified.reference !== payload.reference) {
      console.error("[EduKongo callback] Vérification OpenPay refusée", {
        httpStatus: verify.status, responseReceived: Boolean(verified)
      });
      return json({ error: "Impossible de vérifier la transaction auprès d’OpenPay" }, 502);
    }

    phase = "database_update";
    const status = String(verified.status ?? "").toLowerCase();
    const amount = Math.round(Number(verified.amount));
    const provider = String(verified.provider ?? "").toUpperCase();
    if (!Number.isFinite(amount) || amount <= 0) {
      console.error("[EduKongo callback] Montant de transaction invalide");
      return json({ error: "Montant de transaction invalide" }, 422);
    }
    const rpc = await fetch(supabaseUrl + "/rest/v1/rpc/edukongo_payment_apply_callback", {
      method: "POST",
      headers: { apikey: service, Authorization: "Bearer " + service, "Content-Type": "application/json" },
      body: JSON.stringify({
        p_reference: payload.reference, p_status: status, p_amount: amount,
        p_provider: provider, p_payload: { type: payload.type, reference: payload.reference, verified_status: status }
      })
    });
    if (!rpc.ok) {
      const detail = await rpc.text();
      console.error("[EduKongo callback] Échec de la mise à jour Supabase", {
        httpStatus: rpc.status, detail: detail.slice(0, 500)
      });
      return json({ error: "Mise à jour du paiement impossible" }, 500);
    }

    console.info("[EduKongo callback] Notification traitée", { status, provider });
    return json({ success: true });
  } catch (error) {
    console.error("[EduKongo callback] Exception", {
      phase,
      message: error instanceof Error ? error.message : String(error),
      stack: error instanceof Error ? error.stack : undefined
    });
    return json({ error: "Erreur interne du callback", phase }, 500);
  }
});
