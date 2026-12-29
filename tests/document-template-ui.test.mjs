import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const html = await readFile(new URL("../index.html", import.meta.url), "utf8");

test("les directions peuvent configurer et enregistrer des modèles propres à l'établissement", () => {
  assert.match(html, /function documentSettingsPanel\(kind,onSaved/);
  assert.match(html, /documentTemplates:/);
  assert.match(html, /documentSettingsPanel\("bulletin"/);
  assert.match(html, /documentSettingsPanel\("receipt"/);
});

test("les bulletins exposent les formats proposés et les colonnes configurables", () => {
  for (const id of ["bulletin-trimestriel","bulletin-semestriel","bulletin-annuel","releve-continu","releve-examen","bulletin-technique"]) {
    assert.ok(html.includes(id), "format absent : " + id);
  }
  assert.match(html, /function bulletinGradeTable/);
  assert.match(html, /Enregistrer l’appréciation/);
});

test("changer de modèle réinitialise les options non spécifiques au nouveau modèle", () => {
  assert.match(html, /for\(const item of flags\)item\.box\.checked=presetFields\[item\.key\]\?\?defaults\[item\.key\]\?\?true/);
});

test("les reçus permettent d'indiquer le payeur, le mode et la référence", () => {
  for (const label of ["Nom du payeur","Mode de paiement","Référence de transaction"]) {
    assert.ok(html.includes(label), "champ absent : " + label);
  }
  for (const id of ["recu-simple","recu-partiel","quittance-solde","recu-inscription","recu-echeance","historique-paiements"]) {
    assert.ok(html.includes(id), "format absent : " + id);
  }
});

test("le modèle de quittance ne certifie pas un solde non vérifié", () => {
  assert.match(html, /ne certifie pas encore le solde intégral/);
  assert.match(html, /ne calcule pas le solde restant dû/);
  assert.match(html, /Reçu avec cumul des paiements de l’élève/);
  assert.match(html, /CUMUL DES PAIEMENTS ENREGISTRÉS POUR CET ÉLÈVE/);
});

test("une moyenne ne décide jamais automatiquement du passage", () => {
  assert.match(html, /status=avg===null\?"Résultats incomplets":"À statuer par le conseil"/);
  assert.doesNotMatch(html, /Admis\(e\) à l’étape suivante|Doit poursuivre ses efforts/);
});

test("un reçu créé localement ne se présente pas comme un original ou un encaissement certifié", () => {
  assert.match(html, /SAISIE LOCALE · NON CERTIFIÉE/);
  assert.match(html, /Référence locale EK-/);
  assert.match(html, /MONTANT ENREGISTRÉ/);
  assert.match(html, /ne confirme pas un encaissement bancaire ou Mobile Money/);
  assert.doesNotMatch(html, /ORIGINAL · À CONSERVER/);
});

test("une évaluation partielle rend la moyenne de matière et la moyenne générale incomplètes", () => {
  assert.ok(html.includes("const hasModern="));
  assert.ok(html.includes("return complete?(marks.reduce"));
  assert.ok(html.includes("if(results.some(x=>x.result===null))return null"));
  assert.ok(html.includes("expected.some(subject=>!recorded.some(g=>g.subject===subject))"));
  assert.ok(html.includes("x.coef<=0))return null"));
  assert.ok(html.includes('g.note!==undefined&&g.note!==null&&g.note!==""'));
});


test("les matières par défaut ne sont pas imposées aux établissements techniques ou non configurés", () => {
  assert.ok(html.includes("configured=student&&Array.isArray(db.subjects?.[student.cls])"));
  assert.ok(html.includes("configured.length?configured:recorded.map(x=>x.subject)"));
  assert.ok(html.includes("const subjectsOf=c=>db.subjects?.[c]??"));
});


test("la fusion d’une sauvegarde ne rajoute pas les matières générales par défaut à un programme importé", () => {
  assert.ok(html.includes("...(Array.isArray(db.subjects?.[k])?db.subjects[k]:[])"));
  assert.ok(html.includes("...(Array.isArray(d.subjects[k])?d.subjects[k]:[])"));
  assert.ok(!html.includes("new Set([...subjectsOf(k),...d.subjects[k]])"));
});
