import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const html=readFileSync(new URL("../index.html",import.meta.url),"utf8");
const start=html.indexOf("const flat="),end=html.indexOf("const PREFS=",start);
assert.ok(start>=0&&end>start,"Bloc de synchronisation introuvable");
const {flat,unflat,merge3,syncConflicts}=new Function(html.slice(start,end)+";return {flat,unflat,merge3,syncConflicts}")();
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
test("l’ordre des propriétés JSON ne crée pas de conflit",()=>{
  const base=seed(),local=copy(base),remote=copy(base);
  remote.students[0]={cls:"3e",name:"Élève A",id:"s1"};
  assert.equal(syncConflicts(base,local,remote).length,0);
});

test("aucune donnée de démonstration n'est définie ou chargée au démarrage",()=>{
  assert.doesNotMatch(html,/const demo\s*=\s*\(/);
  assert.match(html,/else db=\{students:\[\],attendance:\{\},grades:\[\],payments:\[\],incidents:\[\],events:\[\],schoolProfile:\{\}\}/);
});


test("les matières et les paramètres de modèles de documents survivent au cycle flat/unflat",()=>{
  const source={...seed(),subjects:{"3e":["Mathématiques","Physique"]},
    schoolProfile:{name:"École test",documentTemplates:{
      bulletin:{presetId:"bulletin-trimestriel",title:"Bulletin personnalisé",fields:{rank:false}},
      receipt:{presetId:"recu-partiel",title:"Reçu partiel",fields:{payer:true}}
    }}};
  const roundTrip=unflat(flat(source));
  assert.deepEqual(roundTrip.subjects,source.subjects);
  assert.deepEqual(roundTrip.schoolProfile,source.schoolProfile);
});

test("la fusion conserve les paramètres de documents si l'autre appareil modifie une autre rubrique",()=>{
  const base={...seed(),schoolProfile:{documentTemplates:{bulletin:{presetId:"bulletin-trimestriel",title:"Bulletin"}}}};
  const local=copy(base),remote=copy(base);
  local.schoolProfile.documentTemplates.bulletin.title="Bulletin personnalisé";
  remote.attendance={"2026-12-02":{s1:true}};
  const merged=merge3(base,local,remote);
  assert.equal(merged.schoolProfile.documentTemplates.bulletin.title,"Bulletin personnalisé");
  assert.equal(merged.attendance["2026-12-02"].s1,true);
});

test("deux modifications concurrentes du profil déclenchent un conflit atomique",()=>{
  const base={...seed(),schoolProfile:{documentTemplates:{bulletin:{title:"Bulletin"}}}};
  const local=copy(base),remote=copy(base);
  local.schoolProfile.documentTemplates.bulletin.title="Bulletin A";
  remote.schoolProfile.documentTemplates.bulletin.title="Bulletin B";
  assert.equal(syncConflicts(base,local,remote).length,1);
  assert.equal(merge3(base,local,remote,"local").schoolProfile.documentTemplates.bulletin.title,"Bulletin A");
  assert.equal(merge3(base,local,remote,"remote").schoolProfile.documentTemplates.bulletin.title,"Bulletin B");
});
