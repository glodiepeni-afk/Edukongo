// EduKongo OpenPay callback. Deploy with verify_jwt = false; HMAC is verified here.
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
  if (req.method !== "POST") return json({ error: "Méthode non autorisée" }, 405);
  try {
    const secret = Deno.env.get("OPENPAY_CALLBACK_SECRET");
    const apiKey = Deno.env.get("OPENPAY_API_KEY");
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    if (!secret || !apiKey) return json({ error: "Secrets serveur manquants" }, 500);

    const raw = await req.text();
    const timestamp = req.headers.get("X-OpenPay-Timestamp") ?? "";
    const signature = req.headers.get("X-OpenPay-Signature") ?? "";
    const seconds = Number(timestamp);
    if (!/^\d+$/.test(timestamp) || !Number.isFinite(seconds) || Math.abs(Date.now() / 1000 - seconds) > 300)
      return json({ error: "Horodatage invalide" }, 401);
    const expected = "sha256=" + await hmac(secret, timestamp + "." + raw);
    if (!constantTimeEqual(signature, expected)) return json({ error: "Signature invalide" }, 401);

    const payload = JSON.parse(raw);
    if (payload.type !== "payment" || typeof payload.reference !== "string")
      return json({ success: true, ignored: true });
    // Vérification serveur-à-serveur : ne jamais activer sur la seule foi du callback.
    const verify = await fetch("https://api.openpay-cg.com/v1/transaction/status/" +
      encodeURIComponent(payload.reference), { headers: { "XO-API-KEY": apiKey, "Accept": "application/json" } });
    const verified = await verify.json().catch(() => null);
    if (!verify.ok || verified?.reference !== payload.reference)
      return json({ error: "Impossible de vérifier la transaction auprès d’OpenPay" }, 502);
    const status = String(verified.status ?? "").toLowerCase();
    const amount = Math.round(Number(verified.amount));
    const provider = String(verified.provider ?? "").toUpperCase();
    const rpc = await fetch(supabaseUrl + "/rest/v1/rpc/edukongo_payment_apply_callback", {
      method: "POST",
      headers: { apikey: service, Authorization: "Bearer " + service, "Content-Type": "application/json" },
      body: JSON.stringify({ p_reference: payload.reference, p_status: status, p_amount: amount,
        p_provider: provider, p_payload: { ...payload, verified_status: status } })
    });
    if (!rpc.ok) {
      const detail = await rpc.text();
      return json({ error: "Mise à jour du paiement impossible", detail }, 500);
    }
    return json({ success: true });
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : "Erreur callback" }, 400);
  }
});
