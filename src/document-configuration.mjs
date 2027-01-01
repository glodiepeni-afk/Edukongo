const BULLETIN_PRESETS = [
  { id: "bulletin-trimestriel", label: "Bulletin trimestriel", period: "trimestre", sections: ["identity","grades","summary","attendance","council","signatures"] },
  { id: "bulletin-semestriel", label: "Bulletin semestriel", period: "semestre", sections: ["identity","grades","summary","attendance","council","signatures"] },
  { id: "bulletin-annuel", label: "Bulletin annuel", period: "annee", sections: ["identity","grades","summary","attendance","council","signatures"] },
  { id: "releve-continu", label: "Relevé de contrôle continu", period: "periode", sections: ["identity","grades","summary","teacherNotes","signatures"] },
  { id: "releve-examen", label: "Relevé d'examen", period: "session", sections: ["identity","examResults","summary","jury","signatures"] },
  { id: "bulletin-technique", label: "Bulletin technique et professionnel", period: "periode", sections: ["identity","generalSubjects","professionalSubjects","practicalWork","internship","summary","council","signatures"] }
];

const RECEIPT_PRESETS = [
  { id: "recu-simple", label: "Reçu de paiement", purpose: "payment", sections: ["school","receiptNumber","payer","student","payment","amount","signatures"] },
  { id: "recu-partiel", label: "Reçu de paiement partiel", purpose: "partial_payment", sections: ["school","receiptNumber","payer","student","payment","amount","paidTotal","balance","signatures"] },
  { id: "quittance-solde", label: "Quittance de solde", purpose: "settlement", sections: ["school","receiptNumber","payer","student","fees","paidTotal","settlementStatus","signatures"] },
  { id: "recu-inscription", label: "Reçu d'inscription", purpose: "enrollment", sections: ["school","receiptNumber","payer","student","schoolYear","fees","amount","signatures"] },
  { id: "recu-echeance", label: "Reçu d'échéance", purpose: "installment", sections: ["school","receiptNumber","payer","student","dueDate","fees","amount","balance","signatures"] },
  { id: "historique-paiements", label: "État récapitulatif des paiements", purpose: "statement", sections: ["school","student","schoolYear","fees","payments","paidTotal","balance"] }
];

const BULLETIN_FIELDS = new Set(["subject","homework","composition","average","coefficient","weightedAverage","rank","appreciation","teacher","competency","practical","exam"]);
const RECEIPT_FIELDS = new Set(["receiptNumber","date","payer","student","class","schoolYear","feeLabel","amount","amountWords","currency","method","transactionReference","paidBefore","paidTotal","balance","status","cashier","signatures"]);
const SECTION_SETS = {
  bulletin: new Set(["identity","grades","summary","attendance","council","signatures","teacherNotes","examResults","jury","generalSubjects","professionalSubjects","practicalWork","internship"]),
  receipt: new Set(["school","receiptNumber","payer","student","payment","amount","paidTotal","balance","signatures","settlementStatus","fees","schoolYear","dueDate","payments"])
};

function copy(value) { return JSON.parse(JSON.stringify(value)); }

function validateCommon(config, kind) {
  if (!config || typeof config !== "object" || Array.isArray(config)) throw new TypeError("Une configuration de document est requise.");
  const allowedKeys = new Set(["kind", "id", "label", "footer", "sections", "fields", "labels", "style", "presetId", "version"]);
  if (Object.keys(config).some(key => !allowedKeys.has(key))) throw new TypeError("La configuration contient une propriété inconnue.");
  if (config.kind !== kind) throw new TypeError("Le type de document ne correspond pas à la configuration.");
  if (!Number.isInteger(config.version) || config.version < 1) throw new TypeError("La version du modèle est invalide.");
  if (typeof config.presetId !== "string" || !listDocumentPresets(kind).some(preset => preset.id === config.presetId)) {
    throw new TypeError("Le modèle d'origine est invalide.");
  }
  if (typeof config.id !== "string" || !/^[a-z0-9][a-z0-9-]{2,63}$/.test(config.id)) throw new TypeError("Identifiant de modèle invalide.");
  if (typeof config.label !== "string" || !config.label.trim() || config.label.length > 120) throw new TypeError("Le nom du modèle est obligatoire et limité à 120 caractères.");
  if (config.footer !== undefined && (typeof config.footer !== "string" || config.footer.length > 500)) throw new TypeError("Le pied de page doit être un texte de 500 caractères maximum.");
  if (!Array.isArray(config.sections) || config.sections.length === 0 || config.sections.some(x => !SECTION_SETS[kind].has(x)) || new Set(config.sections).size !== config.sections.length) throw new TypeError("Les rubriques du document sont invalides.");
  if (!config.fields || typeof config.fields !== "object" || Array.isArray(config.fields)) throw new TypeError("Les champs du document doivent être configurés.");
  const allowed = kind === "bulletin" ? BULLETIN_FIELDS : RECEIPT_FIELDS;
  for (const [key, enabled] of Object.entries(config.fields)) {
    if (!allowed.has(key) || typeof enabled !== "boolean") throw new TypeError("Un champ ou son état est invalide.");
  }
  if (config.labels !== undefined) {
    if (!config.labels || typeof config.labels !== "object" || Array.isArray(config.labels)
      || Object.entries(config.labels).some(([key, value]) => !allowed.has(key) || typeof value !== "string" || value.length > 80)) {
      throw new TypeError("Les libellés personnalisés sont invalides.");
    }
  }
  if (config.style !== undefined) {
    if (!config.style || typeof config.style !== "object" || Array.isArray(config.style)) {
      throw new TypeError("Le style doit être un objet.");
    }
    for (const [key, value] of Object.entries(config.style)) {
      if (key === "orientation") {
        if (!["portrait", "landscape"].includes(value)) throw new TypeError("L'orientation du document est invalide.");
      } else if (key === "showLogo" || key === "showBorder") {
        if (typeof value !== "boolean") throw new TypeError("Une option visuelle doit être booléenne.");
      } else {
        throw new TypeError("Une option de style n'est pas autorisée.");
      }
    }
  }
  return true;
}

export function listDocumentPresets(kind) {
  if (kind === "bulletin") return copy(BULLETIN_PRESETS);
  if (kind === "receipt") return copy(RECEIPT_PRESETS);
  throw new TypeError("Le document doit être un bulletin ou un reçu.");
}

export function createDocumentConfiguration(kind, presetId, overrides = {}) {
  const presets = listDocumentPresets(kind);
  const preset = presets.find(item => item.id === presetId);
  if (!preset) throw new RangeError("Ce modèle proposé n'existe pas.");
  const defaults = kind === "bulletin"
    ? { subject: true, homework: true, composition: true, average: true, coefficient: true, weightedAverage: true, rank: false, appreciation: true, teacher: false, competency: false, practical: false, exam: false }
    : { receiptNumber: true, date: true, payer: true, student: true, class: true, schoolYear: true, feeLabel: true, amount: true, amountWords: true, currency: true, method: true, transactionReference: false, paidBefore: false, paidTotal: true, balance: true, status: true, cashier: true, signatures: true };
  const config = {
    kind, id: preset.id, label: preset.label, footer: "", sections: preset.sections,
    fields: defaults, labels: {}, style: { orientation: "portrait", showLogo: true, showBorder: true },
    presetId: preset.id, version: 1, ...copy(overrides)
  };
  validateCommon(config, kind);
  return config;
}

export function validateDocumentConfiguration(config) {
  if (config?.kind !== "bulletin" && config?.kind !== "receipt") throw new TypeError("Type de document inconnu.");
  return validateCommon(config, config.kind);
}

/** Retourne une nouvelle configuration ; l'objet initial n'est jamais muté. */
export function updateDocumentConfiguration(config, changes = {}) {
  validateDocumentConfiguration(config);
  if (!changes || typeof changes !== "object" || Array.isArray(changes)) throw new TypeError("Les modifications doivent être un objet.");
  const editableKeys = new Set(["label", "footer", "sections", "fields", "labels", "style"]);
  if (Object.keys(changes).some(key => !editableKeys.has(key))) {
    throw new TypeError("L'identité et la version du modèle ne sont pas modifiables directement.");
  }
  const next = {
    ...copy(config),
    ...copy(changes),
    version: config.version + 1,
    fields: { ...copy(config.fields), ...(changes.fields ? copy(changes.fields) : {}) },
    labels: { ...copy(config.labels || {}), ...(changes.labels ? copy(changes.labels) : {}) },
    style: { ...copy(config.style || {}), ...(changes.style ? copy(changes.style) : {}) }
  };
  validateDocumentConfiguration(next);
  return next;
}

export function getEnabledDocumentFields(config) {
  validateDocumentConfiguration(config);
  return Object.entries(config.fields).filter(([, enabled]) => enabled).map(([field]) => field);
}
