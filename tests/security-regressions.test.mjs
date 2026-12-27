import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const callback = readFileSync(new URL("../supabase/functions/edukongo-openpay-callback/index.ts", import.meta.url), "utf8");

test("le callback accepte un horodatage numérique et rejette un format non numérique", () => {
  const match = callback.match(/if \(!\/(.*?)\/\.test\(timestamp\)/);
  assert.ok(match, "Contrôle de l'horodatage introuvable");
  const timestampPattern = new RegExp(match[1]);
  assert.equal(timestampPattern.test("1798286790"), true);
  assert.equal(timestampPattern.test("not-a-timestamp"), false);
});

test("la signature fournie est vérifiée avant toute validation OpenPay", () => {
  const signatureCheck = callback.indexOf("constantTimeEqual(signature, expected)");
  const serverVerify = callback.indexOf("api.openpay-cg.com/v1/transaction/status/");
  assert.ok(signatureCheck >= 0 && serverVerify > signatureCheck);
});

test("le callback exige une référence OpenPay identique et un montant positif", () => {
  assert.match(callback, /verified\.reference !== payload\.reference/);
  assert.match(callback, /!Number\.isSafeInteger\(amount\) \|\| amount <= 0/);
  assert.match(callback, /edukongo_payment_apply_callback/);
});

const app = readFileSync(new URL("../index.html", import.meta.url), "utf8");

test("la description de connexion propriétaire ne révèle pas l'adresse e-mail", () => {
  assert.match(app, /Saisissez les identifiants du compte propriétaire autorisé/);
  assert.doesNotMatch(app, /L’adresse "\+ownerEmail\+" est préremplie/);
  assert.match(app, /email\.value\.trim\(\)\.toLowerCase\(\)!==ownerEmail/);
  assert.match(app, /edukongo_platform_owner_check/);
});
