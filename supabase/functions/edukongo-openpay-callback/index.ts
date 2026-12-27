// EduKongo OpenPay callback. Supabase: verify_jwt = false.
// Acknowledge quickly (HTTP 200); validate and process asynchronously.
// Never activate a subscription unless the signature and payment are verified.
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

async function processCallback(raw: string, headers: Headers) {
  const secret = Deno.env.get("OPENPAY_CALLBACK_SECRET");
  const apiKey = Deno.env.get("OPENPAY_API_KEY");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!apiKey || !supabaseUrl || !service) {
    console.error("[EduKongo callback] Configuration serveur incomplète");
    return;
  }

  // OpenPay rend la signature optionnelle. Si elle est présente, elle doit être valide.
  // Sans signature, la référence sera tout de même vérifiée directement auprès d'OpenPay
  // avant toute mise à jour de paiement ou d'abonnement.
  const timestamp = headers.get("X-OpenPay-Timestamp") ?? "";
  const signature = headers.get("X-OpenPay-Signature") ?? "";
  if (Boolean(timestamp) !== Boolean(signature)) {
    console.warn("[EduKongo callback] En-têtes de signature incomplets");
    return;
  }
  if (timestamp && signature) {
    if (!secret) {
      console.warn("[EduKongo callback] Signature reçue mais secret non configuré");
      return;
    }
    const seconds = Number(timestamp);
    if (!/^\d+$/.test(timestamp) || !Number.isFinite(seconds) ||
        Math.abs(Date.now() / 1000 - seconds) > 300) {
      console.warn("[EduKongo callback] Horodatage invalide");
      return;
    }
    const expected = "sha256=" + await hmac(secret, timestamp + "." + raw);
    if (!constantTimeEqual(signature, expected)) {
      console.warn("[EduKongo callback] Signature invalide");
      return;
    }
  } else {
    console.info("[EduKongo callback] Sans signature : validation serveur OpenPay obligatoire");
  }

  const payload = JSON.parse(raw);
  if (!payload || payload.type !== "payment" || typeof payload.reference !== "string") {
    console.info("[EduKongo callback] Notification non-paiement ignorée");
    return;
  }

  // Verify transaction server-to-server before updating the subscription.
  const verify = await fetch("https://api.openpay-cg.com/v1/transaction/status/" +
    encodeURIComponent(payload.reference), {
      headers: { "XO-API-KEY": apiKey, "Accept": "application/json" }
    });
  const verified = await verify.json().catch(() => null);
  // OpenPay's dashboard connectivity test may send a synthetic reference.
  // A 404 means there is no real transaction to process: acknowledge/ignore it,
  // never activate a subscription from a test or unknown reference.
  if (verify.status === 404) {
    console.info("[EduKongo callback] Référence inconnue (test de connexion ou transaction introuvable) : aucun abonnement modifié");
    return;
  }
  if (!verify.ok || !verified || verified.reference !== payload.reference) {
    console.error("[EduKongo callback] Vérification OpenPay échouée", {
      httpStatus: verify.status,
      responseReceived: !!verified
    });
    return;
  }
  const amount = Number(verified.amount);
  // XAF subscription amounts are integers: never round a fractional amount into a valid payment.
  if (!Number.isSafeInteger(amount) || amount <= 0) {
    console.error("[EduKongo callback] Montant invalide");
    return;
  }
  const rpc = await fetch(supabaseUrl + "/rest/v1/rpc/edukongo_payment_apply_callback", {
    method: "POST",
    headers: { apikey: service, Authorization: "Bearer " + service, "Content-Type": "application/json" },
    body: JSON.stringify({
      p_reference: payload.reference,
      p_status: String(verified.status ?? "").toLowerCase(),
      p_amount: amount,
      p_provider: String(verified.provider ?? "").toUpperCase(),
      p_payload: { type: payload.type, reference: payload.reference, verified_status: verified.status }
    })
  });
  if (!rpc.ok) console.error("[EduKongo callback] RPC Supabase refusée", {
    httpStatus: rpc.status, detail: (await rpc.text()).slice(0, 400)
  });
  else console.info("[EduKongo callback] Paiement vérifié et transmis à Supabase");
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "Méthode non autorisée" }, 405);
  const raw = await req.text();
  const headers = new Headers(req.headers);
  try {
    // EdgeRuntime.waitUntil keeps the background work alive after the HTTP acknowledgement.
    EdgeRuntime.waitUntil(processCallback(raw, headers).catch((error) => {
      console.error("[EduKongo callback] Erreur traitement différé", {
        message: error instanceof Error ? error.message : String(error)
      });
    }));
  } catch (error) {
    console.error("[EduKongo callback] Impossible de lancer le traitement différé", {
      message: error instanceof Error ? error.message : String(error)
    });
  }
  return json({ success: true, received: true }, 200);
});
