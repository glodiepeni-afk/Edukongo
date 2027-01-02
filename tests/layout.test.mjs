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

test("la navigation rapide mobile respecte les rubriques autorisées",()=>{
  const start=html.indexOf("function renderTabbar(");
  const end=html.indexOf("function renderSidebar(",start);
  assert.ok(start>=0&&end>start);
  const tabbar=html.slice(start,end);
  assert.match(tabbar,/\.filter\(name=>allowedNames\.includes\(name\)\)\.slice\(0,3\)/);
  assert.match(tabbar,/setAttribute\("aria-current","page"\)/);
  assert.match(tabbar,/addEventListener\("hashchange",updateActive\)/);
  assert.match(html,/function renderWorkspace\(name\)\{\s*if\(!role\|\|!allowed\(role\)\.includes\(name\)\|\|typeof views\[name\]!=="function"\)/);
});
test("la barre mobile tient compte des écrans à encoche et laisse de la place au contenu",()=>{
  const css=html.slice(html.indexOf('<style id="edukongo-cards-2027">'));
  assert.match(css,/@media screen and \(max-width:850px\)/);
  assert.match(css,/env\(safe-area-inset-bottom,0px\)/);
  assert.match(css,/body\.authenticated #win\{padding-bottom:/);
  assert.match(css,/#ek-tabbar>\[aria-current="page"\]/);
});

test("les nouveaux espaces respectent les rôles autorisés",()=>{
  const rights=html.match(/const RIGHTS=\{[\s\S]*?\};/)?.[0]??"";
  assert.match(rights,/Directeur:Object\.keys\(views\)/);
  assert.match(rights,/"Directeur des études":\["Suivi pédagogique"/);
  assert.doesNotMatch(rights,/"Directeur des études":\[[^\]]*"Comptes élèves"/);
  assert.doesNotMatch(rights,/Enseignant:\[[^\]]*"Comptes élèves"/);
  assert.match(html,/views\["Comptes élèves"\]=\(\)=>\{[\s\S]{0,180}role!=="Directeur"/);
  assert.match(html,/Consultation des résultats scolaires[\s\S]{0,100}Aucune modification des notes depuis cet espace/);
});

test("le menu latéral se referme après une navigation mobile et suit le changement d’écran",()=>{
  assert.match(html,/const mobileMenu=window\.matchMedia\("\(max-width:850px\)"\)/);
  assert.match(html,/sidebarNav\.addEventListener\("click",event=>\{if\(mobileMenu\.matches&&event\.target\.closest\("a"\)\)setSidebar\(true\)\}\)/);
  assert.match(html,/mobileMenu\.addEventListener\("change",\(\)=>setSidebar\(mobileMenu\.matches\)\)/);
  assert.match(html,/sidebarButton\.addEventListener\("click",\(\)=>setSidebar\(!sidebarNav\.hidden\)\)/);
});

test("le suivi pédagogique reste consultatif et utilise l’année scolaire active",()=>{
  const start=html.indexOf('views["Suivi pédagogique"]=()=>{');
  const end=html.indexOf("const RIGHTS=",start);
  assert.ok(start>=0&&end>start);
  const view=html.slice(start,end);
  assert.match(view,/year=schoolYear\(\)/);
  assert.match(view,/average\(st\.id,term\.value,year\)/);
  assert.match(view,/term\.onchange=cls\.onchange=draw/);
  assert.doesNotMatch(view,/\b(?:btn|form|save|writeGrades|persist)\s*\(/);
});
