import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const lines = readFileSync(new URL("../index.html", import.meta.url), "utf8").split("\n");
const names = ["subjectResult", "schoolYear", "closureKey", "closureOf", "expectedSubjects", "periodRows", "average"];
const source = names.map(n => lines.find(l => l.trimStart().startsWith(`const ${n}=`))).join("\n");
const build = db => new Function("db", "byId", `${source}\nreturn {average,closureKey};`)(db, () => ({ cls: "A" }));
const grade = (subject, extra = {}) => ({ sid: "s", term: "1", subject, coef: 1, devoirs: [12, 12, 12], composition: 12, ...extra });
const school = (grades, subjects = ["Maths", "EPS"]) => ({ grades, subjects: { A: subjects }, schoolProfile: {} });
const close = db => {
  const app = build(db);
  db.schoolProfile.closures = { [app.closureKey("A", "1")]: { subjects: [{ name: "Maths", coef: 1 }, { name: "EPS", coef: 1 }] } };
  return app;
};

test("le bulletin affiche la même année scolaire que les clôtures", () => {
  const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");
  assert.ok(html.includes('textContent:"ANNÉE SCOLAIRE "+schoolYear().replace("-", " – ")'));
  assert.ok(html.includes('textContent:schoolYear().replace("-", " – ")'));
});

test("période ouverte : une note manquante laisse la moyenne incomplète", () => {
  assert.equal(build(school([grade("Maths", { composition: "" }), grade("EPS")])).average("s", "1"), null);
  assert.equal(build(school([grade("Maths")])).average("s", "1"), null);
});

test("période clôturée : les notes manquantes valent zéro sans modifier les données", () => {
  const db = school([grade("Maths", { composition: "" })]);
  assert.equal(close(db).average("s", "1"), 4.5);
  assert.equal(db.grades[0].composition, "");
});

test("dispense et absence justifiée ne deviennent jamais un zéro", () => {
  for (const flag of ["dispense", "absenceJustifiee"]) {
    const db = school([grade("Maths"), grade("EPS", { devoirs: ["", "", ""], composition: "", [flag]: true })]);
    assert.equal(close(db).average("s", "1"), 12);
  }
});

test("une matière ajoutée après la clôture ne change pas le résultat", () => {
  const db = school([grade("Maths"), grade("EPS")]);
  const app = close(db);
  db.subjects.A.push("Chimie");
  assert.equal(app.average("s", "1"), 12);
});
