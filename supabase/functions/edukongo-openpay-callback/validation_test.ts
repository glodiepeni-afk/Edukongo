import {
  isValidTimestamp,
  parseXafAmount,
  isVerifiedPayment,
} from "./validation.ts";

Deno.test("timestamp: accepte un Unix timestamp récent en secondes", () => {
  if (!isValidTimestamp("1798400000", 1798400000)) throw new Error("timestamp valide refusé");
});
Deno.test("timestamp: refuse les formats invalides et les rejeux trop anciens", () => {
  for (const value of ["", "1.5", "-1", "abc", "\\\\d+"]) {
    if (isValidTimestamp(value, 1798400000)) throw new Error("timestamp invalide accepté: " + value);
  }
  if (isValidTimestamp("1798399699", 1798400000)) throw new Error("timestamp trop ancien accepté");
});
Deno.test("montant XAF: accepte uniquement les entiers positifs sûrs", () => {
  if (parseXafAmount("2600") !== 2600) throw new Error("montant valide refusé");
  for (const value of ["2600.5", "-1", "", "Infinity", "9007199254740992", null]) {
    if (parseXafAmount(value) !== null) throw new Error("montant invalide accepté: " + value);
  }
});
Deno.test("transaction: exige type, devise, opérateur et statut documentés", () => {
  const valid = {
    reference: "PTXN-TEST-001", type: "payment", currency: "XAF",
    provider: "MTN", status: "success", amount: "2600",
  };
  if (!isVerifiedPayment(valid)) throw new Error("transaction valide refusée");
  for (const invalid of [
    { ...valid, type: "scheduled_cashout" },
    { ...valid, currency: "USD" },
    { ...valid, provider: "UNKNOWN" },
    { ...valid, status: "approved" },
    { ...valid, amount: "2600.5" },
  ]) {
    if (isVerifiedPayment(invalid)) throw new Error("transaction invalide acceptée");
  }
});
