const finite = value => typeof value === "number" && Number.isFinite(value);
const roundTo = (value, precision) => {
  const factor = 10 ** precision;
  return Math.round((value + Number.EPSILON) * factor) / factor;
};

function validatePrecision(precision) {
  if (!Number.isInteger(precision) || precision < 0 || precision > 6) {
    throw new RangeError("La précision doit être un entier compris entre 0 et 6.");
  }
}

/**
 * Calcule une moyenne pondérée sans transformer une note absente en zéro.
 * Chaque élément est { value, weight }. Une valeur null/undefined/"" rend
 * le résultat incomplet, sauf si l'appelant l'a explicitement retirée.
 */
export function calculateWeightedAverage({
  scores,
  scale = 20,
  precision = 2
} = {}) {
  validatePrecision(precision);
  if (!Array.isArray(scores) || scores.length === 0) {
    throw new TypeError("Au moins une évaluation est nécessaire.");
  }
  if (!finite(scale) || scale <= 0) {
    throw new RangeError("L'échelle de notation doit être positive.");
  }

  let weightedTotal = 0;
  let totalWeight = 0;
  let complete = true;
  for (const score of scores) {
    if (!score || typeof score !== "object") {
      throw new TypeError("Chaque évaluation doit préciser une note et un poids.");
    }
    const { value, weight = 1 } = score;
    if (!finite(weight) || weight <= 0) {
      throw new RangeError("Chaque poids doit être un nombre strictement positif.");
    }
    if (value === null || value === undefined || value === "") {
      complete = false;
      continue;
    }
    if (!finite(value) || value < 0 || value > scale) {
      throw new RangeError(`Chaque note doit être comprise entre 0 et ${scale}.`);
    }
    weightedTotal += value * weight;
    totalWeight += weight;
  }

  if (!complete) return { value: null, complete: false, totalWeight: null };
  return {
    value: roundTo(weightedTotal / totalWeight, precision),
    complete: true,
    totalWeight
  };
}

/**
 * Produit une synthèse de bulletin à partir de moyennes déjà calculées.
 * Aucun rang, mention ou passage de classe n'est inventé.
 */
export function summarizeBulletin({
  subjects,
  scale = 20,
  precision = 2,
  decision = null
} = {}) {
  validatePrecision(precision);
  if (!finite(scale) || scale <= 0) {
    throw new RangeError("L'échelle de notation doit être positive.");
  }
  const normalizedDecision = typeof decision === "string" && decision.trim()
    ? decision.trim()
    : "À statuer";
  if (!Array.isArray(subjects) || subjects.length === 0) {
    return {
      average: null,
      complete: false,
      subjectCount: 0,
      coefficientTotal: 0,
      decision: normalizedDecision
    };
  }

  let weightedTotal = 0;
  let coefficientTotal = 0;
  let complete = true;

  for (const subject of subjects) {
    if (!subject || typeof subject !== "object") {
      throw new TypeError("Chaque matière doit être un objet.");
    }
    const { average, coefficient = 1, exempt = false } = subject;
    if (typeof exempt !== "boolean") {
      throw new TypeError("Le statut de dispense doit être booléen.");
    }
    if (exempt) continue;
    if (!finite(coefficient) || coefficient <= 0) {
      throw new RangeError("Le coefficient doit être strictement positif.");
    }
    if (average === null || average === undefined || average === "") {
      complete = false;
      continue;
    }
    if (!finite(average) || average < 0 || average > scale) {
      throw new RangeError(`La moyenne d'une matière doit être comprise entre 0 et ${scale}.`);
    }
    weightedTotal += average * coefficient;
    coefficientTotal += coefficient;
  }

  const average = complete && coefficientTotal > 0
    ? roundTo(weightedTotal / coefficientTotal, precision)
    : null;

  return {
    average,
    complete: complete && coefficientTotal > 0,
    subjectCount: subjects.filter(subject => !subject?.exempt).length,
    coefficientTotal,
    decision: normalizedDecision
  };
}

/**
 * Prépare les données d'affichage d'un reçu à partir d'un paiement existant.
 * Cette fonction ne crée ni paiement, ni numéro, ni confirmation serveur.
 * Seuls les paiements confirmés sont ajoutés au cumul payé.
 */
export function buildReceiptDocument({
  payment,
  student,
  school,
  amountDue = null,
  paidBefore = 0
} = {}) {
  if (!payment || typeof payment !== "object") {
    throw new TypeError("Un paiement existant est requis.");
  }
  const amount = payment.amount;
  if (!finite(amount) || amount <= 0) {
    throw new RangeError("Le montant encaissé doit être strictement positif.");
  }
  if (!finite(paidBefore) || paidBefore < 0) {
    throw new RangeError("Le cumul payé antérieurement est invalide.");
  }
  if (amountDue !== null && (!finite(amountDue) || amountDue < 0)) {
    throw new RangeError("Le montant exigible est invalide.");
  }

  const status = ["pending", "confirmed", "cancelled"].includes(payment.status)
    ? payment.status
    : "pending";
  const currency = typeof payment.currency === "string" && payment.currency.trim()
    ? payment.currency.trim().toUpperCase()
    : "XAF";
  const confirmedAmount = status === "confirmed" ? amount : 0;
  const paidTotal = roundTo(paidBefore + confirmedAmount, 2);
  const balance = amountDue === null
    ? null
    : roundTo(Math.max(0, amountDue - paidTotal), 2);
  const overpayment = amountDue === null
    ? null
    : roundTo(Math.max(0, paidTotal - amountDue), 2);
  const hasServerNumber = status === "confirmed"
    && typeof payment.receiptNumber === "string"
    && payment.receiptNumber.trim().length > 0;

  return {
    receiptNumber: hasServerNumber ? payment.receiptNumber.trim() : null,
    issueStatus: status,
    isConfirmed: hasServerNumber,
    isQuittance: hasServerNumber
      && amountDue !== null && balance === 0 && overpayment === 0,
    amount,
    currency,
    paidBefore: roundTo(paidBefore, 2),
    paidTotal,
    amountDue,
    balance,
    overpayment,
    studentName: typeof student?.name === "string" ? student.name : "",
    studentClass: typeof student?.cls === "string" ? student.cls : "",
    schoolName: typeof school === "string" ? school : "",
    payerName: typeof payment.payerName === "string" ? payment.payerName : "",
    method: typeof payment.method === "string" ? payment.method : "",
    transactionReference: typeof payment.transactionReference === "string"
      ? payment.transactionReference
      : "",
    motif: typeof payment.motif === "string" ? payment.motif : "",
    date: typeof payment.date === "string" ? payment.date : ""
  };
}
