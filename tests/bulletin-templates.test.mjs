import test from "node:test";
import assert from "node:assert/strict";
import {
  validateBulletinTemplate,
  isVerifiedOfficialTemplate,
  resolveBulletinTemplate
} from "../src/bulletin-templates.mjs";

const sample = overrides => ({
  id: "sn-secondary-semester-example",
  countryCode: "SN",
  sector: "general",
  cycles: ["collège"],
  periods: ["semestre"],
  columns: ["subject", "homework", "composition", "average", "coefficient", "weightedAverage", "rank", "appreciation"],
  authorityStatus: "official_sample",
  source: { url: "https://planete.education.sn/example.pdf" },
  ...overrides
});

test("un modèle doit avoir un pays, secteur, cycle, période et source", () => {
  assert.equal(validateBulletinTemplate(sample({})), true);
  assert.throws(() => validateBulletinTemplate(sample({ countryCode: "SEN" })), TypeError);
  assert.throws(() => validateBulletinTemplate(sample({ sector: "unknown" })), TypeError);
  assert.throws(() => validateBulletinTemplate(sample({ columns: ["average"] })), TypeError);
  assert.throws(() => validateBulletinTemplate(sample({ source: { url: "http://example.org" } })), TypeError);
});

test("un exemple officiel publié n'est pas automatiquement déclaré homologué", () => {
  assert.equal(isVerifiedOfficialTemplate(sample({})), false);
});

test("le statut officiel exige une validation nominative et datée", () => {
  assert.throws(() => validateBulletinTemplate(sample({ authorityStatus: "verified_official" })), TypeError);
  const verified = sample({
    authorityStatus: "verified_official",
    verifiedBy: "service documentaire",
    verifiedAt: "2026-12-29T10:00:00Z"
  });
  assert.equal(isVerifiedOfficialTemplate(verified), true);
});

test("la résolution exige une correspondance exacte sans emprunter le modèle d'un autre pays", () => {
  const congo = sample({ id: "cg", countryCode: "CG", periods: ["trimestre"] });
  const senegal = sample({ id: "sn", countryCode: "SN" });
  assert.equal(resolveBulletinTemplate([congo, senegal], {
    countryCode: "CG", sector: "general", cycle: "collège", period: "semestre"
  }), null);
  assert.equal(resolveBulletinTemplate([congo, senegal], {
    countryCode: "SN", sector: "general", cycle: "collège", period: "semestre"
  }).id, "sn");
});

test("les correspondances multiples non vérifiées restent ambiguës", () => {
  const a = sample({ id: "a" });
  const b = sample({ id: "b" });
  assert.equal(resolveBulletinTemplate([a, b], {
    countryCode: "SN", sector: "general", cycle: "collège", period: "semestre"
  }), null);
});

test("un modèle vérifié unique est prioritaire sur un exemple", () => {
  const example = sample({ id: "example" });
  const official = sample({
    id: "official",
    authorityStatus: "verified_official",
    verifiedBy: "commission de validation",
    verifiedAt: "2026-12-29"
  });
  assert.equal(resolveBulletinTemplate([example, official], {
    countryCode: "SN", sector: "general", cycle: "collège", period: "semestre"
  }).id, "official");
});
