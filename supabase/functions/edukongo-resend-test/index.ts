// EduKongo: safe Resend connectivity test. Sends only to the authenticated user's own email.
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

  const url = Deno.env.get("SUPABASE_URL");
  const anon = Deno.env.get("SUPABASE_ANON_KEY");
  const resendKey = Deno.env.get("RESEND_API_KEY");
  if (!url || !anon || !resendKey) return json({ error: "Configuration serveur incomplète" }, 500);

  const authorization = req.headers.get("Authorization") ?? "";
  if (!authorization.startsWith("Bearer ")) return json({ error: "Connexion requise" }, 401);

  try {
    const userResponse = await fetch(url + "/auth/v1/user", {
      headers: { apikey: anon, Authorization: authorization },
    });
    if (!userResponse.ok) return json({ error: "Session Supabase invalide" }, 401);
    const user = await userResponse.json();
    const recipient = typeof user.email === "string" ? user.email : "";
    if (!recipient) return json({ error: "Aucune adresse e-mail vérifiée sur ce compte" }, 400);

    const sent = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: { Authorization: "Bearer " + resendKey, "Content-Type": "application/json" },
      body: JSON.stringify({
        from: "EduKongo <onboarding@resend.dev>",
        to: [recipient],
        subject: "Test d’envoi EduKongo",
        text: "Félicitations ! La connexion entre EduKongo, Supabase et Resend fonctionne.",
      }),
    });
    const result = await sent.json().catch(() => null);
    if (!sent.ok) return json({ error: result?.message ?? "Resend a refusé l’envoi" }, 502);
    return json({ success: true, message: "E-mail de test envoyé à l’adresse du compte connecté.", id: result?.id ?? null });
  } catch {
    return json({ error: "Erreur lors du test d’envoi" }, 500);
  }
});
