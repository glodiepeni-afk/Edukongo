// EduKongo OpenPay callback. Supabase: verify_jwt = false.
// Return 200 only after the notification is safely handled/ignored.
// Transient provider or database failures return 503 so OpenPay can retry.
import { isValidTimestamp, parseXafAmount, isVerifiedPayment } from "./validation.ts";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

function hex(bytes: Uint8Array) {
  return [...bytes].map((b) => b.toString(16).padStart(2, "0")).join("");
}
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

async function processCallback(raw: string, headers: Headers): Promise<Response> {
  const secret = Deno.env.get("OPENPAY_CALLBACK_SECRET");
  const apiKey = Deno.env.get("OPENPAY_API_KEY");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!apiKey || !supabaseUrl || !service) {
    console.error("[EduKongo callback] Configuration serveur incomplète");
    return json({ error: "Configuration serveur incomplète" }, 503);
  }

  // La signature OpenPay est optionnelle, mais toute signature fournie est vérifiée.
  const timestamp = headers.get("X-OpenPay-Timestamp") ?? "";
  const signature = headers.get("X-OpenPay-Signature") ?? "";
  if (Boolean(timestamp) !== Boolean(signature)) {
    return json({ error: "En-têtes de signature incomplets" }, 401);
  }
  if (timestamp && signature) {
    if (!secret || !isValidTimestamp(timestamp)) {
      return json({ error: "Signature ou horodatage invalide" }, 401);
    }
    const expected = "sha256=" + await hmac(secret, timestamp + "." + raw);
    if (!constantTimeEqual(signature, expected)) {
      return json({ error: "Signature invalide" }, 401);
    }
  }

  let payload: Record<string, unknown>;
  try {
    const parsed = JSON.parse(raw);
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return json({ error: "Notification invalide" }, 400);
    }
    payload = parsed as Record<string, unknown>;
  } catch {
    return json({ error: "JSON invalide" }, 400);
  }

  if (payload.type !== "payment") {
    // Événement connu mais hors périmètre de la fonction d'abonnement.
    return json({ success: true, ignored: true }, 200);
  }
  if (typeof payload.reference !== "string" || payload.reference.trim() === "") {
    return json({ error: "Référence de paiement manquante" }, 400);
  }

  let verify: Response;
  let verified: unknown;
  try {
    verify = await fetch(
      "https://api.openpay-cg.com/v1/transaction/status/" + encodeURIComponent(payload.reference),
      {
        headers: { "XO-API-KEY": apiKey, "Accept": "application/json" },
        signal: AbortSignal.timeout(5500),
      },
    );
    verified = await verify.json().catch(() => null);
  } catch (error) {
    console.error("[EduKongo callback] Vérification OpenPay indisponible", {
      message: error instanceof Error ? error.message : String(error),
    });
    return json({ error: "Vérification OpenPay temporairement indisponible" }, 503);
  }

  if (verify.status === 404) {
    // Ne pas acquitter une référence non trouvée : elle peut être temporairement
    // indisponible côté prestataire. Le HTTP 503 permet une nouvelle tentative.
    console.warn("[EduKongo callback] Référence absente de l'API de statut OpenPay");
    return json({ error: "Référence OpenPay introuvable pour le moment" }, 503);
  }
  if (!verify.ok) {
    console.error("[EduKongo callback] API OpenPay a refusé la vérification", { status: verify.status });
    return json({ error: "Vérification OpenPay échouée" }, 503);
  }
  if (!isVerifiedPayment(verified) || verified.reference !== payload.reference) {
    console.error("[EduKongo callback] Réponse OpenPay non conforme");
    return json({ error: "Réponse OpenPay non conforme" }, 502);
  }

  const amount = parseXafAmount(verified.amount);
  if (amount === null) return json({ error: "Montant XAF invalide" }, 502);

  try {
    const rpc = await fetch(supabaseUrl + "/rest/v1/rpc/edukongo_payment_apply_callback", {
      method: "POST",
      headers: {
        apikey: service,
        Authorization: "Bearer " + service,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        p_reference: payload.reference,
        p_status: verified.status.toLowerCase(),
        p_amount: amount,
        p_provider: verified.provider.toUpperCase(),
        p_payload: {
          type: "payment",
          reference: payload.reference,
          verified_status: verified.status,
          currency: verified.currency,
        },
      }),
      signal: AbortSignal.timeout(2500),
    });
    if (!rpc.ok) {
      console.error("[EduKongo callback] RPC Supabase refusée", {
        httpStatus: rpc.status,
        detail: (await rpc.text()).slice(0, 400),
      });
      return json({ error: "Enregistrement du paiement temporairement impossible" }, 503);
    }
    return json({ success: true, received: true }, 200);
  } catch (error) {
    console.error("[EduKongo callback] Échec temporaire de l'enregistrement Supabase", {
      message: error instanceof Error ? error.message : String(error),
    });
    return json({ error: "Enregistrement du paiement temporairement impossible" }, 503);
  }
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "Méthode non autorisée" }, 405);
  const raw = await req.text();
  try {
    return await processCallback(raw, req.headers);
  } catch (error) {
    console.error("[EduKongo callback] Erreur inattendue", {
      message: error instanceof Error ? error.message : String(error),
    });
    return json({ error: "Erreur temporaire de traitement" }, 503);
  }
});
