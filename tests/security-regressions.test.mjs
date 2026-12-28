import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const callback = readFileSync(new URL("../supabase/functions/edukongo-openpay-callback/index.ts", import.meta.url), "utf8");
const callbackValidation = readFileSync(new URL("../supabase/functions/edukongo-openpay-callback/validation.ts", import.meta.url), "utf8");
const openpayStartEdge = readFileSync(new URL("../supabase/functions/edukongo-openpay-start/index.ts", import.meta.url), "utf8");

test("le callback valide un timestamp Unix récent en secondes", () => {
  assert.match(callbackValidation, /Number\.isSafeInteger\(seconds\)/);
  assert.match(callbackValidation, /Math\.abs\(nowSeconds - seconds\) <= 300/);
  assert.match(callback, /isValidTimestamp\(timestamp\)/);
});

test("la signature fournie est vérifiée avant toute validation OpenPay", () => {
  const signatureCheck = callback.indexOf("constantTimeEqual(signature, expected)");
  const serverVerify = callback.indexOf("api.openpay-cg.com/v1/transaction/status/");
  assert.ok(signatureCheck >= 0 && serverVerify > signatureCheck);
});

test("le callback exige une référence identique et une transaction XAF vérifiée", () => {
  assert.match(callback, /verified\.reference !== payload\.reference/);
  assert.match(callback, /parseXafAmount\(verified\.amount\)/);
  assert.match(callbackValidation, /payment\.currency === "XAF"/);
  assert.match(callbackValidation, /payment\.provider === "MTN" \|\| payment\.provider === "AIRTEL"/);
  assert.match(callbackValidation, /Number\.isSafeInteger\(amount\) && amount > 0/);
  assert.match(callback, /edukongo_payment_apply_callback/);
  assert.match(callback, /AbortSignal\.timeout\(5500\)/);
  assert.match(callback, /if \(!rpc\.ok\)/);
});

const app = readFileSync(new URL("../index.html", import.meta.url), "utf8");

const subscriptionPricePatch = readFileSync(new URL("../supabase/patches/20261227_subscription_price_update_proposal.sql", import.meta.url), "utf8");

test("les deux forfaits EduKongo affichent les tarifs demandés sans ambiguïté", () => {
  assert.match(app, /\["1600","Trimestriel · 1 600 FCFA \/ 90 jours"\]/);
  assert.match(app, /\["2600","Annuel · 2 600 FCFA \/ 12 mois"\]/);
  assert.match(app, /forfait trimestriel à 1 600 FCFA pour 90 jours ou le forfait annuel à 2 600 FCFA pour 12 mois/);
  assert.match(app, /Number\(r\.plan_months\)===12\?"12":Number\(r\.plan_months\)===1\?"1":"3"/);
  assert.match(app, /Forfait : "\+\(Number\(r\.plan_months\)===12\?"Annuel · 12 mois":Number\(r\.plan_months\)===1\?"Mensuel historique · 1 mois":"Trimestriel · 3 mois"\)/);
});

test("OpenPay utilise le montant sélectionné et refuse tout autre forfait", () => {
  assert.match(openpayStartEdge, /const amount = Number\(body\.amount\)/);
  assert.match(openpayStartEdge, /const planMonths = hasExplicitPlan \? Number\(body\.plan_months\) : null/);
  assert.match(openpayStartEdge, /amount === 1600 && planMonths === 3/);
  assert.match(openpayStartEdge, /amount === 2600 && planMonths === 12/);
  assert.match(openpayStartEdge, /p_amount: amount, p_plan_months: planMonths/);
  assert.match(openpayStartEdge, /hasExplicitPlan/);
  assert.match(openpayStartEdge, /\[1600, 2600, 4800, 5200\]\.includes\(amount\)/);
  assert.match(openpayStartEdge, /p_phone: phone, p_amount: amount \}, auth\)/);
  assert.match(app, /amount:Number\(plan\.value\),plan_months:Number\(plan\.value\)===2600\?12:3/);
  assert.match(openpayStartEdge, /amount: order\.amount, payment_phone_number: phone/);
  assert.match(openpayStartEdge, /amount: order\.amount, currency: "XAF"/);
  assert.doesNotMatch(openpayStartEdge, /amount: 5200/);
});

test("la proposition SQL applique les nouveaux montants et conserve les anciennes transactions", () => {
  assert.match(subscriptionPricePatch, /Keep legacy table defaults at 2 600 XAF/);
  assert.doesNotMatch(subscriptionPricePatch, /alter column amount set default 1600/);
  assert.match(subscriptionPricePatch, /return public\.edukongo_payment_create_order\(p_school_id,p_provider,p_phone,2600\)/);
  assert.match(subscriptionPricePatch, /return public\.edukongo_manual_payment_create\([\s\S]*?p_otp_hash,2600/);
  assert.match(subscriptionPricePatch, /p_amount=1600 and p_plan_months=3/);
  assert.match(subscriptionPricePatch, /p_amount=2600 and p_plan_months=12/);
  assert.match(subscriptionPricePatch, /add column if not exists plan_months integer/i);
  assert.ok(subscriptionPricePatch.includes("when amount = 1600 then 1\n  when amount in (2600,4800) then 3\n  else null"));
  assert.ok(subscriptionPricePatch.includes("plan_months in (1,3,12)"));
  assert.match(subscriptionPricePatch, /Abonnement mensuel/);
  assert.match(subscriptionPricePatch, /Migration tarif interrompue/);
  assert.ok(subscriptionPricePatch.includes("set plan_months = case when amount = 5200 then 12 when amount = 1600 then 1 when amount in (2600,4800) then 3 else null end"));
  assert.match(subscriptionPricePatch, /p_amount=2600 and p_plan_months=12/);
  assert.match(subscriptionPricePatch, /v_months := case when p_amount=5200 then 12 when p_amount=1600 then 1 else 3 end/);
  assert.match(subscriptionPricePatch, /v\.plan_months not in \(1,3,12\)/);
  assert.match(subscriptionPricePatch, /v_order\.plan_months not in \(1,3,12\)/);
  assert.match(subscriptionPricePatch, /amount,plan_months,currency/);
  assert.match(subscriptionPricePatch, /Legacy 4-argument RPC: 2 600 FCFA garde son ancienne signification/);
  assert.match(subscriptionPricePatch, /Legacy 7-argument RPC: preserve 2 600 FCFA as quarterly/);
  assert.match(subscriptionPricePatch, /select id,school_id,created_by,requester_email,customer_phone,transaction_reference,\s*amount,plan_months,currency/i);
});

test("la connexion propriétaire ne révèle aucun identifiant et exige le second facteur", () => {
  const start = app.indexOf("function platformAdmin(container)");
  const end = app.indexOf("const launcherArt=", start);
  assert.ok(start >= 0 && end > start);
  const admin = app.slice(start, end);
  assert.ok(admin.includes("Saisissez les identifiants du compte propriétaire autorisé"));
  assert.ok(!admin.includes("glodiepeni@gmail.com"));
  assert.ok(admin.includes("ownerEmailForRedaction"));
  assert.ok(admin.includes("safeOwnerLabel"));
  assert.ok(!admin.includes("Connecté en tant que"));
  assert.ok(admin.includes("edukongo_platform_owner_check"));
  assert.ok(admin.includes('authApi(token,"/factors")'));
  assert.ok(admin.includes('factor_type:"totp"'));
  assert.ok(admin.includes('"/factors/"+encodeURIComponent(factorId)+"/challenge"'));
  assert.ok(admin.includes('"/factors/"+encodeURIComponent(factorId)+"/verify"'));
  assert.ok(admin.includes("challenge_id:challenge.id,code:digits"));
  assert.ok(admin.includes("if(!verified?.access_token)"));
  assert.ok(admin.includes("token=verified.access_token"));
  assert.ok(admin.includes("ownerEmailForRedaction=session.user?.email??email.value.trim()"));
  assert.ok(admin.includes("const safeOwnerLabel=value=>"));
  assert.ok(admin.includes("admin_emails)?s.admin_emails.map(safeOwnerLabel)"));
  assert.ok(admin.includes("safeOwnerValue(a.details??{})"));
  assert.ok(admin.includes("safeOwnerLabel(d.email||\"Compte\")"));
  assert.ok(admin.includes("ownerEmailForRedaction=\"\""));
});

test("l’annulation de l’enrôlement TOTP supprime le facteur non vérifié et ferme la session", () => {
  const adminStart = app.indexOf("function platformAdmin(container)");
  const adminEnd = app.indexOf("const launcherArt=", adminStart);
  const admin = app.slice(adminStart, adminEnd);
  assert.match(app, /method=body===undefined\?"GET":"POST"/);
  assert.match(admin, /authApi=\(accessToken,path,body,method\)=>cloudRequest/);
  assert.match(admin, /Annuler la configuration/);
  assert.match(admin, /\/factors\/"\+encodeURIComponent\(factorId\),undefined,"DELETE"/);
  assert.match(admin, /await authApi\(activeToken,"\/logout",\{\}\)/);
  assert.match(admin, /const failedToken=token;token="";ownerEmailForRedaction=""/);
});

const ownerMfaPatch = readFileSync(new URL("../supabase/patches/20261228_owner_mfa_enforcement_proposal.sql", import.meta.url), "utf8");
test("les RPC propriétaire exigent un compte autorisé confirmé et une session AAL2", () => {
  assert.ok(ownerMfaPatch.includes("auth.jwt()->>'aal'"));
  assert.ok(ownerMfaPatch.includes("= 'aal2'"));
  assert.ok(ownerMfaPatch.includes("edukongo_platform_owners"));
  assert.ok(ownerMfaPatch.includes("email_confirmed_at is not null"));
  assert.ok(!ownerMfaPatch.includes("glodiepeni@gmail.com"));
  assert.ok(ownerMfaPatch.includes("Administrateur propriétaire"));
  assert.ok(ownerMfaPatch.includes("actor_id = (select auth.uid())"));
});

const manualPaymentEdge = readFileSync(new URL("../supabase/functions/edukongo-manual-mtn/index.ts", import.meta.url), "utf8");
const otpPatch = readFileSync(new URL("../supabase/patches/20261227_manual_payment_otp_persistence_proposal.sql", import.meta.url), "utf8");
const emailFailurePatch = readFileSync(new URL("../supabase/patches/20261227_manual_payment_email_failure_proposal.sql", import.meta.url), "utf8");

test("la demande de paiement manuel transmet le forfait et sa durée explicite au RPC", () => {
  assert.match(manualPaymentEdge, /const planMonths = hasExplicitPlan \? Number\(body\.plan_months\) : null/);
  assert.match(manualPaymentEdge, /amount === 1600 && planMonths === 3/);
  assert.match(manualPaymentEdge, /amount === 2600 && planMonths === 12/);
  assert.match(manualPaymentEdge, /p_amount: amount,/);
  assert.match(manualPaymentEdge, /hasExplicitPlan/);
  assert.match(manualPaymentEdge, /\[1600, 2600, 4800, 5200\]\.includes\(amount\)/);
  assert.match(manualPaymentEdge, /hasExplicitPlan \? \{ \.\.\.paymentArgs, p_plan_months: planMonths \} : paymentArgs/);
  assert.match(app, /transaction_reference:manualReference\.value\.trim\(\),amount:Number\(manualPlan\.value\),plan_months:Number\(manualPlan\.value\)===2600\?12:3/);
});

test("un échec Resend clôture uniquement la demande OTP du compte connecté", () => {
  assert.match(manualPaymentEdge, /edukongo_manual_payment_email_failed/);
  assert.match(manualPaymentEdge, /AbortSignal\.timeout\(8000\)/);
  assert.match(emailFailurePatch, /created_by = auth\.uid\(\)/);
  assert.match(emailFailurePatch, /status = 'expired'/);
  assert.match(emailFailurePatch, /grant execute on function public\.edukongo_manual_payment_email_failed\(uuid\) to authenticated/i);
});

test("les échecs OTP sont renvoyés comme résultats structurés et non comme exceptions annulant l'UPDATE", () => {
  assert.match(otpPatch, /set otp_attempts = v_attempts/);
  assert.match(otpPatch, /status = case when v_attempts >= 5 then 'expired' else status end/);
  assert.match(otpPatch, /'incorrect_code'/);
  assert.match(otpPatch, /'too_many_attempts'/);
  assert.match(otpPatch, /'expired'/);
  assert.doesNotMatch(otpPatch, /raise exception 'Code incorrect'/i);
  assert.match(manualPaymentEdge, /result\?\.success !== true/);
  assert.match(manualPaymentEdge, /attempts_remaining/);
});

test("le succès OTP seul transmet la demande à la revue propriétaire", () => {
  assert.match(otpPatch, /'success', true,[\s\S]*?'status', 'pending_owner_review'/);
  assert.match(otpPatch, /created_by = auth\.uid\(\)/);
  assert.match(otpPatch, /for update/i);
});

const staffInviteEdge = readFileSync(new URL("../supabase/functions/edukongo-invite-staff/index.ts", import.meta.url), "utf8");

test("une invitation du personnel reste limitée aux rôles autorisés et à l'école du directeur", () => {
  assert.match(staffInviteEdge, /new Set\(\["Enseignant", "Surveillant", "Secrétaire", "Caissier"\]\)/);
  assert.match(staffInviteEdge, /\.eq\("school_id", schoolId\)[\s\S]*?\.eq\("user_id", auth\.user\.id\)/);
});

test("un échec d'enregistrement du rôle ne supprime pas un compte Auth potentiellement existant", () => {
  const roleErrorBlock = staffInviteEdge.slice(staffInviteEdge.indexOf("if (roleError)"), staffInviteEdge.indexOf("return reply(201"));
  assert.match(roleErrorBlock, /cleanup_required: true/);
  assert.match(roleErrorBlock, /Aucun compte n’a été supprimé/);
  assert.doesNotMatch(roleErrorBlock, /supabase\.auth\.admin\.deleteUser/);
  assert.doesNotMatch(roleErrorBlock, /invitation_cancelled: true/);
});

test("la fonction d'invitation ne contient qu'un import createClient et un point d'entrée Deno", () => {
  assert.equal([...staffInviteEdge.matchAll(/import\s+\{\s*createClient\s*\}/g)].length, 1);
  assert.match(staffInviteEdge, /^Deno\.serve\(/m);
  assert.doesNotMatch(staffInviteEdge, /withSupabase/);
});


const studentEdge = readFileSync(new URL("../supabase/functions/edukongo-create-student/index.ts", import.meta.url), "utf8");
const legacyToggleProposal = readFileSync(new URL("../supabase/patches/20261227_student_account_toggle_multischool_guard_proposal.sql", import.meta.url), "utf8");

test("la gestion des comptes élèves vérifie l'appartenance à l'école demandée avant toute action", () => {
  const membershipCheck = studentEdge.indexOf('.from("edukongo_school_admins")');
  const firstPrivilegedSchoolRead = studentEdge.indexOf('.from("edukongo_platform_school_controls")');
  assert.ok(membershipCheck >= 0 && firstPrivilegedSchoolRead > membershipCheck);
  assert.match(studentEdge, /\.eq\("school_id", schoolId\)\.eq\("user_id", auth\.user\.id\)\.maybeSingle\(\)/);
  assert.match(studentEdge, /\.eq\("school_id", schoolId\)\.eq\("student_id", studentId\)/);
});

test("la proposition pour l'ancienne RPC refuse les appartenances multi-écoles ambiguës", () => {
  assert.match(legacyToggleProposal, /count\(\*\)/i);
  assert.match(legacyToggleProposal, /membership_count > 1/);
  assert.match(legacyToggleProposal, /Sélection explicite de l’établissement requise/);
  const executableSql = legacyToggleProposal.replace(/--.*$/gm, "");
  assert.doesNotMatch(executableSql, /limit\s+1/i);
});


test("la connexion propriétaire ne révèle aucun indice sur son identifiant", () => {
  const adminStart = app.indexOf("function platformAdmin(container)");
  const adminEnd = app.indexOf("const launcherArt=", adminStart);
  assert.ok(adminStart >= 0 && adminEnd > adminStart);
  const admin = app.slice(adminStart, adminEnd);
  assert.doesNotMatch(admin, /glodiepeni@gmail\.com/i);
  assert.match(admin, /let ownerEmailForRedaction=""/);
  assert.match(admin, /const safeOwnerLabel=value=>/);
  assert.match(admin, /const safeOwnerValue=value=>/);
  assert.match(admin, /value\.replace\(new RegExp\(escaped,"gi"\)/);
  assert.match(admin, /notify\("Accès directeur accordé à "\+safeOwnerLabel\(target\)/);
  assert.match(admin, /Retirer "\+safeOwnerLabel\(mail\)/);
  assert.match(admin, /safeOwnerLabel\(e\.message\)/);
  assert.match(admin, /email\.value="";token=session\.access_token/);
  assert.doesNotMatch(admin, /Connecté en tant que/);
  assert.match(admin, /edukongo_platform_owner_check/);
  assert.match(admin, /Saisissez les identifiants du compte propriétaire autorisé/);
  assert.ok(app.includes('placeholder:"Adresse de connexion"'));
  assert.doesNotMatch(admin, /(?:value|defaultValue):\s*["'][^"']+@[^"']+["']/i);
});
