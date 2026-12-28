import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const app = readFileSync(new URL("../index.html", import.meta.url), "utf8");

test("le catalogue distingue le Congo-Brazzaville, la RDC et le Cameroun", () => {
  assert.match(app, /CG:\{name:"République du Congo"/);
  assert.match(app, /CD:\{name:"République démocratique du Congo"/);
  assert.match(app, /CM:\{name:"République du Cameroun"/);
  assert.match(app, /countryOptions=\[\["CG"/);
});

test("le référentiel congolais ne présente pas trois matières comme une liste exhaustive", () => {
  assert.match(app, /Arrêté n°10161 MEPPSA-CAB du 22 août 2022/);
  assert.match(app, /Cette source ne constitue pas une liste exhaustive de toutes les matières du Congo/);
  assert.match(app, /classes:\["CP","CE1","CE2","CM1","CM2"\]/);
  assert.match(app, /legacy_classes:\["CP1","CP2","CE1","CE2","CM1","CM2"\]/);
  assert.match(app, /classes:\["6e","5e","4e","3e"\]/);
});

test("les listes de matières sont versionnées, sourcées et modifiables par l'établissement", () => {
  assert.match(app, /catalog_version="2026-12-28\.4"/);
  assert.match(app, /academicSetup\.catalog_defaults/);
  assert.match(app, /textAreaField\("Matières enseignées",config\.subjects/);
  assert.match(app, /Référentiel : /);
  assert.match(app, /responsable doit les vérifier et peut les adapter/);
});

test("les matières nationales configurées alimentent les listes de matières sans écraser les données existantes", () => {
  assert.match(app, /db\.subjects\?\.\[c\]\?\?db\.subjects\?\.\[baseClassLevel\(c\)\]\?\?configuredCurriculumSubjects\(c\)/);
  assert.match(app, /configuredClasses\.includes\(normalize\(cls\)\)/);
  assert.match(app, /entry\.classes\.some/);
  assert.match(app, /if\(!String\(config\.subjects\|\|""\)\.trim\(\)\|\|config\.subjects===previous\)config\.subjects=next/);
});

test("le parcours technique propose les séries du bac technique congolais avec des matières distinctes et éditables", () => {
  assert.match(app, /TECHNICAL_CURRICULA=/);
  assert.match(app, /Décret n°2021-392 du 2 août 2021/);
  for (const code of ["E","F1","F2","F3","F4","F5","F6","H3","H4","H5","G1","G2","G3","BG","H1","H2","R1","R3","R4","R6","R7"]) {
    assert.match(app, new RegExp('code:"' + code + '"'));
  }
  assert.match(app, /technical_subjects_by_series/);
  assert.match(app, /Matières de la série/);
  assert.match(app, /Les matières restent modifiables/);
  assert.match(app, /Aucun référentiel technique détaillé par série et par classe n’est encore validé/);
});

test("les séries techniques sélectionnées peuvent satisfaire la validation sans écraser les filières libres", () => {
  assert.match(app, /config\.technical_series=check\.checked/);
  assert.match(app, /c\.technical_series\|\|\[\]/);
  assert.match(app, /!String\(c\.streams\|\|""\)\.trim\(\)&&!\(Array\.isArray\(c\.technical_series\)/);
});

test("le Gabon est proposé avec ses voies technologique et professionnelle sans inventer les matières par option", () => {
  assert.match(app, /\["GA","Gabon"\]/);
  assert.match(app, /GA:\{name:"République gabonaise"/);
  assert.match(app, /Journal officiel du Gabon/);
  for (const code of ["SI","F1","F1D","F2","F3","F4","MI","PM","ER","AC","CLPI","BGB","BIO","SPCL","ACA","ACC","CG","VP","SD","MenI","MEI","CBH"]) {
    assert.match(app, new RegExp('code:"' + code + '"'));
  }
  assert.match(app, /Le prospectus CGBT consulté concerne la session 2018/);
  assert.match(app, /subjects:\[\]/);
});

test("le catalogue général gabonais respecte les séries et options scientifiques du décret officiel", () => {
  assert.match(app, /Décret n°450\/PR\/MENESTFPRSCJS du 18 avril 2013/);
  for (const code of ["L","ES","S-SVT","S-NSI","S-MP"]) {
    assert.match(app, new RegExp('code:"' + code + '"'));
  }
  assert.match(app, /Séries de l’enseignement général — Gabon/);
  assert.match(app, /general_subjects_by_series/);
  assert.match(app, /Les matières sont proposées comme base de configuration/);
  assert.match(app, /config\.general_series=check\.checked/);
  assert.match(app, /Array\.isArray\(c\.general_series\)/);
});


test("le primaire congolais couvre les six classes sans présenter les trois domaines révisés comme exhaustifs", () => {
  assert.match(app, /version:"2026-12-28\.2"/);
  assert.match(app, /classes:\["CP1","CP2","CE1","CE2","CM1","CM2"\]/);
  assert.match(app, /Français","Mathématiques","Sciences de la vie et de la Terre \(SVT\)/);
  assert.match(app, /autres matières doivent être confirmées par les programmes complets de l’INRAP/);
  assert.match(app, /catalog_version="2026-12-28\.2"/);
});


test("le primaire RDC respecte le régime pédagogique validé en décembre 2026 sans préremplir des matières historiques", () => {
  assert.match(app, /version:"2026-12-28\.2"/);
  assert.match(app, /domains:\["Univers social","Sciences","Langues","Développement personnel"\]/);
  assert.match(app, /Primaire : le nouveau régime pédagogique de l’éducation de base a été validé institutionnellement le 21 décembre 2026/);
  assert.match(app, /programmes éducatifs détaillés restent à finaliser/);
  assert.match(app, /primaire:\{subjects:\[\],domains:/);
});


test("le primaire Congo prévoit le CP unique en transition sans reclasser les anciennes classes", () => {
  assert.match(app, /version:"2026-12-28\.3"/);
  assert.match(app, /classes:\["CP","CE1","CE2","CM1","CM2"\]/);
  assert.match(app, /legacy_classes:\["CP1","CP2","CE1","CE2","CM1","CM2"\]/);
  assert.match(app, /structure_status:"transition_2026_2027_pending_promulgation"/);
  assert.match(app, /ne jamais reclasser automatiquement les écoles ou élèves existants/);
});
