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

test("un compte parent sans lien reste dans l’espace parent avec un état explicite", () => {
  const chooser = section("const renderParentChooser=()=>{", "\n  const loadStudent=", "Sélecteur parent");
  assert.match(chooser, /child\.no_link\|\|child\.access_allowed===false/);
  assert.match(chooser, /Aucun enfant associé/);
  assert.match(chooser, /child\.access_message/);
});

test("un compte qui n’est pas parent suit le parcours élève normal", () => {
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

test("le portail élève ne charge pas les remarques réservées aux parents", () => {
  const load = section("const loadStudent=async()=>{", "\n  const loadParentChild=", "Chargement du portail élève");
  assert.match(load, /edukongo_student_bulletin/);
  assert.doesNotMatch(load, /edukongo_student_messages/);
});

test("un parent ne peut pas ouvrir un dossier marqué comme inaccessible", () => {
  const load = section("const loadParentChild=async()=>{", "\n  const loadCurrent=", "Chargement du dossier parent");
  assert.match(load, /selectedChild\.access_allowed===false/);
});

test("le sélecteur parent ne révèle pas les détails d’un établissement bloqué", () => {
  const chooser = section("const renderParentChooser=()=>{", "\n  const loadStudent=", "Sélecteur parent");
  assert.ok(chooser.indexOf("child.no_link||child.access_allowed===false") < chooser.indexOf("const pupil=child.student"));
  assert.match(chooser, /Accès à l’établissement indisponible/);
  assert.match(chooser, /aucun dossier n’est actuellement consultable/);
});

test("les messages distinguent les lectures du compte connecté", () => {
  const messages = section("const renderMessages=messages=>{", "\n  const renderBulletin=", "Affichage des messages");
  assert.match(messages, /filter\(m=>!m\.readAt\)/);
  assert.match(messages, /m\.readAt\?\"Lu\":\"Nouveau\"/);
});


test("le sélecteur parent affiche un état neutre si l’établissement est bloqué", () => {
  const chooser = section("const renderParentChooser=()=>{", "\n  const loadStudent=", "Sélecteur parent");
  assert.match(chooser, /access_allowed===false/);
  assert.match(chooser, /access_message/);
  assert.ok(chooser.indexOf("child.access_allowed===false") < chooser.indexOf("const pupil=child.student"));
});
