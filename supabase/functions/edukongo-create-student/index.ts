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

  let admin: ReturnType<typeof createClient> | null = null;
  let createdUserId: string | null = null;
  try {
    const projectUrl = "https://zuqaabqievjkjjquyjfj.supabase.co";
    const serviceKey = Deno.env.get("EDUKONGO_SERVICE_ROLE_KEY") || Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!serviceKey) return reply(500, { error: "Clé serveur EDUKONGO_SERVICE_ROLE_KEY absente dans les secrets de la fonction." });
    const token = request.headers.get("Authorization")?.match(/^Bearer\s+(.+)$/i)?.[1];
    if (!token) return reply(401, { error: "Connexion directeur requise." });

    admin = createClient(projectUrl, serviceKey, { auth: { autoRefreshToken: false, persistSession: false } });
    const { data: auth, error: authError } = await admin.auth.getUser(token);
    if (authError || !auth.user) return reply(401, { error: "Session invalide. Reconnectez-vous." });

    const body = await request.json();
    const schoolId = typeof body.school_id === "string" ? body.school_id.trim() : "";
    const studentId = typeof body.student_id === "string" ? body.student_id.trim() : "";
    const allowedActions = ["list","toggle","create","list_parents","create_parent","toggle_parent","toggle_parent_link"];
    const action = allowedActions.includes(body.action) ? body.action : "create";
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(schoolId)) {
      return reply(400, { error: "École invalide." });
    }
    const { data: membership, error: membershipError } = await admin
      .from("edukongo_school_admins").select("school_id")
      .eq("school_id", schoolId).eq("user_id", auth.user.id).maybeSingle();
    if (membershipError) return reply(500, { error: "Vérification des droits impossible." });
    if (!membership) return reply(403, { error: "Seul le directeur de cette école peut gérer les accès élèves." });

    const { data: schoolControl, error: controlError } = await admin
      .from("edukongo_platform_school_controls").select("status")
      .eq("school_id", schoolId).maybeSingle();
    if (controlError) {
      console.error("EduKongo school control query failed", {
        message: controlError.message,
        code: controlError.code,
        details: controlError.details,
        hint: controlError.hint
      });
      return reply(500, {
        error: "Vérification du statut de l’école impossible.",
        diagnostic: controlError.code || "DATABASE_ERROR",
        detail: controlError.message
      });
    }
    if (schoolControl?.status === "suspended") return reply(403, { error: "Les accès de cette école sont suspendus par l’administration EduKongo." });

    const { data: school, error: schoolError } = await admin
      .from("edukongo_schools").select("data").eq("id", schoolId).maybeSingle();
    if (schoolError) return reply(500, { error: "Erreur de lecture de l’école dans Supabase : " + schoolError.message });
    if (!school) return reply(404, { error: "École introuvable dans le projet Supabase zuqaabqievjkjjquyjfj. Vérifiez que l’UUID enregistré dans Synchronisation correspond bien à la ligne de edukongo_schools." });
    const students = Array.isArray(school.data?.students) ? school.data.students : [];

    // Parent identities are global; each child association is scoped to this school.
    if (action === "list_parents") {
      const { data: links, error: linksError } = await admin.from("edukongo_parent_student_links")
        .select("student_id,parent_user_id,enabled,created_at").eq("school_id", schoolId);
      if (linksError) return reply(500, { error: "Impossible de charger les associations parents." });
      const parentIds = [...new Set((links ?? []).map((item: Record<string, unknown>) => String(item.parent_user_id)))];
      const parents = await Promise.all(parentIds.map(async (parentId) => {
        const [{ data: account }, { data: authUser }] = await Promise.all([
          admin!.from("edukongo_parent_accounts").select("enabled,created_at").eq("user_id", parentId).maybeSingle(),
          admin!.auth.admin.getUserById(parentId)
        ]);
        const parentLinks = (links ?? []).filter((item: Record<string, unknown>) => String(item.parent_user_id) === parentId);
        return {
          user_id: parentId, email: authUser.user?.email ?? "", enabled: account?.enabled === true,
          links: parentLinks.map((item: Record<string, unknown>) => {
            const pupil = students.find((p: Record<string, unknown>) => String(p.id ?? "") === String(item.student_id));
            return { student_id: item.student_id, student_name: String(pupil?.name ?? pupil?.nom ?? "Élève"), enabled: item.enabled, created_at: item.created_at };
          })
        };
      }));
      return reply(200, { parents });
    }

    if (action === "create_parent") {
      if (!studentId) return reply(400, { error: "Identifiant élève manquant." });
      const pupil = students.find((item: Record<string, unknown>) => String(item.id ?? "") === studentId);
      if (!pupil) return reply(404, { error: "Cet élève n’existe pas dans cette école." });
      const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
      if (!/^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$/.test(email)) return reply(400, { error: "Adresse e-mail valide du parent obligatoire." });

      let parentUser: any = null;
      for (let page = 1; page <= 20 && !parentUser; page++) {
        const { data: usersPage, error: usersError } = await admin.auth.admin.listUsers({ page, perPage: 1000 });
        if (usersError) return reply(500, { error: "Vérification de l’adresse parent impossible." });
        parentUser = (usersPage.users ?? []).find((u) => (u.email ?? "").toLowerCase() === email) ?? null;
        if ((usersPage.users ?? []).length < 1000) break;
      }
      if (parentUser && parentUser.user_metadata?.account_type !== "parent") {
        return reply(409, { error: "Cette adresse e-mail appartient déjà à un autre type de compte EduKongo. Utilisez une autre adresse." });
      }
      let temporaryPassword: string | null = null;
      let createdHere = false;
      if (!parentUser) {
        temporaryPassword = "EK!" + crypto.randomUUID().replace(/-/g, "").slice(0, 12) + "a9";
        const { data: created, error: createError } = await admin.auth.admin.createUser({
          email, password: temporaryPassword, email_confirm: true,
          user_metadata: { app: "EduKongo", account_type: "parent" }
        });
        if (createError || !created.user) return reply(400, { error: "Supabase a refusé la création du compte parent : " + String(createError?.message ?? "Erreur inconnue.") });
        parentUser = created.user;
        createdHere = true;
      }
      const { error: parentAccountError } = await admin.from("edukongo_parent_accounts")
        .upsert({ user_id: parentUser.id, enabled: true }, { onConflict: "user_id", ignoreDuplicates: true });
      if (parentAccountError) {
        if (createdHere) await admin.auth.admin.deleteUser(parentUser.id);
        return reply(500, { error: "Impossible d’enregistrer le compte parent." });
      }
      const { error: linkError } = await admin.from("edukongo_parent_student_links").upsert({
        school_id: schoolId, student_id: studentId, parent_user_id: parentUser.id, enabled: true, created_by: auth.user.id
      }, { onConflict: "school_id,student_id,parent_user_id" });
      if (linkError) {
        if (createdHere) {
          await admin.from("edukongo_parent_accounts").delete().eq("user_id", parentUser.id);
          await admin.auth.admin.deleteUser(parentUser.id);
        }
        return reply(500, { error: "Impossible d’associer ce parent à l’élève." });
      }
      return reply(createdHere ? 201 : 200, {
        ok: true, reused_account: !createdHere, student_name: String(pupil.name ?? pupil.nom ?? "Élève"), login_email: email,
        ...(temporaryPassword ? { temporary_password: temporaryPassword } : {}),
        message: createdHere ? "Compte parent créé et associé à l’élève." : "Compte parent existant associé à cet élève. Les identifiants actuels restent inchangés."
      });
    }

    if (action === "toggle_parent") {
      const parentId = typeof body.parent_user_id === "string" ? body.parent_user_id : "";
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(parentId) || typeof body.enabled !== "boolean") return reply(400, { error: "Compte parent ou état invalide." });
      const { data: linked, error: linkedError } = await admin.from("edukongo_parent_student_links").select("parent_user_id").eq("school_id", schoolId).eq("parent_user_id", parentId).limit(1);
      if (linkedError) return reply(500, { error: "Vérification du compte parent impossible." });
      if (!linked?.length) return reply(404, { error: "Ce parent n’est pas associé à cette école." });
      const { error } = await admin.from("edukongo_parent_accounts").update({ enabled: body.enabled }).eq("user_id", parentId);
      if (error) return reply(500, { error: "Modification du compte parent impossible." });
      return reply(200, { ok: true, enabled: body.enabled });
    }

    if (action === "toggle_parent_link") {
      const parentId = typeof body.parent_user_id === "string" ? body.parent_user_id : "";
      if (!studentId || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(parentId) || typeof body.enabled !== "boolean") return reply(400, { error: "Association parent-élève ou état invalide." });
      const { data: link, error } = await admin.from("edukongo_parent_student_links").update({ enabled: body.enabled })
        .eq("school_id", schoolId).eq("student_id", studentId).eq("parent_user_id", parentId).select("student_id").maybeSingle();
      if (error || !link) return reply(404, { error: "Association parent-élève introuvable." });
      return reply(200, { ok: true, enabled: body.enabled });
    }
    if (action === "list") {
      const { data: accounts, error } = await admin.from("edukongo_student_accounts")
        .select("student_id,user_id,enabled,created_at").eq("school_id", schoolId);
      if (error) return reply(500, { error: "Impossible de charger les comptes élèves." });
      const result = await Promise.all((accounts ?? []).map(async (account: Record<string, unknown>) => {
        const { data } = await admin!.auth.admin.getUserById(String(account.user_id));
        const pupil = students.find((item: Record<string, unknown>) => String(item.id ?? "") === String(account.student_id));
        return {
          student_id: account.student_id,
          student_name: String(pupil?.name ?? pupil?.nom ?? "Élève"),
          class_name: String(pupil?.cls ?? ""),
          email: data.user?.email ?? "",
          enabled: account.enabled,
          created_at: account.created_at
        };
      }));
      return reply(200, { accounts: result });
    }

    if (!studentId) return reply(400, { error: "Identifiant élève manquant." });
    if (action === "toggle") {
      if (typeof body.enabled !== "boolean") return reply(400, { error: "État d’accès invalide." });
      const { data: account, error } = await admin.from("edukongo_student_accounts")
        .update({ enabled: body.enabled }).eq("school_id", schoolId).eq("student_id", studentId)
        .select("student_id").maybeSingle();
      if (error || !account) return reply(404, { error: "Compte élève introuvable." });
      return reply(200, { ok: true, enabled: body.enabled });
    }

    const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      return reply(400, { error: "Adresse e-mail valide de l’élève ou du parent obligatoire." });
    }
    const pupil = students.find((item: Record<string, unknown>) => String(item.id ?? "") === studentId);
    if (!pupil) return reply(404, { error: "Cet élève n’existe pas dans cette école." });
    const { data: existing } = await admin.from("edukongo_student_accounts")
      .select("user_id").eq("school_id", schoolId).eq("student_id", studentId).maybeSingle();
    if (existing) return reply(409, { error: "Un compte existe déjà pour cet élève. Réactivez-le si nécessaire." });

    const password = `EK!${crypto.randomUUID().replace(/-/g, "").slice(0, 12)}a9`;
    const { data: created, error: createError } = await admin.auth.admin.createUser({
      email, password, email_confirm: true,
      user_metadata: { app: "EduKongo", account_type: "student", school_id: schoolId, student_id: studentId }
    });
    if (createError || !created.user) {
      const message = String(createError?.message ?? "Supabase n’a pas retourné de compte.");
      const lower = message.toLowerCase();
      const duplicate = lower.includes("already") || lower.includes("registered") || lower.includes("already_exists") || lower.includes("user_already_exists");
      return reply(duplicate ? 409 : 400, {
        error: duplicate
          ? "Cette adresse e-mail est déjà associée à un compte Supabase. Essayez une autre adresse ou vérifiez les utilisateurs existants."
          : "Supabase a refusé la création du compte : " + message
      });
    }
    createdUserId = created.user.id;
    const { error: linkError } = await admin.from("edukongo_student_accounts").insert({
      school_id: schoolId, student_id: studentId, user_id: created.user.id, enabled: true
    });
    if (linkError) {
      await admin.auth.admin.deleteUser(created.user.id);
      createdUserId = null;
      return reply(500, { error: "Association au dossier impossible. Aucun accès n’a été conservé." });
    }
    return reply(201, {
      ok: true, student_name: String(pupil.name ?? pupil.nom ?? "Élève"),
      login_email: email, temporary_password: password,
      message: "Transmettez ces identifiants de manière privée. L’élève pourra changer son mot de passe depuis son espace."
    });
  } catch (error) {
    console.error("EduKongo create-student unexpected error", error);
    if (admin && createdUserId) await admin.auth.admin.deleteUser(createdUserId).catch(() => {});
    return reply(400, { error: "Demande invalide." });
  }
});
