import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json"
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return Response.json({ error: "Méthode non autorisée." }, { status: 405, headers: cors });

  try {
    const url = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !anonKey || !serviceKey) throw new Error("Configuration sécurisée indisponible.");

    const authorization = req.headers.get("Authorization") || "";
    if (!authorization.startsWith("Bearer ")) {
      return Response.json({ error: "Connexion propriétaire requise." }, { status: 401, headers: cors });
    }
    const userClient = createClient(url, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false }
    });
    const { data: userData, error: userError } = await userClient.auth.getUser();
    if (userError || !userData.user) {
      return Response.json({ error: "Session invalide ou expirée." }, { status: 401, headers: cors });
    }
    const { data: isOwner, error: ownerError } = await userClient.rpc("edukongo_platform_owner_check");
    if (ownerError || isOwner !== true) {
      return Response.json({ error: "Accès réservé au propriétaire EduKongo." }, { status: 403, headers: cors });
    }

    const admin = createClient(url, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false }
    });
    const body = await req.json().catch(() => ({}));
    const action = body?.action;

    if (action === "list") {
      const users: Array<Record<string, unknown>> = [];
      for (let page = 1; page <= 20; page++) {
        const { data, error } = await admin.auth.admin.listUsers({ page, perPage: 100 });
        if (error) throw error;
        const batch = data.users || [];
        users.push(...batch.map((u) => ({
          id: u.id,
          email: u.email || null,
          created_at: u.created_at,
          email_confirmed_at: u.email_confirmed_at || null,\n          banned_until: u.banned_until || null
        })));
        if (batch.length < 100) break;
      }
      users.sort((a, b) => String(b.created_at).localeCompare(String(a.created_at)));
      return Response.json({ users }, { headers: cors });
    }

    const userId = typeof body?.user_id === "string" ? body.user_id : "";
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(userId)) {
      return Response.json({ error: "Compte cible invalide." }, { status: 400, headers: cors });
    }
    if (userId === userData.user.id) {
      return Response.json({ error: "Cette opération ne peut pas viser le compte propriétaire connecté." }, { status: 400, headers: cors });
    }

    if (action === "approve") {
      const { error } = await admin.auth.admin.updateUserById(userId, {
        email_confirm: true,
        ban_duration: "none"
      });
      if (error) throw error;
      return Response.json({ success: true, status: "approved" }, { headers: cors });
    }
    if (action === "reject") {
      const { error } = await admin.auth.admin.updateUserById(userId, {
        ban_duration: "876000h"
      });
      if (error) throw error;
      return Response.json({ success: true, status: "rejected" }, { headers: cors });
    }
    return Response.json({ error: "Action inconnue." }, { status: 400, headers: cors });
  } catch (error) {
    const message = error instanceof Error ? error.message : "Erreur interne.";
    return Response.json({ error: message }, { status: 400, headers: cors });
  }
});
