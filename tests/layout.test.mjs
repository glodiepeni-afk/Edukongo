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
