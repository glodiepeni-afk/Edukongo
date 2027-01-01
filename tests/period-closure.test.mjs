import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const lines = readFileSync(new URL("../index.html", import.meta.url), "utf8").split("\n");
const names = ["subjectResult", "schoolYear", "closureKey", "closureOf", "expectedSubjects", "periodRows", "average"];
const source = names.map(n => lines.find(l => l.trimStart().startsWith(`const ${n}=`))).join("\n");
const build = db => new Function("db", "byId", `${source}\nreturn {average,closureKey,closureOf,periodRows,schoolYear};`)(db, () => ({ cls: "A" }));
const grade = (subject, extra = {}) => ({ sid: "s", term: "1", subject, coef: 1, devoirs: [12, 12, 12], composition: 12, ...extra });
const school = (grades, subjects = ["Maths", "EPS"]) => ({ grades, subjects: { A: subjects }, schoolProfile: {} });
const close = db => {
  const app = build(db);
  db.schoolProfile.closures = { [app.closureKey("A", "1")]: { subjects: [{ name: "Maths", coef: 1 }, { name: "EPS", coef: 1 }] } };
  return app;
};

test("l'année scolaire bascule au 1er septembre, pas au 1er janvier", () => {
  const app = build(school([]));
  assert.equal(app.schoolYear(new Date(2026, 7, 31)), "2025-2026");
  assert.equal(app.schoolYear(new Date(2026, 8, 1)), "2026-2027");
  assert.equal(app.schoolYear(new Date(2027, 0, 1)), "2026-2027");
});

test("les clés de clôture distinguent deux années scolaires", () => {
  const app = build(school([]));
  assert.equal(app.closureKey("A", "1"), app.schoolYear() + "|A|1");
  assert.notEqual("2025-2026|A|1", "2026-2027|A|1");
});

test("les nouvelles saisies de notes enregistrent explicitement leur année scolaire", () => {
  const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");
  assert.ok(html.includes('db.grades.push({sid,schoolYear:schoolYear(),term:term.value,subject:sub'));
});

test("le bulletin affiche la même année scolaire que les clôtures", () => {
  const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");
  assert.ok(html.includes('textContent:"ANNÉE SCOLAIRE "+schoolYear().replace("-", " – ")'));
  assert.ok(html.includes('textContent:schoolYear().replace("-", " – ")'));
});

test("les moyennes courantes ignorent les notes explicitement rattachées à une autre année", () => {
  const app = build(school([]));
  const currentYear = app.schoolYear();
  const start = Number(currentYear.slice(0, 4));
  const previousYear = (start - 1) + "-" + start;
  const current = build(school([
    grade("Maths", { schoolYear: currentYear, devoirs: [15, 15, 15], composition: 15 }),
    grade("Maths", { schoolYear: previousYear, devoirs: [5, 5, 5], composition: 5 })
  ], ["Maths"]));
  assert.equal(current.average("s", "1"), 15);
});

test("une note historique sans année reste consultable comme donnée legacy", () => {
  const legacy = build(school([grade("Maths", { devoirs: [11, 11, 11], composition: 11 })], ["Maths"]));
  assert.equal(legacy.average("s", "1"), 11);
});

test("les bulletins permettent de retrouver une clôture d'une année antérieure", () => {
  const db = school([]);
  const app = build(db);
  const oldYear = "2025-2026";
  const closure = { date: "2026-06-30", students: ["s"], subjects: [{ name: "Maths", coef: 1 }] };
  db.schoolProfile.closures = { [app.closureKey("A", "1", oldYear)]: closure };
  assert.equal(app.closureOf("A", "1", oldYear), closure);
});

test("les archives n'importent ni les notes legacy ni les matières courantes", () => {
  const app = build(school([
    grade("Maths", { schoolYear: "2025-2026", devoirs: [12, 12, 12], composition: 12 }),
    grade("EPS", { devoirs: [18, 18, 18], composition: 18 })
  ], ["Maths", "EPS"]));
  const rows = app.periodRows("s", "1", "2025-2026");
  assert.deepEqual(rows.map(g => g.subject), ["Maths"]);
  assert.equal(app.average("s", "1", "2025-2026"), 12);
});

test("le bulletin propose les années présentes dans les notes et les clôtures", () => {
  const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");
  assert.ok(html.includes("const yearOptions=()=>"));
  assert.ok(html.includes('field("Année scolaire",year)'));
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
