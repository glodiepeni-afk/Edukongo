import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const allowedRoles = new Set(["Enseignant", "Surveillant", "Secrétaire", "Caissier"]);
const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json"
};
const reply = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), { status, headers });

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers });
  if (request.method !== "POST") return reply(405, { error: "Méthode non autorisée." });

  try {
    const projectUrl = Deno.env.get("SUPABASE_URL");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!projectUrl || !serviceKey) {
      return reply(500, { error: "Configuration serveur Supabase incomplète." });
    }

    const bearer = request.headers.get("Authorization") ?? "";
    const token = bearer.match(/^Bearer\s+(.+)$/i)?.[1];
    if (!token) return reply(401, { error: "Connexion requise." });

    const supabase = createClient(projectUrl, serviceKey, {
      auth: { autoRefreshToken: false, persistSession: false }
    });
    const { data: auth, error: authError } = await supabase.auth.getUser(token);
    if (authError || !auth.user) return reply(401, { error: "Session invalide. Reconnectez-vous." });

    const body = await request.json();
    const schoolId = typeof body.school_id === "string" ? body.school_id.trim() : "";
    const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
    const staffRole = typeof body.staff_role === "string" ? body.staff_role : "";
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(schoolId)) {
      return reply(400, { error: "École invalide." });
    }
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      return reply(400, { error: "Adresse e-mail invalide." });
    }
    if (!allowedRoles.has(staffRole)) return reply(400, { error: "Rôle invalide." });

    const { data: adminMembership, error: adminError } = await supabase
      .from("edukongo_school_admins")
      .select("school_id")
      .eq("school_id", schoolId)
      .eq("user_id", auth.user.id)
      .maybeSingle();
    if (adminError) return reply(500, { error: "Impossible de vérifier les droits de la direction." });

    let authorized = !!adminMembership;
    if (!authorized) {
      const { data: staffMembership, error: staffError } = await supabase
        .from("edukongo_staff")
        .select("staff_role")
        .eq("school_id", schoolId)
        .eq("user_id", auth.user.id)
        .maybeSingle();
      if (staffError) return reply(500, { error: "Impossible de vérifier les droits de la direction." });
      authorized = ["Promoteur", "Directeur", "Proviseur"].includes(staffMembership?.staff_role ?? "");
    }
    if (!authorized) return reply(403, { error: "Seul le promoteur ou le directeur autorisé de cette école peut inviter son personnel." });

    const { data: invitation, error: inviteError } =
      await supabase.auth.admin.inviteUserByEmail(email);
    if (inviteError || !invitation.user) {
      return reply(409, {
        error: "Invitation impossible. Vérifiez que cette adresse n’a pas déjà un compte Supabase et que l’envoi d’e-mails est configuré."
      });
    }

    const { error: roleError } = await supabase.from("edukongo_staff").upsert({
      school_id: schoolId,
      user_id: invitation.user.id,
      staff_role: staffRole
    }, { onConflict: "school_id,user_id" });
    if (roleError) {
      // Ne pas supprimer automatiquement le compte Auth : l'API d'invitation
      // peut renvoyer un utilisateur existant/réutilisé selon l'état du compte.
      // Une suppression ici risquerait d'effacer un compte légitime.
      console.error("Staff role upsert failed after invitation; manual reconciliation required.");
      return reply(500, {
        error: "L’invitation a été créée, mais le rôle n’a pas pu être enregistré. Aucun compte n’a été supprimé ; une vérification administrateur est nécessaire.",
        cleanup_required: true
      });
    }

    return reply(201, { ok: true });
  } catch {
    return reply(400, { error: "La demande d’invitation est invalide." });
  }
});
