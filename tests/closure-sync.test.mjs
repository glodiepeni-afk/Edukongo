import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");
const source = html.slice(html.indexOf("const flat=d=>"), html.indexOf("async function chooseSyncPolicy"));
const { merge3 } = new Function("notify", "schoolYear", `${source}\nreturn {merge3};`)(() => {}, () => "2026-2027");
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

test("la synchronisation conserve deux années scolaires pour le même élève et la même matière", () => {
  const base = { students: [], attendance: {}, payments: [], grades: [], schoolProfile: {} };
  const local = copy(base);
  const remote = copy(base);
  local.grades.push({ sid: "s", term: "1", subject: "Maths", schoolYear: "2025-2026", composition: 10 });
  remote.grades.push({ sid: "s", term: "1", subject: "Maths", schoolYear: "2026-2027", composition: 15 });
  const merged = merge3(base, local, remote);
  assert.equal(merged.grades.length, 2);
  assert.deepEqual(merged.grades.map(g => g.schoolYear).sort(), ["2025-2026", "2026-2027"]);
});

test("une clôture courante ne bloque pas la synchronisation des notes d'une année antérieure identifiée", () => {
  const base = { students: [], attendance: {}, payments: [], grades: [
    { sid: "s", term: "1", subject: "Maths", schoolYear: "2025-2026", composition: 10 },
    { sid: "s", term: "1", subject: "Maths", schoolYear: "2026-2027", composition: 12 }
  ], schoolProfile: {} };
  const local = copy(base);
  local.grades[0].composition = 14;
  const remote = copy(base);
  remote.schoolProfile.closures = { "2026-2027|A|1": closure };
  const merged = merge3(base, local, remote);
  assert.equal(merged.grades.find(g => g.schoolYear === "2025-2026").composition, 14);
  assert.equal(merged.grades.find(g => g.schoolYear === "2026-2027").composition, 12);
});

test("les scripts de l'application sont syntaxiquement valides", () => {
  const scripts = [...html.matchAll(/^<script>\n([\s\S]*?)^<\/script>/gm)];
  assert.ok(scripts.length > 0);
  for (const [, code] of scripts) assert.doesNotThrow(() => new Function(code));
});


test("une saisie refusée est conservée et signalée, sans doublon", async () => {
  const store = new Map(), alerts = [];
  const body = html.slice(html.indexOf("const flat=d=>"), html.indexOf("const refusedLine="));
  const app = new Function("activeSchool", "readPrivate", "writePrivate", "today", "byId", "alert", "localStorage", "vaultKey", "schoolYear",
    `${body}\nreturn {merge3,keepRefused};`)("e1", async (_, k) => store.get(k), async (_, k, v) => store.set(k, v),
    () => "2027-01-01", () => ({ name: "Élève" }), m => alerts.push(m), {}, true, () => "2026-2027");
  const offline = copy(base);
  offline.grades[0].composition = 20;
  app.merge3(base, offline, director);
  await app.keepRefused();
  await app.keepRefused();
  assert.equal(store.get("edukongo.refused.e1").length, 1);
  assert.equal(store.get("edukongo.refused.e1")[0].grade.composition, 20);
  assert.equal(alerts.length, 2);
});
test("les saisies refusées sont réellement chiffrées sur l'appareil", async () => {
  const vault = html.slice(html.indexOf("const bytesToBase64="), html.indexOf("const saveSessionVaultKey="));
  const newKey = () => crypto.subtle.generateKey({ name: "AES-GCM", length: 256 }, false, ["encrypt", "decrypt"]);
  const load = key => new Function("vaultKey", `${vault}\nreturn {writePrivate,readPrivate};`)(key);
  const raw = new Map();
  const storage = { setItem: (k, v) => raw.set(k, v), getItem: k => raw.get(k) ?? null };
  const rows = [{ student: "Nom Confidentiel", grade: { composition: 17 } }];
  const app = load(await newKey());
  await app.writePrivate(storage, "k", rows);
  assert.equal(JSON.parse(raw.get("k")).kind, "edukongo-aes-gcm");
  assert.doesNotMatch(raw.get("k"), /Confidentiel|composition/);
  assert.deepEqual(await app.readPrivate(storage, "k"), rows);
  await assert.rejects(load(await newKey()).readPrivate(storage, "k"));
  await assert.rejects(load(null).readPrivate(storage, "k"));
});

test("coffre verrouillé : aucune saisie écrite en clair", async () => {
  const body = html.slice(html.indexOf("const flat=d=>"), html.indexOf("const refusedLine="));
  let writes = 0;
  const app = new Function("activeSchool", "vaultKey", "writePrivate", "schoolYear", `${body}\nreturn {merge3,keepRefused};`)("e1", null, async () => writes++, () => "2026-2027");
  app.merge3.refused = [{ sid: "s" }];
  await assert.rejects(app.keepRefused(), /Coffre verrouillé/);
  assert.equal(writes, 0);
});

test("une ancienne clôture ne bloque pas une note legacy sans année scolaire", () => {
  const old = { students: [], attendance: {}, payments: [], grades: [
    { sid: "s", term: "1", subject: "Maths", composition: 10 }
  ], schoolProfile: {} };
  const local = copy(old);
  local.grades[0].composition = 18;
  const remote = copy(old);
  remote.schoolProfile.closures = { "2025-2026|A|1": closure };
  const merged = merge3(old, local, remote);
  assert.equal(merged.grades[0].composition, 18);
});
