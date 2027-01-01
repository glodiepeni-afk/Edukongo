import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createDocumentConfiguration } from "../src/document-configuration.mjs";

const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");
const block = (from, to) => html.slice(html.indexOf(from), html.indexOf(to));

test("le modèle de l'établissement survit à la synchronisation", () => {
  const { flat, unflat } = new Function(`${block("const flat=d=>", "const stableJson=")}\nreturn {flat,unflat};`)();
  const bulletin = createDocumentConfiguration("bulletin", "bulletin-trimestriel", { footer: "Pied" });
  const data = { students: [], grades: [], payments: [], attendance: {}, schoolProfile: { documents: { bulletin } } };
  assert.deepEqual(unflat(flat(data)).schoolProfile.documents.bulletin, bulletin);
});

test("le bulletin utilise le modèle sans décision ni rang inventés", () => {
  const reports = block("function reports(){", "function balances(){");
  assert.match(reports, /createDocumentConfiguration\("bulletin"/);
  assert.match(reports, /!complete\?"Non calculé"/);
  assert.doesNotMatch(reports, /Admis\(e\)/);
});

test("aucune mention nationale n'est déduite avec des seuils universels non vérifiés", () => {
  const reports = block("function reports(){", "function balances(){");
  assert.doesNotMatch(reports, /const mention\s*=|Très bien|Passable|Insuffisant/);
  assert.doesNotMatch(reports, /cell\("Mention"/);
  assert.match(reports, /À décider par le conseil de classe/);
});

test("l'enregistrement du modèle part de la configuration existante pour préserver ses options", () => {
  const reports = block("function reports(){", "function balances(){");
  assert.match(reports, /validateDocumentConfiguration\(current\)/);
  assert.match(reports, /return current/);
  assert.match(reports, /updateDocumentConfiguration\(base/);
});
