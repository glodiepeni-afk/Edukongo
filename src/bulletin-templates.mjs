const SECTORS = new Set(["general", "technical", "mixed"]);
const AUTHORITY_STATUSES = new Set([
  "verified_official",
  "official_sample",
  "institution_example",
  "unverified"
]);
const COLUMN_KEYS = new Set([
  "subject", "homework", "composition", "average", "coefficient",
  "weightedAverage", "rank", "appreciation", "teacher"
]);

export function validateBulletinTemplate(template) {
  if (!template || typeof template !== "object" || Array.isArray(template)) {
    throw new TypeError("Le modèle de bulletin doit être un objet.");
  }
  if (typeof template.id !== "string" || !template.id.trim()) {
    throw new TypeError("Le modèle doit avoir un identifiant.");
  }
  if (typeof template.countryCode !== "string" || !/^[A-Z]{2}$/.test(template.countryCode)) {
    throw new TypeError("Le code pays doit comporter deux lettres majuscules.");
  }
  if (!SECTORS.has(template.sector)) {
    throw new TypeError("Le secteur doit être général, technique ou mixte.");
  }
  if (!Array.isArray(template.cycles) || template.cycles.length === 0
      || template.cycles.some(value => typeof value !== "string" || !value.trim())) {
    throw new TypeError("Au moins un cycle doit être défini.");
  }
  if (!Array.isArray(template.periods) || template.periods.length === 0
      || template.periods.some(value => typeof value !== "string" || !value.trim())) {
    throw new TypeError("Au moins une période doit être définie.");
  }
  if (!Array.isArray(template.columns) || !template.columns.includes("subject")
      || template.columns.some(column => !COLUMN_KEYS.has(column))) {
    throw new TypeError("Les colonnes doivent utiliser les champs autorisés et inclure la matière.");
  }
  if (!AUTHORITY_STATUSES.has(template.authorityStatus)) {
    throw new TypeError("Le statut documentaire du modèle est invalide.");
  }
  if (!template.source || typeof template.source !== "object"
      || typeof template.source.url !== "string" || !/^https:\/\//.test(template.source.url)) {
    throw new TypeError("Une source documentaire HTTPS doit être renseignée.");
  }
  if (template.authorityStatus === "verified_official"
      && (!template.verifiedBy || !template.verifiedAt)) {
    throw new TypeError("Un modèle officiel vérifié doit indiquer qui l'a vérifié et à quelle date.");
  }
  return true;
}

export function isVerifiedOfficialTemplate(template) {
  validateBulletinTemplate(template);
  return template.authorityStatus === "verified_official"
    && typeof template.verifiedBy === "string" && template.verifiedBy.trim().length > 0
    && typeof template.verifiedAt === "string" && !Number.isNaN(Date.parse(template.verifiedAt));
}

/**
 * Résout uniquement une correspondance exacte pays/secteur/cycle/période.
 * Aucun modèle d'un pays voisin n'est utilisé en remplacement.
 */
export function resolveBulletinTemplate(templates, {
  countryCode,
  sector,
  cycle,
  period
} = {}) {
  if (!Array.isArray(templates)) throw new TypeError("Le catalogue doit être un tableau.");
  if (![countryCode, sector, cycle, period].every(value => typeof value === "string" && value.trim())) {
    throw new TypeError("Le pays, le secteur, le cycle et la période sont requis.");
  }
  const matches = templates.filter(template => {
    validateBulletinTemplate(template);
    return template.countryCode === countryCode
      && template.sector === sector
      && template.cycles.includes(cycle)
      && template.periods.includes(period);
  });
  if (matches.length === 0) return null;
  const official = matches.filter(isVerifiedOfficialTemplate);
  if (official.length === 1) return official[0];
  if (official.length > 1 || matches.length > 1) return null;
  return matches[0];
}
