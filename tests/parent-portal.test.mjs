import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");
function section(start, end, label) {
  const a = html.indexOf(start);
  const b = html.indexOf(end, a + start.length);
  assert.ok(a >= 0 && b > a, label + " introuvable ou déplacé");
  return html.slice(a, b);
}

test("le portail parent charge la liste avec le jeton de la session authentifiée", () => {
  const detect = section("const detectAccount=async()=>{", "\n  home.replaceChildren", "Détection du compte");
  assert.match(detect, /session\.access_token/);
  assert.match(detect, /\/rest\/v1\/rpc\/edukongo_parent_portal_children/);
  assert.match(detect, /Array\.isArray\(children\)&&children\.length/);
  assert.match(detect, /accountKind="parent";parentChildren=children;selectedChild=null;renderParentChooser\(\)/);
});

test("un compte sans enfant parent associé suit le parcours élève normal", () => {
  const detect = section("const detectAccount=async()=>{", "\n  home.replaceChildren", "Détection du compte");
  assert.ok(detect.indexOf("accountKind=\"student\"") > detect.indexOf("catch{}"));
  assert.match(detect, /await loadStudent\(\)/);
});

test("le dossier parent transmet les deux identifiants du lien et la période demandée", () => {
  const load = section("const loadParentChild=async()=>{", "\n  const loadCurrent=", "Chargement du dossier parent");
  assert.match(load, /session\?\.access_token/);
  assert.match(load, /selectedChild\.school_id/);
  assert.match(load, /selectedChild\.student_id/);
  assert.match(load, /p_term:term\.value\|\|null/);
  assert.match(load, /\/rest\/v1\/rpc\/edukongo_parent_dossier/);
});

test("le parent peut revenir au choix d'enfant sans perdre la liste de sa session", () => {
  const load = section("const loadParentChild=async()=>{", "\n  const loadCurrent=", "Chargement du dossier parent");
  assert.match(load, /Choisir un autre enfant/);
  assert.match(load, /renderParentChooser/);
  const chooser = section("const renderParentChooser=()=>{", "\n  const loadStudent=", "Sélecteur parent");
  assert.match(chooser, /for\(const child of parentChildren\)/);
  assert.match(chooser, /child\.student\?\?/);
});
