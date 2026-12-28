import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");
const gradesStart = html.indexOf("function grades(){");
const reportsStart = html.indexOf("function reports(){", gradesStart);
const journeyStart = html.indexOf("function studentAcademicJourney(st){");
const dossierStart = html.indexOf("function openStudentDossier(", journeyStart);

test("la saisie des notes utilise une année sélectionnée pour lire, modifier et enregistrer", () => {
  assert.ok(gradesStart >= 0 && reportsStart > gradesStart);
  const source = html.slice(gradesStart, reportsStart);
  assert.match(source, /year=select\(/);
  assert.match(source, /year\.onchange=term\.onchange=subject\.onchange=draw/);
  assert.match(source, /\(g\.academicYear\|\|"Année non renseignée"\)===year\.value/);
  assert.match(source, /academicYear:year\.value/);
  assert.doesNotMatch(source, /db\.grades\.filter\(g=>!\(g\.sid===sid&&\(g\.academicYear\|\|"Année non renseignée"\)===academicYear\(\)/);
});

test("le dossier élève affiche un historique distinct des notes et de l'assiduité", () => {
  assert.ok(journeyStart >= 0 && dossierStart > journeyStart);
  const source = html.slice(journeyStart, dossierStart);
  for (const phrase of ["Historique des classes", "Résultats et progression par année scolaire", "Présences enregistrées", "Absences enregistrées"]) {
    assert.ok(source.includes(phrase), "Section manquante : " + phrase);
  }
  assert.match(html.slice(dossierStart, dossierStart + 1800), /studentAcademicJourney\(st\)/);
});

test("le bulletin ne transforme jamais une moyenne en décision automatique de passage", () => {
  const reportsEnd = html.indexOf("function balances(){", reportsStart);
  assert.ok(reportsStart >= 0 && reportsEnd > reportsStart);
  const source = html.slice(reportsStart, reportsEnd);
  assert.match(source, /status=avg===null\?"Résultats incomplets":"À statuer par le conseil"/);
  assert.match(source, /cell\("Décision",status\)/);
  assert.doesNotMatch(source, /avg>=10\?"Admis/);
  assert.doesNotMatch(source, /avg<10\?"Redouble/);
});
