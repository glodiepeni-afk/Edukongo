import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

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

    const token = request.headers.get("Authorization")?.match(/^Bearer\s+(.+)$/i)?.[1];
    if (!token) return reply(401, { error: "Connexion directeur requise." });

    const admin = createClient(projectUrl, serviceKey, {
      auth: { autoRefreshToken: false, persistSession: false }
    });
    const { data: auth, error: authError } = await admin.auth.getUser(token);
    if (authError || !auth.user) return reply(401, { error: "Session invalide. Reconnectez-vous." });

    const body = await request.json();
    const schoolId = typeof body.school_id === "string" ? body.school_id.trim() : "";
    const studentId = typeof body.student_id === "string" ? body.student_id.trim() : "";
    const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(schoolId)) {
      return reply(400, { error: "École invalide." });
    }
    if (!studentId) return reply(400, { error: "Identifiant élève manquant." });
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      return reply(400, { error: "Adresse e-mail valide de l’élève ou du parent obligatoire." });
    }

    const { data: membership, error: membershipError } = await admin
      .from("edukongo_school_admins")
      .select("school_id")
      .eq("school_id", schoolId)
      .eq("user_id", auth.user.id)
      .maybeSingle();
    if (membershipError) return reply(500, { error: "Vérification des droits impossible." });
    if (!membership) return reply(403, { error: "Seul le directeur de cette école peut créer un accès élève." });

    const { data: school, error: schoolError } = await admin
      .from("edukongo_schools")
      .select("data")
      .eq("id", schoolId)
      .maybeSingle();
    if (schoolError || !school) return reply(404, { error: "École introuvable." });

    const students = Array.isArray(school.data?.students) ? school.data.students : [];
    const pupil = students.find((item: Record<string, unknown>) => String(item.id ?? "") === studentId);
    if (!pupil) return reply(404, { error: "Cet élève n’existe pas dans cette école." });

    const { data: existing } = await admin
      .from("edukongo_student_accounts")
      .select("user_id")
      .eq("school_id", schoolId)
      .eq("student_id", studentId)
      .maybeSingle();
    if (existing) return reply(409, { error: "Un compte existe déjà pour cet élève. Réactivez-le ou réinitialisez son accès." });

    const password = `EK!${crypto.randomUUID().replace(/-/g, "").slice(0, 12)}a9`;
    const { data: created, error: createError } = await admin.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      user_metadata: {
        app: "EduKongo",
        account_type: "student",
        school_id: schoolId,
        student_id: studentId
      }
    });
    if (createError || !created.user) {
      return reply(409, { error: "Création impossible. Cette adresse e-mail est peut-être déjà utilisée." });
    }

    const { error: linkError } = await admin.from("edukongo_student_accounts").insert({
      school_id: schoolId,
      student_id: studentId,
      user_id: created.user.id,
      enabled: true
    });
    if (linkError) {
      await admin.auth.admin.deleteUser(created.user.id);
      return reply(500, { error: "Le compte n’a pas pu être associé au dossier élève. Aucun accès n’a été conservé." });
    }

    return reply(201, {
      ok: true,
      student_name: String(pupil.name ?? pupil.nom ?? "Élève"),
      login_email: email,
      temporary_password: password,
      message: "Transmettez ces identifiants de manière privée. L’élève devra changer son mot de passe après sa première connexion."
    });
  } catch {
    return reply(400, { error: "Demande invalide." });
  }
});
