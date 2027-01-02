import test from "node:test";
import assert from "node:assert/strict";
import {
  listDocumentPresets, createDocumentConfiguration, validateDocumentConfiguration,
  updateDocumentConfiguration, getEnabledDocumentFields
} from "../src/document-configuration.mjs";

test("propose plusieurs formats de bulletins, dont les parcours techniques", () => {
  const presets = listDocumentPresets("bulletin");
  assert.ok(presets.some(x => x.id === "bulletin-trimestriel"));
  assert.ok(presets.some(x => x.id === "bulletin-semestriel"));
  assert.ok(presets.some(x => x.id === "bulletin-annuel"));
  assert.ok(presets.some(x => x.id === "bulletin-technique"));
});

test("propose plusieurs types de reçus et quittances", () => {
  const presets = listDocumentPresets("receipt");
  assert.ok(presets.some(x => x.id === "recu-simple"));
  assert.ok(presets.some(x => x.id === "recu-partiel"));
  assert.ok(presets.some(x => x.id === "quittance-solde"));
  assert.ok(presets.some(x => x.id === "recu-inscription"));
  assert.ok(presets.some(x => x.id === "recu-echeance"));
});

test("crée un modèle modifiable sans altérer le catalogue", () => {
  const config = createDocumentConfiguration("bulletin", "bulletin-trimestriel");
  const edited = updateDocumentConfiguration(config, {
    label: "Bulletin du premier trimestre",
    fields: { rank: true, teacher: true, homework: false },
    labels: { weightedAverage: "Moyenne pondérée" },
    sections: ["identity", "grades", "summary", "council", "signatures"]
  });
  assert.equal(config.fields.rank, false);
  assert.equal(edited.fields.rank, true);
  assert.equal(edited.fields.homework, false);
  assert.equal(edited.labels.weightedAverage, "Moyenne pondérée");
  assert.deepEqual(getEnabledDocumentFields(edited).includes("rank"), true);
});

test("permet de configurer les reçus sans transformer un reçu partiel en quittance", () => {
  const config = createDocumentConfiguration("receipt", "recu-partiel");
  const edited = updateDocumentConfiguration(config, {
    fields: { transactionReference: true },
    labels: { amount: "Somme encaissée" },
    style: { orientation: "landscape" }
  });
  assert.equal(edited.fields.transactionReference, true);
  assert.equal(edited.style.orientation, "landscape");
  assert.equal(config.style.orientation, "portrait");
});

test("refuse les champs et rubriques non autorisés", () => {
  const config = createDocumentConfiguration("bulletin", "bulletin-annuel");
  assert.throws(() => updateDocumentConfiguration(config, { fields: { secret: true } }));
  assert.throws(() => updateDocumentConfiguration(config, { sections: ["identity", "payments"] }));
  assert.throws(() => createDocumentConfiguration("receipt", "bulletin-annuel"));
});

test("refuse les options visuelles inconnues ou de mauvais type", () => {
  const config = createDocumentConfiguration("receipt", "recu-simple");
  assert.throws(() => updateDocumentConfiguration(config, {
    style: { orientation: "diagonal" }
  }), TypeError);
  assert.throws(() => updateDocumentConfiguration(config, {
    style: { showLogo: "yes" }
  }), TypeError);
  assert.throws(() => updateDocumentConfiguration(config, {
    style: { injectHtml: true }
  }), TypeError);
});

test("les configurations invalides sont rejetées", () => {
  const config = createDocumentConfiguration("receipt", "recu-simple");
  assert.equal(validateDocumentConfiguration(config), true);
  assert.throws(() => updateDocumentConfiguration(config, { labels: { amount: 42 } }));
});

test("chaque modèle du catalogue produit une configuration valide", () => {
  for (const kind of ["bulletin", "receipt"]) {
    for (const preset of listDocumentPresets(kind)) {
      const config = createDocumentConfiguration(kind, preset.id);
      assert.equal(config.kind, kind);
      assert.equal(config.presetId, preset.id);
      assert.equal(validateDocumentConfiguration(config), true);
    }
  }
});

test("les catalogues retournés ne peuvent pas modifier les modèles internes", () => {
  const first = listDocumentPresets("bulletin");
  first[0].sections.push("payments");
  first[0].label = "Modèle altéré";
  const second = listDocumentPresets("bulletin");
  assert.equal(second[0].label, "Bulletin trimestriel");
  assert.ok(!second[0].sections.includes("payments"));
});


test("les mises à jour versionnent le modèle sans permettre de changer son identité", () => {
  const config = createDocumentConfiguration("bulletin", "bulletin-trimestriel");
  const updated = updateDocumentConfiguration(config, { label: "Bulletin T1" });
  assert.equal(config.version, 1);
  assert.equal(updated.version, 2);
  assert.equal(updated.id, config.id);
  assert.equal(updated.presetId, config.presetId);
  assert.throws(() => updateDocumentConfiguration(config, { id: "autre-modele" }), TypeError);
  assert.throws(() => updateDocumentConfiguration(config, { version: 99 }), TypeError);
  assert.throws(() => updateDocumentConfiguration(config, { presetId: "recu-simple" }), TypeError);
});

test("accepte un pied de page personnalisé et en valide la longueur", () => {
  const config = createDocumentConfiguration("bulletin", "bulletin-trimestriel", { footer: "Pied de page de l’établissement" });
  assert.equal(config.footer, "Pied de page de l’établissement");
  const edited = updateDocumentConfiguration(config, { footer: "Document confidentiel" });
  assert.equal(edited.footer, "Document confidentiel");
  assert.equal(config.footer, "Pied de page de l’établissement");
  assert.throws(() => updateDocumentConfiguration(config, { footer: 42 }), TypeError);
  assert.throws(() => updateDocumentConfiguration(config, { footer: "x".repeat(501) }), TypeError);
});

test("refuse les propriétés inconnues et les versions invalides", () => {
  const config = createDocumentConfiguration("receipt", "recu-simple");
  assert.throws(() => validateDocumentConfiguration({ ...config, injected: true }), TypeError);
  assert.throws(() => validateDocumentConfiguration({ ...config, version: 0 }), TypeError);
  assert.throws(() => validateDocumentConfiguration({ ...config, label: " ".repeat(121) }), TypeError);
});
