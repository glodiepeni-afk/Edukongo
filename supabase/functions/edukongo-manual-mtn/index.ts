// EduKongo : demandes de paiement MTN manuel, OTP e-mail et revue propriétaire.
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Méthode non autorisée" }, 405);
  const url = Deno.env.get("SUPABASE_URL");
  const anon = Deno.env.get("SUPABASE_ANON_KEY");
  const resendKey = Deno.env.get("RESEND_API_KEY");
  if (!url || !anon) return json({ error: "Configuration Supabase incomplète" }, 500);
  const authorization = req.headers.get("Authorization") ?? "";
  if (!authorization.startsWith("Bearer ")) return json({ error: "Connexion requise" }, 401);

  try {
    const userResponse = await fetch(url + "/auth/v1/user", {
      headers: { apikey: anon, Authorization: authorization },
    });
    if (!userResponse.ok) return json({ error: "Session Supabase invalide" }, 401);
    const user = await userResponse.json();
    const body = await req.json();
    const rpc = async (name: string, payload: unknown) => {
      const response = await fetch(url + "/rest/v1/rpc/" + name, {
        method: "POST",
        headers: { apikey: anon, Authorization: authorization, "Content-Type": "application/json" },
        body: JSON.stringify(payload),
      });
      const data = await response.json().catch(() => null);
      if (!response.ok) throw new Error(data?.message ?? data?.details ?? "Opération Supabase refusée");
      return data;
    };

    if (body.action === "request") {
      if (!resendKey) return json({ error: "Envoi e-mail non configuré côté serveur" }, 500);
      const email = typeof user.email === "string" ? user.email : "";
      if (!email || !user.email_confirmed_at)
        return json({ error: "Confirmez d’abord l’adresse e-mail de votre compte directeur." }, 400);
      const schoolId = String(body.school_id ?? "");
      const provider = String(body.provider ?? "MTN").toUpperCase();
      const amount = Number(body.amount);
      const hasExplicitPlan = Object.prototype.hasOwnProperty.call(body, "plan_months");
      const planMonths = hasExplicitPlan ? Number(body.plan_months) : null;
      // Les anciennes versions transmettaient le montant historique sans durée.
      // La surcharge RPC historique conserve 2 600/4 800 trimestriel et 5 200 annuel.
      if (hasExplicitPlan
        ? !((amount === 1600 && planMonths === 3) || (amount === 2600 && planMonths === 12))
        : ![1600, 2600, 4800, 5200].includes(amount))
        return json({ error: "Forfait invalide. Utilisez 1 600 FCFA / 3 mois ou 2 600 FCFA / 12 mois. Les anciennes versions restent limitées à leurs forfaits historiques." }, 400);
      if (!["MTN", "AIRTEL"].includes(provider)) return json({ error: "Opérateur de paiement invalide" }, 400);
      const phone = String(body.phone ?? "").replace(/[\s+()-]/g, "");
      const reference = String(body.transaction_reference ?? "").trim();
      if (!/^242[0-9]{9}$/.test(phone)) return json({ error: "Numéro invalide. Format : 242XXXXXXXXX" }, 400);
      if (reference.length < 4 || reference.length > 120) return json({ error: "Saisissez la référence exacte de la transaction Mobile Money." }, 400);
      const otp = String(crypto.getRandomValues(new Uint32Array(1))[0] % 1000000).padStart(6, "0");
      const paymentArgs = {
        p_school_id: schoolId, p_email: email, p_phone: phone, p_provider: provider,
        p_reference: reference, p_otp_hash: await sha256(otp), p_amount: amount,
      };
      const created = await rpc("edukongo_manual_payment_create",
        hasExplicitPlan ? { ...paymentArgs, p_plan_months: planMonths } : paymentArgs);
      let sent: Response | null = null;
      let sendFailure = "Impossible d'envoyer le code. Vérifiez la configuration Resend.";
      try {
        sent = await fetch("https://api.resend.com/emails", {
          method: "POST",
          headers: { Authorization: "Bearer " + resendKey, "Content-Type": "application/json" },
          body: JSON.stringify({
            from: "EduKongo <onboarding@resend.dev>",
            to: [email],
            subject: "Votre code de vérification EduKongo",
            text: "Votre code de vérification EduKongo est : " + otp +
              "\n\nIl expire dans 10 minutes. Ce code vérifie votre adresse e-mail ; il ne confirme pas le paiement. Votre abonnement ne sera activé qu'après vérification manuelle du paiement par le propriétaire EduKongo.",
          }),
          signal: AbortSignal.timeout(8000),
        });
        const result = await sent.json().catch(() => null);
        if (!sent.ok) sendFailure = result?.message ?? sendFailure;
      } catch {
        sendFailure = "L'envoi du code n'a pas pu être confirmé.";
      }
      if (!sent || !sent.ok) {
        let requestClosed = false;
        try {
          requestClosed = await rpc("edukongo_manual_payment_email_failed", {
            p_request_id: created.request_id,
          }) === true;
        } catch (cleanupError) {
          console.error("Impossible de clôturer la demande OTP après échec e-mail", cleanupError);
        }
        return json({
          error: sendFailure,
          request_closed: requestClosed,
          ...(requestClosed ? {} : { support_required: true }),
        }, 502);
      }
      return json({ success: true, request_id: created.request_id, message: "Code envoyé à l'adresse du compte connecté." });
    }

    if (body.action === "verify") {
      const requestId = String(body.request_id ?? "");
      const otp = String(body.code ?? "").trim();
      if (!/^[0-9a-f-]{36}$/i.test(requestId) || !/^\d{6}$/.test(otp)) return json({ error: "Demande ou code invalide" }, 400);
      const result = await rpc("edukongo_manual_payment_verify", {
        p_request_id: requestId, p_otp_hash: await sha256(otp),
      });
      if (result?.success !== true) {
        return json({
          error: result?.message ?? "Code non vérifié.",
          code: result?.code ?? "verification_failed",
          ...(Number.isInteger(result?.attempts_remaining)
            ? { attempts_remaining: result.attempts_remaining }
            : {}),
        }, 400);
      }
      return json({ success: true, result });
    }

    if (body.action === "owner_list") {
      const allowed = await rpc("edukongo_platform_owner_check", {});
      if (allowed !== true) return json({ error: "Accès propriétaire refusé" }, 403);
      return json({ requests: await rpc("edukongo_manual_payment_owner_list", {}) });
    }

    if (body.action === "owner_decide") {
      const allowed = await rpc("edukongo_platform_owner_check", {});
      if (allowed !== true) return json({ error: "Accès propriétaire refusé" }, 403);
      const requestId = String(body.request_id ?? "");
      if (!/^[0-9a-f-]{36}$/i.test(requestId) || typeof body.approve !== "boolean")
        return json({ error: "Décision invalide" }, 400);
      const result = await rpc("edukongo_manual_payment_owner_decide", {
        p_request_id: requestId, p_approve: body.approve, p_note: String(body.note ?? "").slice(0, 1000),
      });
      return json({ result });
    }

    return json({ error: "Action inconnue" }, 400);
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : "Erreur interne" }, 400);
  }
});