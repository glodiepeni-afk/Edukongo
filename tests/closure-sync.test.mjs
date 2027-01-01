import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");
const source = html.slice(html.indexOf("const flat=d=>"), html.indexOf("async function chooseSyncPolicy"));
const { merge3 } = new Function("notify", `${source}\nreturn {merge3};`)(() => {});
const copy = v => JSON.parse(JSON.stringify(v));
const base = { students: [], attendance: {}, payments: [], grades: [{ sid: "s", term: "1", subject: "Maths", composition: 10 }], schoolProfile: { fees: { A: 1 } } };
const closure = { subjects: [{ name: "Maths", coef: 1 }], students: ["s"] };
const director = copy(base);
director.schoolProfile.closures = { "2026-2027|A|1": closure };

test("un appareil resté hors ligne ne modifie ni la clôture ni les notes", () => {
  const offline = copy(base);
  offline.grades[0].composition = 20;
  offline.attendance = { "2027-01-01": { s: true } };
  const merged = merge3(base, offline, director);
  assert.equal(merged.grades[0].composition, 10);
  assert.deepEqual(merged.schoolProfile.closures["2026-2027|A|1"], closure);
  assert.equal(merged.attendance["2027-01-01"].s, true);
});

test("des frais ou un modèle modifiés ailleurs n'écrasent pas la clôture", () => {
  const other = copy(base);
  other.schoolProfile = { fees: { A: 2 }, documents: { bulletin: { footer: "x" } } };
  const merged = merge3(base, other, director);
  assert.equal(merged.schoolProfile.fees.A, 2);
  assert.equal(merged.schoolProfile.documents.bulletin.footer, "x");
  assert.ok(merged.schoolProfile.closures["2026-2027|A|1"]);
});

test("les scripts de l'application sont syntaxiquement valides", () => {
  const scripts = [...html.matchAll(/^<script>\n([\s\S]*?)^<\/script>/gm)];
  assert.ok(scripts.length > 0);
  for (const [, code] of scripts) assert.doesNotThrow(() => new Function(code));
});


test("une saisie refusée est conservée et signalée, sans doublon", async () => {
  const store = new Map(), alerts = [];
  const body = html.slice(html.indexOf("const flat=d=>"), html.indexOf("const refusedLine="));
  const app = new Function("activeSchool", "readPrivate", "writePrivate", "today", "byId", "alert", "localStorage",
    `${body}\nreturn {merge3,keepRefused};`)("e1", async (_, k) => store.get(k), async (_, k, v) => store.set(k, v),
    () => "2027-01-01", () => ({ name: "Élève" }), m => alerts.push(m), {});
  const offline = copy(base);
  offline.grades[0].composition = 20;
  app.merge3(base, offline, director);
  await app.keepRefused();
  await app.keepRefused();
  assert.equal(store.get("edukongo.refused.e1").length, 1);
  assert.equal(store.get("edukongo.refused.e1")[0].grade.composition, 20);
  assert.equal(alerts.length, 2);
});