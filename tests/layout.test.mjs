import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
const html=readFileSync(new URL("../index.html",import.meta.url),"utf8");

test("le document conserve une seule racine de navigation",()=>{
  assert.match(html,/<main>[\s\S]*?<div id="home"><\/div>[\s\S]*?<section id="win" class="workspace-page"[^>]*hidden>/);
  assert.equal((html.match(/id="home"/g)||[]).length,1);
  assert.equal((html.match(/id="win"/g)||[]).length,1);
});
test("les identifiants HTML sont uniques",()=>{
  const ids=[...html.matchAll(/\bid=["']([^"']+)["']/g)].map(m=>m[1]);
  assert.deepEqual([...new Set(ids.filter((id,i)=>ids.indexOf(id)!==i))],[]);
});
test("un seul écran est interactif à la fois",()=>{
  const css=html.slice(html.lastIndexOf('<style id="edukongo-stable-layout-contract-2026">'));
  assert.match(css,/body\.workspace-open>main>#home\{display:none!important/);
  assert.match(css,/body\.workspace-open>main>#win\.workspace-page:not\(\[hidden\]\)\{[^}]*position:fixed!important;inset:0!important/);
  assert.match(css,/body:not\(\.workspace-open\)>main>#win\{display:none!important/);
  assert.match(css,/#win\[hidden\]\{display:none!important/);
});
test("les pages sont adaptées aux petits écrans et au mouvement réduit",()=>{
  const css=html.slice(html.lastIndexOf('<style id="edukongo-stable-layout-contract-2026">'));
  assert.match(css,/@media\(max-width:650px\)/);
  assert.match(css,/@media\(prefers-reduced-motion:reduce\)/);
});

test("le calendrier scolaire est configurable sans supprimer les anciennes périodes",()=>{
  assert.ok(html.includes('const termSelect=()=>select(termOptions())'));
  assert.ok(html.includes('term=select(termOptions(true))'));
  assert.ok(html.includes('periodType:"Trimestre"'));
  assert.ok(html.includes('academicConfig:{country:country.value.trim()'));
  assert.ok(html.includes('const academicYear=()=>'));
});
test("les classes africaines peuvent inclure groupes, séries et options",()=>{
  assert.ok(html.includes('group=input({maxLength:30'));
  assert.ok(html.includes('className=[cls.value.trim(),group.value.trim()].filter(Boolean).join(" ")'));
  assert.ok(html.includes('db.subjects?.[baseClassLevel(c)]'));
  assert.ok(html.includes('LEVELS.indexOf(baseClassLevel(a))'));
  assert.ok(html.includes(String.raw`split(/\s+/)[0]`));
});

test("la navigation mobile est compacte, fermée par défaut et se referme après ouverture d’un module",()=>{
  const mobile=html.slice(html.indexOf('<style id="edukongo-mobile-workspace-navigation-2026-12-28">'));
  assert.match(mobile,/@media \(max-width:850px\)/);
  assert.match(mobile,/#nav:not\(\[hidden\]\)/);
  assert.match(mobile,/max-height:calc\(100dvh/);
  assert.match(mobile,/min-height:48px/);
  assert.match(mobile,/grid-template-columns:minmax\(0,1fr\)/);
  assert.match(html,/renderSidebar\(role\);\s*if\(window\.matchMedia\?\.\("\(max-width:850px\)"\)\.matches\)\{nav\.hidden=true/);
  assert.match(html,/function renderWorkspace\(name\)[\s\S]*?nav\.hidden=true/);
});
test("les formulaires et tableaux restent utilisables sur petit écran sans agrandir la page",()=>{
  const mobile=html.slice(html.indexOf('<style id="edukongo-mobile-workspace-navigation-2026-12-28">'));
  assert.match(mobile,/input,select,textarea\{width:100%;min-width:0;min-height:48px;font-size:16px\}/);
  assert.match(mobile,/\.wrap\{max-width:100%;overflow-x:auto/);
  assert.match(mobile,/table\{min-width:560px\}/);
  assert.match(mobile,/@media\(prefers-reduced-motion:reduce\)/);
});

test("le formulaire d’assistance prépare un message et demande le consentement",()=>{
  assert.match(html,/\["assistance","Assistance"/);
  assert.match(html,/Nom et prénom/);
  assert.match(html,/Description détaillée/);
  assert.match(html,/Étapes pour reproduire/);
  assert.match(html,/Photo ou capture d’écran/);
  assert.match(html,/J’accepte de transmettre les coordonnées/);
  assert.match(html,/wa\.me\/242065060611/);
  assert.match(html,/mailto:glodiepeni@gmail\.com/);
  assert.match(html,/N’indiquez jamais de mot de passe/);
});
test("le formulaire explique la limite de transmission des captures",()=>{
  assert.match(html,/joignez la capture avant l’envoi/);
  assert.match(html,/Ajoutez la capture en pièce jointe avant l’envoi/);
});

test("la page Entreprise présente le logo et les informations validées",()=>{
  assert.match(html,/assets\/brand\/francis-glodi-compagnie\.webp/);
  assert.match(html,/Logo de Francis Glodi compagnie/);
  assert.match(html,/Francis Glodi compagnie/);
  assert.match(html,/créée le 28 novembre 2026/);
  assert.match(html,/Francis Cherel Glodi/);
  assert.match(html,/Adresse de contact : Brazzaville, République du Congo/);
  assert.match(html,/wa\.me\/242065060611/);
  assert.match(html,/mailto:glodiepeni@gmail\.com/);
});
test("le logo de l’entreprise reste absent de l’écran de démarrage",()=>{
  const intro=html.match(/<div id="app-intro"[\s\S]*?<\/div>/)?.[0]||"";
  assert.doesNotMatch(intro,/francis-glodi-compagnie\.webp/);
});

test("la page Entreprise et les mentions À propos sont actualisées",()=>{
  assert.match(html,/Version 1\.1 · Mise à jour : 28 décembre 2026/);
  assert.match(html,/créée le 28 novembre 2026/);
  assert.match(html,/Les informations d’immatriculation et le statut juridique ne sont pas renseignés/);
  assert.match(html,/Comment contacter l’assistance EduKongo/);
  assert.match(html,/Les captures d’écran sont-elles envoyées automatiquement/);
});

test("les informations de contact publiques ne révèlent pas d’adresse résidentielle précise",()=>{
  assert.match(html,/Brazzaville, République du Congo/);
  assert.doesNotMatch(html,/33 rue des chants Nkombo/i);
});

test("la navigation en cartes reste lisible, accessible et compatible avec les rôles",()=>{
  const css=html.slice(html.indexOf('<style id="edukongo-card-first-navigation-2026-12-29">'));
  assert.match(css,/#nav \.sidebar-group\{[^}]*border:1px solid/);
  assert.match(css,/#nav \.sidebar-group-links a\{[^}]*min-height:48px/);
  assert.match(css,/#nav \.sidebar-group-links a\[aria-current=page\]/);
  assert.match(css,/:focus-visible\{outline:3px solid/);
  assert.match(css,/@media\(max-width:850px\)/);
  assert.match(css,/@media\(max-width:420px\)/);
  assert.match(css,/html\.dark-theme #nav/);
  assert.match(css,/prefers-reduced-motion:reduce/);
  assert.match(html,/function renderSidebar\(accountRole\)/);
  assert.match(html,/const allowedNames=allowed\(accountRole\)/);
  assert.match(html,/function renderWorkspace\(name\)/);
});
test("la modernisation ne modifie ni les routes de navigation ni les données",()=>{
  assert.match(html,/link\.setAttribute\("aria-current",currentRoute\[0\]==="rubrique"&&currentRoute\[1\]===name\?"page":"false"\)/);
  assert.match(html,/navLink\(name,"#\/rubrique\/"\+encodeURIComponent\(name\)\)/);
  assert.match(html,/nav\.replaceChildren\(homeLink,\.\.\.groups,logout\)/);
  assert.match(html,/if\(!role\|\|!allowed\(role\)\.includes\(name\)\|\|typeof views\[name\]!=="function"\)/);
  assert.doesNotMatch(html,/33 rue des chants Nkombo/i);
});
