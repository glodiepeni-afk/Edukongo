// EduKongo OpenPay payment initiation. Deploy with verify_jwt enabled.
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Méthode non autorisée" }, 405);
  const url = Deno.env.get("SUPABASE_URL")!;
  const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const apiKey = Deno.env.get("OPENPAY_API_KEY");
  if (!apiKey) return json({ error: "Configuration OpenPay manquante côté serveur" }, 500);
  const auth = req.headers.get("Authorization") ?? "";
  if (!auth.startsWith("Bearer ")) return json({ error: "Connexion requise" }, 401);

  try {
    const userRes = await fetch(url + "/auth/v1/user", { headers: { apikey: anon, Authorization: auth } });
    if (!userRes.ok) return json({ error: "Session Supabase invalide" }, 401);
    const user = await userRes.json();
    const body = await req.json();
    const schoolId = String(body.school_id ?? "");
    const provider = String(body.provider ?? "").toUpperCase();
    const phone = String(body.phone ?? "").replace(/[\s+()-]/g, "");
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(schoolId))
      return json({ error: "Identifiant d’école invalide" }, 400);
    if (!["MTN", "AIRTEL"].includes(provider)) return json({ error: "Opérateur invalide" }, 400);
    if (!/^242[0-9]{9}$/.test(phone)) return json({ error: "Numéro invalide. Format attendu : 242XXXXXXXXX" }, 400);
    const amount = Number(body.amount);
    const hasExplicitPlan = Object.prototype.hasOwnProperty.call(body, "plan_months");
    const planMonths = hasExplicitPlan ? Number(body.plan_months) : null;
    // Les anciens clients transmettaient le montant historique sans durée.
    // Leur contrat reste interprété par l'ancienne surcharge RPC, jamais par la nouvelle.
    if (hasExplicitPlan
      ? !((amount === 1600 && planMonths === 3) || (amount === 2600 && planMonths === 12))
      : ![1600, 2600, 4800, 5200].includes(amount))
      return json({ error: "Forfait invalide. Utilisez 1 600 FCFA / 3 mois ou 2 600 FCFA / 12 mois. Les anciennes versions restent limitées à leurs forfaits historiques." }, 400);

    const rpc = async (name: string, payload: unknown, token = "Bearer " + service) => {
      const r = await fetch(url + "/rest/v1/rpc/" + name, {
        method: "POST", headers: { apikey: token === "Bearer " + service ? service : anon,
          Authorization: token, "Content-Type": "application/json" }, body: JSON.stringify(payload)
      });
      const data = await r.json().catch(() => null);
      if (!r.ok) throw new Error(data?.message ?? data?.details ?? data?.hint ?? "Erreur Supabase");
      return data;
    };
    const order = await rpc("edukongo_payment_create_order",
      hasExplicitPlan
        ? { p_school_id: schoolId, p_provider: provider, p_phone: phone, p_amount: amount, p_plan_months: planMonths }
        : { p_school_id: schoolId, p_provider: provider, p_phone: phone, p_amount: amount }, auth);
    const orderId = order.order_id;
    const openpay = await fetch("https://api.openpay-cg.com/v1/transaction/payment", {
      method: "POST",
      headers: { "XO-API-KEY": apiKey, "Content-Type": "application/json", "Accept": "application/json",
        "Idempotency-Key": String(orderId) },
      body: JSON.stringify({
        amount: order.amount, payment_phone_number: phone, provider,
        customer_external_id: String(user.id),
        customer: { name: user.email ?? "École EduKongo", phone },
        metadata: { order_id: orderId, school_id: schoolId, customer_email: user.email ?? null }
      })
    });
    const result = await openpay.json().catch(() => null);
    if (!openpay.ok || !result?.reference) {
      await rpc("edukongo_payment_set_reference", {
        p_order_id: orderId, p_reference: "FAILED-" + orderId, p_status: "failed",
        p_message: result?.message ?? result?.error ?? "OpenPay n’a pas accepté la demande"
      }).catch(() => null);
      return json({ error: result?.message ?? result?.error ?? "OpenPay n’a pas accepté le paiement" }, 502);
    }
    const status = ["success", "failed", "cancelled"].includes(result.status) ? result.status : "pending";
    const reference = String(result.reference);
    let stored = await rpc("edukongo_payment_set_reference", {
      p_order_id: orderId, p_reference: reference,
      p_status: status === "failed" ? "failed" : "pending",
      p_message: String(result.message ?? "")
    });

    // La RPC retourne false si la ligne n'était plus dans l'état attendu.
    // Vérifier l'état réellement persisté avant d'annoncer que le paiement est enregistré.
    if (stored !== true) {
      const check = await fetch(
        url + "/rest/v1/edukongo_payment_orders?id=eq." + encodeURIComponent(String(orderId)) +
          "&select=openpay_reference,status",
        { headers: { apikey: service, Authorization: "Bearer " + service, Accept: "application/json" } }
      );
      const rows = await check.json().catch(() => null);
      stored = check.ok && Array.isArray(rows) && rows.some((row) =>
        row?.openpay_reference === reference &&
        ["pending", "success", "failed", "cancelled"].includes(row?.status)
      );
    }
    if (stored !== true) {
      console.error("[EduKongo OpenPay] Paiement créé mais référence non confirmée en base", {
        order_id: orderId, reference
      });
      return json({
        error: "OpenPay a créé une transaction, mais son enregistrement n’a pas pu être confirmé. Ne relancez pas le paiement avant vérification par l’assistance.",
        order_id: orderId, reference, support_required: true
      }, 503);
    }

    return json({ order_id: orderId, reference, status,
      amount: order.amount, currency: "XAF", provider, message: result.message ?? "Demande envoyée. Validez sur votre téléphone." });
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : "Erreur interne" }, 400);
  }
});
