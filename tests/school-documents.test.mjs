import test from "node:test";
import assert from "node:assert/strict";
import {
  calculateWeightedAverage,
  summarizeBulletin,
  buildReceiptDocument
} from "../src/school-documents.mjs";

test("la moyenne pondérée respecte les poids configurés", () => {
  assert.deepEqual(
    calculateWeightedAverage({
      scores: [{ value: 12, weight: 1 }, { value: 16, weight: 3 }]
    }),
    { value: 15, complete: true, totalWeight: 4 }
  );
});

test("une note absente ne devient jamais un zéro", () => {
  assert.deepEqual(
    calculateWeightedAverage({
      scores: [{ value: 14, weight: 1 }, { value: "", weight: 1 }]
    }),
    { value: null, complete: false, totalWeight: null }
  );
});

test("les notes et poids invalides sont rejetés", () => {
  assert.throws(() => calculateWeightedAverage({
    scores: [{ value: 21, weight: 1 }]
  }), RangeError);
  assert.throws(() => calculateWeightedAverage({
    scores: [{ value: 10, weight: 0 }]
  }), RangeError);
});

test("la moyenne générale utilise les coefficients sans arrondi intermédiaire", () => {
  const result = summarizeBulletin({
    subjects: [
      { average: 12.5, coefficient: 2 },
      { average: 15, coefficient: 3 }
    ]
  });
  assert.equal(result.average, 14);
  assert.equal(result.complete, true);
  assert.equal(result.coefficientTotal, 5);
});

test("un bulletin incomplet ne publie pas de moyenne générale", () => {
  const result = summarizeBulletin({
    subjects: [
      { average: 14, coefficient: 2 },
      { average: null, coefficient: 1 }
    ]
  });
  assert.equal(result.average, null);
  assert.equal(result.complete, false);
});

test("aucune décision de passage n'est déduite automatiquement", () => {
  const result = summarizeBulletin({
    subjects: [{ average: 19, coefficient: 4 }]
  });
  assert.equal(result.decision, "À statuer");
  assert.equal(summarizeBulletin({
    subjects: [{ average: 5 }],
    decision: "Admis après délibération"
  }).decision, "Admis après délibération");
});

test("les matières explicitement dispensées sont exclues du calcul", () => {
  const result = summarizeBulletin({
    subjects: [
      { average: 10, coefficient: 1 },
      { average: null, exempt: true }
    ]
  });
  assert.equal(result.average, 10);
  assert.equal(result.complete, true);
  assert.equal(result.subjectCount, 1);
});

test("un reçu sans confirmation et numéro serveur reste provisoire et ne gonfle pas le cumul", () => {
  const receipt = buildReceiptDocument({
    payment: { amount: 5000, status: "pending", receiptNumber: "TEMP-0001", motif: "Scolarité", date: "2026-12-29" },
    student: { name: "Élève A", cls: "3e" },
    school: "École test",
    amountDue: 15000,
    paidBefore: 2000
  });
  assert.equal(receipt.receiptNumber, null);
  assert.equal(receipt.issueStatus, "pending");
  assert.equal(receipt.isConfirmed, false);
  assert.equal(receipt.isQuittance, false);
  assert.equal(receipt.paidTotal, 2000);
  assert.equal(receipt.balance, 13000);
  assert.equal(receipt.currency, "XAF");
});

test("un reçu confirmé avec numéro serveur peut constituer une quittance", () => {
  const receipt = buildReceiptDocument({
    payment: {
      amount: 5000,
      status: "confirmed",
      receiptNumber: "EKO-2026-00042",
      currency: "CDF",
      payerName: "Parent A",
      method: "Mobile Money"
    },
    student: { name: "Élève B", cls: "2e" },
    school: "École test",
    amountDue: 15000,
    paidBefore: 10000
  });
  assert.equal(receipt.isConfirmed, true);
  assert.equal(receipt.isQuittance, true);
  assert.equal(receipt.currency, "CDF");
  assert.equal(receipt.balance, 0);
});

test("un paiement confirmé sans numéro serveur n'est pas présenté comme reçu officiel", () => {
  const receipt = buildReceiptDocument({
    payment: { amount: 1000, status: "confirmed" }
  });
  assert.equal(receipt.isConfirmed, false);
  assert.equal(receipt.receiptNumber, null);
  assert.equal(receipt.paidTotal, 1000);
});

test("un paiement annulé ne produit jamais une quittance ni un cumul encaissé", () => {
  const receipt = buildReceiptDocument({
    payment: {
      amount: 1000,
      status: "cancelled",
      receiptNumber: "EKO-2026-00043"
    },
    amountDue: 1000
  });
  assert.equal(receipt.isConfirmed, false);
  assert.equal(receipt.isQuittance, false);
  assert.equal(receipt.receiptNumber, null);
  assert.equal(receipt.paidTotal, 0);
  assert.equal(receipt.balance, 1000);
});

test("les montants nuls, négatifs et les soldes incohérents sont rejetés", () => {
  assert.throws(() => buildReceiptDocument({
    payment: { amount: 0 }
  }), RangeError);
  assert.throws(() => buildReceiptDocument({
    payment: { amount: "10" }
  }), RangeError);
  assert.throws(() => buildReceiptDocument({
    payment: { amount: 10 },
    paidBefore: -1
  }), RangeError);
  assert.throws(() => buildReceiptDocument({
    payment: { amount: 10 },
    amountDue: -5
  }), RangeError);
});

test("un poids invalide est rejeté même si la note est absente", () => {
  assert.throws(() => calculateWeightedAverage({
    scores: [{ value: null, weight: 0 }]
  }), RangeError);
  assert.throws(() => summarizeBulletin({
    subjects: [{ average: null, coefficient: 0 }]
  }), RangeError);
});

test("un trop-perçu reste visible et ne devient pas une quittance de solde exacte", () => {
  const receipt = buildReceiptDocument({
    payment: { amount: 7000, status: "confirmed", receiptNumber: "EKO-2026-00044" },
    amountDue: 15000,
    paidBefore: 10000
  });
  assert.equal(receipt.balance, 0);
  assert.equal(receipt.overpayment, 2000);
  assert.equal(receipt.isQuittance, false);
});

test("une note manquante ne masque pas un poids invalide dans une évaluation suivante", () => {
  assert.throws(() => calculateWeightedAverage({
    scores: [
      { value: null, weight: 1 },
      { value: 12, weight: 0 }
    ]
  }), RangeError);
});


test("la moyenne générale respecte une échelle de notation configurable", () => {
  const result = summarizeBulletin({
    scale: 100,
    subjects: [{ average: 85, coefficient: 2 }, { average: 95, coefficient: 1 }]
  });
  assert.equal(result.average, 88.33);
  assert.equal(result.complete, true);
  assert.throws(() => summarizeBulletin({
    scale: 100,
    subjects: [{ average: 101 }]
  }), RangeError);
});

test("le statut de dispense doit être explicite et booléen", () => {
  assert.throws(() => summarizeBulletin({
    subjects: [{ average: 12, exempt: "oui" }]
  }), TypeError);
});

test("un bulletin sans matière normalise aussi la décision du conseil", () => {
  assert.equal(summarizeBulletin({
    subjects: [],
    decision: "  À délibérer  "
  }).decision, "À délibérer");
  assert.equal(summarizeBulletin({
    subjects: [],
    decision: { status: "admis" }
  }).decision, "À statuer");
});
