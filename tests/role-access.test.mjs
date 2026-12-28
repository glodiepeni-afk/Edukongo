import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import vm from "node:vm";

const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");
const rightsStart = html.indexOf("const RIGHTS={");
const rightsEnd = html.indexOf(";\nconst home=", rightsStart);
const accessStart = html.indexOf('const BLOCKS="edukongo.blocks";');
const accessEnd = html.indexOf("\nviews.Restrictions=", accessStart);
assert.ok(rightsStart >= 0 && rightsEnd > rightsStart, "Matrice des rôles introuvable");
assert.ok(accessStart >= 0 && accessEnd > accessStart, "Contrôles d'accès introuvables");

const rightsSource = html.slice(rightsStart, rightsEnd + 1);
const accessSource = html.slice(accessStart, accessEnd);
function makeAccess({ blocks = {}, trial = null } = {}) {
  const storage = {
    getItem(key) {
      if (key === "edukongo.blocks") return JSON.stringify(blocks);
      if (key === "edukongo.active.trial") return trial === null ? null : JSON.stringify(trial);
      return null;
    }
  };
  const context = { localStorage: storage, views: Object.fromEntries(["Abonnement", "Élèves", "Frais", "Présences", "Notes"].map(name => [name, () => {}])) };
  vm.createContext(context);
  vm.runInContext(rightsSource + "\n" + accessSource + "\nthis.result={RIGHTS,allowed};", context);
  return context.result;
}

test("chaque rôle ne reçoit que les rubriques prévues par la matrice réelle", () => {
  const { RIGHTS, allowed } = makeAccess();
  for (const role of ["Directeur", "Enseignant", "Caissier", "Secrétaire", "Surveillant"]) {
    assert.deepEqual(Array.from(allowed(role)), Array.from(RIGHTS[role]), role);
  }
  assert.deepEqual(Array.from(allowed("Compte inconnu")), []);
  assert.ok(allowed("Caissier").includes("Frais"));
  assert.ok(!allowed("Caissier").includes("Notes"));
  assert.ok(allowed("Enseignant").includes("Notes"));
  assert.ok(!allowed("Enseignant").includes("Frais"));
});

test("un directeur conserve les droits prévus malgré les restrictions de personnel", () => {
  const { allowed } = makeAccess({ blocks: { Enseignant: ["Notes"], Caissier: ["Frais"] } });
  assert.ok(allowed("Directeur").includes("Élèves"));
  assert.ok(allowed("Enseignant").includes("Notes") === false);
  assert.ok(allowed("Caissier").includes("Frais") === false);
});

test("une échéance locale expirée bloque les rôles du personnel et ne laisse au directeur que l'abonnement", () => {
  const { allowed } = makeAccess({ trial: { trial_expires_at: "2000-01-01T00:00:00.000Z" } });
  assert.deepEqual(Array.from(allowed("Enseignant")), []);
  assert.deepEqual(Array.from(allowed("Caissier")), []);
  assert.deepEqual(Array.from(allowed("Directeur")), ["Abonnement"]);
});

test("un simple indicateur allowed:false sans échéance ne bloque pas l'accès", () => {
  const { RIGHTS, allowed } = makeAccess({ trial: { allowed: false } });
  assert.deepEqual(Array.from(allowed("Enseignant")), Array.from(RIGHTS.Enseignant));
});

test("une date d'expiration invalide ne déclenche pas un verrouillage", () => {
  const { RIGHTS, allowed } = makeAccess({ trial: { trial_expires_at: "date-invalide" } });
  assert.deepEqual(Array.from(allowed("Caissier")), Array.from(RIGHTS.Caissier));
});

test("le Proviseur et le Directeur des études ne synchronisent que l'emploi du temps", () => {
  const start = html.indexOf("const writable=(staffWritable[role]??[])");
  const end = html.indexOf('if(role==="Enseignant")', start);
  assert.ok(start >= 0 && end > start, "Bloc de synchronisation des rôles introuvable");
  const source = html.slice(start, end);
  assert.match(source, /\["Proviseur","Directeur des études"\]\.includes\(role\)/);
  assert.match(source, /patch\.schoolProfile=\{timetable:merged\.schoolProfile\?\.timetable\?\?\{\}\}/);
});
