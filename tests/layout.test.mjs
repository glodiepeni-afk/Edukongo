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
test("le guide utilisateur est accessible depuis l'accueil et les modules",()=>{
  assert.match(html,/<a class="help-link" href="\/guide-utilisation\.html"/);
  assert.match(html,/<div class="workspace-actions">[\s\S]*?guide-utilisation\.html/);
  const guide=readFileSync(new URL("../guide-utilisation.html",import.meta.url),"utf8");
  assert.match(guide,/<title>Guide d'utilisation · EduKongo<\/title>/);
  for(const section of ["demarrer","ecole","direction","personnel","enseignant","scolarite","parents","paiements","sauvegarde","mobile","securite","aide"]) assert.match(guide,new RegExp('id="'+section+'"'));
  assert.match(guide,/Android/);assert.match(guide,/iPhone/);
});
test("les correctifs mobiles préservent les zones tactiles et les tableaux défilants",()=>{
  const css=html.slice(html.indexOf('<style id="edukongo-guide-responsive-mobile-2026">'));
  assert.match(css,/@media\(max-width:760px\)/);
  assert.match(css,/env\(safe-area-inset-bottom\)/);
  assert.match(css,/-webkit-overflow-scrolling:touch/);
  assert.match(css,/#win \.wrap table\{min-width:600px\}/);
  assert.match(css,/font-size:16px!important/);
  assert.match(css,/prefers-reduced-motion:reduce/);
});
test("la compilation publie aussi le manuel utilisateur autonome",()=>{
  const build=readFileSync(new URL("../scripts/build.mjs",import.meta.url),"utf8");
  assert.match(build,/cp\(join\(root, "guide-utilisation\.html"\), join\(root, "dist", "guide-utilisation\.html"\)\)/);
});
test("le manuel est préchargé et reste consultable hors ligne après sa première visite",()=>{
  const sw=readFileSync(new URL("../sw.js",import.meta.url),"utf8");
  assert.match(sw,/edukongo-pwa-v31/);
  assert.match(sw,/APP_SHELL = \[[^\]]*"\/guide-utilisation\.html"/);
  assert.match(sw,/caches\.match\(request\)\) \|\| \(await caches\.match\("\/"\)\)/);
});
