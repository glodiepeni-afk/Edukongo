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
  assert.ok(html.includes(String.raw`split(/\\s+/)[0]`));
});
