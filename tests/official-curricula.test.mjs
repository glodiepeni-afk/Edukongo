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
  assert.match(app, /classes:\["CP1","CP2","CE1","CE2","CM1","CM2"\]/);
  assert.match(app, /classes:\["6e","5e","4e","3e"\]/);
});

test("les listes de matières sont versionnées, sourcées et modifiables par l'établissement", () => {
  assert.match(app, /catalog_version="2026-12-28\.1"/);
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
