import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import vm from "node:vm";

const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");
const start = html.indexOf("function decodeRoute(");
const end = html.indexOf("async function boot(", start);
assert.ok(start >= 0 && end > start);
const router = html.slice(start, end);

function setup(hash, role = null) {
  const calls = [];
  const location = { hash };
  const intro = { hidden: false };
  const context = {
    location, role, schools: [{}], nav: { children: [], replaceChildren() {} },
    home: { prepend() {} }, document: { title: "", getElementById: () => intro },
    window: { addEventListener() {}, scrollTo() {} },
    history: { replaceState(_state, _title, value) { location.hash = value; } },
    allowed: () => ["Élèves"], localTrialLocked: () => false,
    views: { "Élèves": () => {} },
    hideWorkspace() {}, rememberWorkspace: value => calls.push(["remember", value]),
    renderLauncher: () => calls.push(["launcher"]),
    dashboard: () => calls.push(["dashboard"]),
    navigate: value => calls.push(["navigate", value]),
    $: () => ({}), btn: () => ({})
  };
  vm.createContext(context);
  vm.runInContext(router, context);
  context.renderWorkspace = name => calls.push(["workspace", name]);
  context.renderAuthPage = mode => calls.push(["auth", mode]);
  context.renderCompany = () => calls.push(["company"]);
  return { context, calls, intro, route: () => context.route() };
}

test("les adresses encodées identifient les rubriques", () => {
  const app = setup("#/rubrique/%C3%89l%C3%A8ves", "Directeur");
  app.route();
  assert.deepEqual(app.calls, [["workspace", "Élèves"]]);
  assert.deepEqual(Array.from(app.context.decodeRoute("#/%ZZ")), ["invalid"]);
});

test("une rubrique protégée demande une connexion", () => {
  const app = setup("#/rubrique/%C3%89l%C3%A8ves");
  app.route();
  assert.deepEqual(app.calls, [["remember", "Élèves"], ["launcher"]]);
});

test("une rubrique sans permission retourne au tableau de bord", () => {
  const app = setup("#/rubrique/Frais", "Enseignant");
  app.route();
  assert.deepEqual(app.calls, [["navigate", "#/accueil"]]);
});

test("les pages de connexion et de présentation sont accessibles", () => {
  const auth = setup("#/connexion/staffdevice");
  auth.route();
  assert.deepEqual(auth.calls, [["auth", "staffdevice"]]);
  const company = setup("#/a-propos");
  company.route();
  assert.deepEqual(company.calls, [["company"]]);
});

test("le tableau de bord et les adresses inconnues sont gérés", () => {
  const app = setup("#/accueil", "Directeur");
  app.route();
  assert.deepEqual(app.calls, [["dashboard"]]);
  assert.equal(app.intro.hidden, true);
  const unknown = setup("#/inconnu");
  unknown.route();
  assert.equal(unknown.context.location.hash, "#/");
  assert.ok(unknown.calls.some(([name]) => name === "launcher"));
});

test("les espaces enregistrés ne sont pas affichés avant authentification", () => {
  assert.doesNotMatch(html, /Espace école sur cet appareil/);
});

test("la connexion du personnel réutilise le formulaire sécurisé existant", () => {
  const start = html.indexOf('function renderAuth(mode="signin")');
  const end = html.indexOf("function decodeRoute(", start);
  assert.ok(start >= 0 && end > start);
  const auth = html.slice(start, end);
  assert.match(auth, /if\(mode==="staffdevice"\)mode="signin";/);
  assert.doesNotMatch(auth, /installStaff\(/);
});

test("la validation des e-mails des parents accepte les adresses usuelles", () => {
  const source = readFileSync(new URL("../supabase/functions/edukongo-create-student/index.ts", import.meta.url), "utf8");
  assert.ok(source.includes(String.raw`if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email))`));
});
