import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const callback = readFileSync(new URL("../supabase/functions/edukongo-openpay-callback/index.ts", import.meta.url), "utf8");
const applySql = readFileSync(new URL("../supabase/migrations/20261227023952_preserve_legacy_quarterly_payment.sql", import.meta.url), "utf8");

test("le callback accepte un horodatage numérique et rejette un format non numérique", () => {
  const match = callback.match(/if \(!\/(.*?)\/\.test\(timestamp\)/);
  assert.ok(match, "Contrôle de l'horodatage introuvable");
  const timestampPattern = new RegExp(match[1]);
  assert.equal(timestampPattern.test("1798286790"), true);
  assert.equal(timestampPattern.test("not-a-timestamp"), false);
});

test("la signature est vérifiée avant toute validation OpenPay", () => {
  const signatureCheck = callback.indexOf("constantTimeEqual(signature, expected)");
  const serverVerify = callback.indexOf("api.openpay-cg.com/v1/transaction/status/");
  assert.ok(signatureCheck >= 0 && serverVerify > signatureCheck);
});

test("l'application du paiement contrôle référence, montant et opérateur", () => {
  assert.match(applySql, /openpay_reference\s*=\s*p_reference/);
  assert.match(applySql, /p_amount\s*<>\s*v_order\.amount/);
  assert.match(applySql, /p_provider\s*<>\s*v_order\.provider/);
});

test("un paiement déjà réussi ne réactive pas et ne prolonge pas une deuxième fois", () => {
  assert.match(applySql, /IF\s+v_order\.status\s*<>\s*'success'\s+THEN/i);
});
