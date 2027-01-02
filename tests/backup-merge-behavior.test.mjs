import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");
const start = html.indexOf("const join=(a,b,key)=>");
const end = html.indexOf("}else{if(!confirm(", start);
assert.ok(start >= 0 && end > start, "Bloc de fusion des sauvegardes introuvable");
const mergeImportedData = new Function(
  "db", "d", "stableJson", "sameValue", "paymentReceiptNumber", "subjectsOf",
  "if(true){" + html.slice(start, end) + "}return db;"
);

const runMerge = (local, imported) => mergeImportedData(
  structuredClone(local),
  structuredClone(imported),
  value => JSON.stringify(value),
  (a, b) => JSON.stringify(a) === JSON.stringify(b),
  payment => Number(payment?.receiptNumber ?? payment?.no),
  cls => local.subjects?.[cls] ?? []
);

const empty = () => ({
  school: "Établissement de test",
  students: [],
  grades: [],
  payments: [],
  attendance: {},
  subjectAttendance: {},
  subjects: {},
  incidents: [],
  events: []
});

test("caractérisation : une fiche élève divergente est remplacée par la sauvegarde importée", () => {
  const local = empty(), imported = empty();
  local.students = [{ id: "s1", name: "Nom local", cls: "3e" }];
  imported.students = [{ id: "s1", name: "Nom importé", cls: "4e" }];
  const merged = runMerge(local, imported);
  assert.deepEqual(merged.students, imported.students);
});

test("caractérisation : une note divergente de même identité est remplacée par la note importée", () => {
  const local = empty(), imported = empty();
  local.grades = [{ sid: "s1", schoolYear: "2026-2027", term: "1", subject: "Mathématiques", note: 11 }];
  imported.grades = [{ sid: "s1", schoolYear: "2026-2027", term: "1", subject: "Mathématiques", note: 15 }];
  const merged = runMerge(local, imported);
  assert.equal(merged.grades.length, 1);
  assert.equal(merged.grades[0].note, 15);
});

test("caractérisation : les présences importées remplacent les valeurs locales divergentes", () => {
  const local = empty(), imported = empty();
  local.attendance = { "2027-01-02": { s1: true, s2: false } };
  imported.attendance = { "2027-01-02": { s1: false, s3: true } };
  const merged = runMerge(local, imported);
  assert.deepEqual(merged.attendance["2027-01-02"], { s1: false, s2: false, s3: true });
});

test("caractérisation : une entrée d'incident ou d'événement au même identifiant prend la version importée", () => {
  const local = empty(), imported = empty();
  local.incidents = [{ id: "i1", description: "Version locale" }];
  imported.incidents = [{ id: "i1", description: "Version importée" }];
  local.events = [{ id: "e1", title: "Événement local" }];
  imported.events = [{ id: "e1", title: "Événement importé" }];
  const merged = runMerge(local, imported);
  assert.equal(merged.incidents[0].description, "Version importée");
  assert.equal(merged.events[0].title, "Événement importé");
});

test("caractérisation : plusieurs dossiers legacy sans identifiant peuvent se réduire à une seule entrée", () => {
  const local = empty(), imported = empty();
  local.incidents = [{ description: "Dossier local sans identifiant" }];
  imported.incidents = [{ description: "Dossier importé sans identifiant" }];
  const merged = runMerge(local, imported);
  assert.equal(merged.incidents.length, 1);
  assert.equal(merged.incidents[0].description, "Dossier importé sans identifiant");
});

test("caractérisation : les champs indépendants et les éléments distincts sont conservés", () => {
  const local = empty(), imported = empty();
  local.students = [{ id: "s1", name: "Élève A", cls: "3e" }];
  imported.students = [{ id: "s2", name: "Élève B", cls: "4e" }];
  local.attendance = { "2027-01-01": { s1: true } };
  imported.attendance = { "2027-01-02": { s2: true } };
  const merged = runMerge(local, imported);
  assert.equal(merged.students.length, 2);
  assert.deepEqual(merged.attendance, {
    "2027-01-01": { s1: true },
    "2027-01-02": { s2: true }
  });
});


test("sécurité : deux versions divergentes d'un paiement de même identité interrompent la fusion", () => {
  globalThis.alert = () => {};
  const local = empty(), imported = empty();
  local.payments = [{ id: "p1", sid: "s1", date: "2027-01-02", receiptNumber: 12, amount: 1000 }];
  imported.payments = [{ id: "p1", sid: "s1", date: "2027-01-02", receiptNumber: 12, amount: 1500 }];
  assert.equal(runMerge(local, imported), undefined);
});

test("sécurité : deux paiements distincts avec le même numéro de reçu interrompent la fusion", () => {
  globalThis.alert = () => {};
  const local = empty(), imported = empty();
  local.payments = [{ id: "p1", sid: "s1", date: "2027-01-02", receiptNumber: 12, amount: 1000 }];
  imported.payments = [{ id: "p2", sid: "s2", date: "2027-01-02", receiptNumber: 12, amount: 1000 }];
  assert.equal(runMerge(local, imported), undefined);
});

test("sécurité : un même paiement identique présent dans les deux sauvegardes n'est conservé qu'une fois", () => {
  const local = empty(), imported = empty();
  const payment = { id: "p1", sid: "s1", date: "2027-01-02", receiptNumber: 12, amount: 1000 };
  local.payments = [payment];
  imported.payments = [payment];
  const merged = runMerge(local, imported);
  assert.equal(merged.payments.length, 1);
  assert.deepEqual(merged.payments[0], payment);
});
