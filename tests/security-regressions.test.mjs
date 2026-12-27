import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const callback = readFileSync(new URL("../supabase/functions/edukongo-openpay-callback/index.ts", import.meta.url), "utf8");
const callbackValidation = readFileSync(new URL("../supabase/functions/edukongo-openpay-callback/validation.ts", import.meta.url), "utf8");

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

test("la description de connexion propriétaire ne révèle pas l'adresse e-mail", () => {
  assert.match(app, /Saisissez les identifiants du compte propriétaire autorisé/);
  assert.doesNotMatch(app, /L’adresse "\+ownerEmail\+" est préremplie/);
  assert.match(app, /email\.value\.trim\(\)\.toLowerCase\(\)!==ownerEmail/);
  assert.match(app, /edukongo_platform_owner_check/);
});

const manualPaymentEdge = readFileSync(new URL("../supabase/functions/edukongo-manual-mtn/index.ts", import.meta.url), "utf8");
const otpPatch = readFileSync(new URL("../supabase/patches/20261227_manual_payment_otp_persistence_proposal.sql", import.meta.url), "utf8");
const emailFailurePatch = readFileSync(new URL("../supabase/patches/20261227_manual_payment_email_failure_proposal.sql", import.meta.url), "utf8");

test("la demande de paiement manuel transmet le montant choisi au RPC", () => {
  assert.match(manualPaymentEdge, /p_amount: amount/);
  assert.match(manualPaymentEdge, /\[2600, 5200\]\.includes\(amount\)/);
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

test("un échec d'enregistrement du rôle déclenche une compensation de l'invitation", () => {
  const roleErrorBlock = staffInviteEdge.slice(staffInviteEdge.indexOf("if (roleError)"), staffInviteEdge.indexOf("return reply(201"));
  assert.match(roleErrorBlock, /supabase\.auth\.admin\.deleteUser\(invitation\.user\.id\)/);
  assert.match(roleErrorBlock, /cleanup_required: true/);
  assert.match(roleErrorBlock, /invitation_cancelled: true/);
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
