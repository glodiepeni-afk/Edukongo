import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const html=readFileSync(new URL("../index.html",import.meta.url),"utf8");
const start=html.indexOf("const flat="),end=html.indexOf("const PREFS=",start);
assert.ok(start>=0&&end>start,"Bloc de synchronisation introuvable");
const {merge3,syncConflicts}=new Function('const paymentReceiptNumber=p=>Number(p?.receiptNumber??p?.no);\n'+html.slice(start,end)+";return {merge3,syncConflicts}")();
const seed=()=>({school:"École test",students:[{id:"s1",name:"Élève A",cls:"3e"}],
  attendance:{},grades:[{sid:"s1",term:"1",subject:"Mathématiques",note:10,coef:2}],payments:[]});
const copy=x=>structuredClone(x);

test("les changements indépendants sont fusionnés",()=>{
  const base=seed(),local=copy(base),remote=copy(base);
  local.attendance={"2026-12-01":{s1:true}};remote.students[0].name="Élève B";
  assert.equal(syncConflicts(base,local,remote).length,0);
  const merged=merge3(base,local,remote);
  assert.equal(merged.students[0].name,"Élève B");
  assert.equal(merged.attendance["2026-12-01"].s1,true);
});
test("les deux choix de conflit sont respectés",()=>{
  const base=seed(),local=copy(base),remote=copy(base);
  local.grades[0].note=12;remote.grades[0].note=14;
  assert.equal(syncConflicts(base,local,remote).length,1);
  assert.equal(merge3(base,local,remote,"local").grades[0].note,12);
  assert.equal(merge3(base,local,remote,"remote").grades[0].note,14);
});
test("une suppression distante ne ressuscite pas une note inchangée",()=>{
  const base=seed(),local=copy(base),remote=copy(base);remote.grades=[];
  assert.equal(merge3(base,local,remote).grades.length,0);
});
test("une suppression locale est conservée si le serveur n’a pas changé",()=>{
  const base=seed(),local=copy(base),remote=copy(base);local.grades=[];
  assert.equal(merge3(base,local,remote,"remote").grades.length,0);
});
test("deux années scolaires d'une même matière restent distinctes en synchronisation",()=>{
  const base=seed(),local=copy(base),remote=copy(base);
  base.grades=[];
  local.grades=[{sid:"s1",schoolYear:"2025-2026",term:"1",subject:"Mathématiques",note:12}];
  remote.grades=[{sid:"s1",schoolYear:"2026-2027",term:"1",subject:"Mathématiques",note:15}];
  assert.equal(syncConflicts(base,local,remote).length,0);
  const merged=merge3(base,local,remote);
  assert.equal(merged.grades.length,2);
  assert.deepEqual(merged.grades.map(g=>g.schoolYear).sort(),["2025-2026","2026-2027"]);
});

test("les notes historiques sans année conservent une identité legacy",()=>{
  const base=seed(),local=copy(base),remote=copy(base);
  base.grades=[];
  local.grades=[{sid:"s1",term:"1",subject:"Mathématiques",note:10}];
  remote.grades=[{sid:"s1",schoolYear:"2026-2027",term:"1",subject:"Mathématiques",note:15}];
  assert.equal(syncConflicts(base,local,remote).length,0);
  const merged=merge3(base,local,remote);
  assert.equal(merged.grades.length,2);
  assert.ok(merged.grades.some(g=>!g.schoolYear));
  assert.ok(merged.grades.some(g=>g.schoolYear==="2026-2027"));
});

test("l'import fusionné des sauvegardes distingue les années scolaires",()=>{
  assert.ok(html.includes('x=>[x.sid,x.schoolYear??"legacy",x.term,x.subject.toLowerCase()].join("|")'));
});

test("l’ordre des propriétés JSON ne crée pas de conflit",()=>{
  const base=seed(),local=copy(base),remote=copy(base);
  remote.students[0]={cls:"3e",name:"Élève A",id:"s1"};
  assert.equal(syncConflicts(base,local,remote).length,0);
});

test("aucune donnée de démonstration n'est définie ou chargée au démarrage",()=>{
  assert.doesNotMatch(html,/const demo\s*=\s*\(/);
  assert.match(html,/else db=\{students:\[\],attendance:\{\},grades:\[\],payments:\[\],incidents:\[\],events:\[\],schoolProfile:\{\}\}/);
});

test("les paiements historiques utilisent receiptNumber pour leur identité de synchronisation",()=>{
  const base=seed(),local=copy(base),remote=copy(base);
  local.payments=[{sid:"s1",date:"2026-12-01",receiptNumber:4,amount:100}];
  remote.payments=[{sid:"s1",date:"2026-12-01",receiptNumber:5,amount:200}];
  assert.equal(syncConflicts(base,local,remote).length,0);
  const merged=merge3(base,local,remote);
  assert.equal(merged.payments.length,2);
  assert.deepEqual(merged.payments.map(p=>p.receiptNumber).sort(),[4,5]);
});

test("les paiements historiques sans numéro ne sont pas confondus par date et élève",()=>{
  const base=seed(),local=copy(base),remote=copy(base);
  local.payments=[{sid:"s1",date:"2026-12-01",amount:100,motif:"Scolarité"}];
  remote.payments=[{sid:"s1",date:"2026-12-01",amount:200,motif:"Transport"}];
  assert.equal(syncConflicts(base,local,remote).length,0);
  assert.equal(merge3(base,local,remote).payments.length,2);
});
