import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createDocumentConfiguration } from "../src/document-configuration.mjs";

const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");
const block = (from, to) => html.slice(html.indexOf(from), html.indexOf(to));

test("le modèle de l'établissement survit à la synchronisation", () => {
  const { flat, unflat } = new Function(`${block("const flat=d=>", "const stableJson=")}\nreturn {flat,unflat};`)();
  const bulletin = createDocumentConfiguration("bulletin", "bulletin-trimestriel", { footer: "Pied" });
  const data = { students: [], grades: [], payments: [], attendance: {}, schoolProfile: { documents: { bulletin } } };
  assert.deepEqual(unflat(flat(data)).schoolProfile.documents.bulletin, bulletin);
});

test("le bulletin utilise le modèle sans décision ni rang inventés", () => {
  const reports = block("function reports(){", "function balances(){");
  assert.match(reports, /createDocumentConfiguration\("bulletin"/);
  assert.match(reports, /!complete\?"Non calculé"/);
  assert.doesNotMatch(reports, /Admis\(e\)/);
});

test("aucune mention nationale n'est déduite avec des seuils universels non vérifiés", () => {
  const reports = block("function reports(){", "function balances(){");
  assert.doesNotMatch(reports, /const mention\s*=|Très bien|Passable|Insuffisant/);
  assert.doesNotMatch(reports, /cell\("Mention"/);
  assert.match(reports, /À décider par le conseil de classe/);
});

test("l'enregistrement du modèle part de la configuration existante pour préserver ses options", () => {
  const reports = block("function reports(){", "function balances(){");
  assert.match(reports, /validateDocumentConfiguration\(current\)/);
  assert.match(reports, /return current/);
  assert.match(reports, /updateDocumentConfiguration\(base/);
});

test("le modèle des reçus est enregistré par établissement et synchronisable", () => {
  const { flat, unflat } = new Function(`${block("const flat=d=>", "const stableJson=")}\nreturn {flat,unflat};`)();
  const receipt = createDocumentConfiguration("receipt", "recu-simple", { label: "Quittance personnalisée", footer: "Document à conserver" });
  const data = { students: [], grades: [], payments: [], attendance: {}, schoolProfile: { documents: { receipt } } };
  assert.deepEqual(unflat(flat(data)).schoolProfile.documents.receipt, receipt);
});

test("les reçus utilisent le modèle configuré sans modifier leur numéro officiel", () => {
  const fees = block("function fees(){", "async function backup(){");
  assert.match(fees, /createDocumentConfiguration\("receipt","recu-simple"\)/);
  assert.match(fees, /updateDocumentConfiguration\(base/);
  assert.match(fees, /ENREGISTREMENT NON VALIDÉ · NON OFFICIEL/);
  assert.match(fees, /FICHE INTERNE DE PAIEMENT/);
  assert.match(fees, /ne constitue pas une quittance officielle/);
  assert.match(fees, /Reçu officiel indisponible/);
  assert.match(fees, /status:"local_unverified"/);
  assert.match(fees, /p\.status==="server_confirmed"/);
  assert.match(fees, /Numéro officiel/);
  assert.match(fees, /Imprimer la quittance/);
  assert.doesNotMatch(fees, /Imprimer le reçu/);
  assert.doesNotMatch(fees, /String\(p\.no\)\.padStart\(4,"0"\)/);
  assert.match(fees, /enabled=key=>\["receiptNumber","amount"\]\.includes\(key\)\|\|model\.fields\[key\]!==false/);
  assert.doesNotMatch(fees, /receiptNumber:"Numéro du reçu",date:/);
  assert.match(fees, /model\.footer\|\|"Merci de conserver ce reçu\."/);
  assert.match(fees, /role==="Directeur"\?\[receiptModelPanel\(\)\]/);
});

test("la synchronisation de caisse passe par la confirmation dédiée et non par l’écriture générale", () => {
  const sync = html.slice(html.indexOf('const patch=Object.fromEntries(writable.map(k=>[k,merged[k]]));'));
  assert.match(sync, /role==="Caissier"/);
  assert.match(sync, /edukongo_cashier_payment_confirm/);
  assert.match(sync, /status==="local_unverified"/);
  assert.match(sync, /else\{\s*saved=role==="Enseignant"/);
  assert.doesNotMatch(sync.slice(0,sync.indexOf('else{')), /edukongo_staff_write/);
});

test("la synchronisation de direction ne réécrit jamais directement l’historique des paiements", () => {
  const start=html.indexOf("views.Synchronisation=()=>{");
  const end=html.indexOf('views["Comptes élèves"]',start);
  const director=html.slice(start,end);
  assert.match(director, /const serverSnapshot=\{\.\.\.merged,payments:serverPayments\}/);
  assert.match(director, /edukongo_cashier_payment_confirm/);
  assert.match(director, /localLegacyPayments/);
  assert.match(director, /writePrivate\(localStorage,baseKey,canonical\)/);
});

test("les reçus locaux orphelins restent non validés et ne sont pas réémis automatiquement", () => {
  assert.match(html, /orphanedConfirmed/);
  assert.match(html, /status:"legacy_local_unverified"/);
  assert.match(html, /payment\?\.status==="local_unverified"/);
  assert.match(html, /p\.status!==undefined&&p\.status!=="server_confirmed"\?"Non validé"/);
});

test("un enregistrement synchronisé ne devient officiel qu’après confirmation serveur et numéro positif", () => {
  const fees = block("function fees(){", "async function backup(){");
  assert.match(fees, /confirmed\.status!=="server_confirmed"/);
  assert.match(fees, /Number\.isSafeInteger\(Number\(confirmed\.receiptNumber\?\?confirmed\.no\)\)/);
  assert.match(fees, /Le serveur n’a pas confirmé le paiement ni attribué de numéro officiel/);
  assert.match(fees, /p\.status!==undefined&&p\.status!=="server_confirmed"\?"Non validé"/);
  assert.match(fees, /payments\(\)\.filter\(paymentIsCounted\)\.reduce/);
});

test("les paiements locaux non confirmés ne sont jamais comptés comme encaissés", () => {
  assert.match(html, /const paymentIsCounted=p=>p\?\.status===undefined\|\|p\?\.status==="server_confirmed"/);
  const balances = block("function balances(){", "function fees(){");
  assert.match(balances, /paymentIsCounted\(p\)/);
  assert.match(html, /filter\(paymentIsCounted\)\.reduce/);
  assert.match(html, /p\.status!==undefined&&p\.status!=="server_confirmed"\?"Non validé"/);
  assert.doesNotMatch(html, /no:Math\.max\(0,\.\.\.db\.payments/);
});

test("les contrôles de fusion reconnaissent le numéro officiel historique ou le champ receiptNumber", () => {
  assert.match(html, /const paymentReceiptNumber=p=>Number\(p\?\.receiptNumber\?\?p\?\.no\)/);
  const merge = block("function merge3(", "function makeTeacherScope(");
  assert.match(merge, /paymentReceiptNumber\(payment\)/);
  const backup = block("function backup(){", "function congoHolidays(");
  assert.match(backup, /paymentReceiptNumber\(payment\)/);
  assert.match(backup, /legacy-receipt/);
  assert.match(backup, /Fusion impossible : deux paiements portent le même numéro de reçu/);
  assert.match(backup, /paymentByKey=new Map\(\)/);
  assert.match(backup, /previous&&!sameValue\(previous,payment\)/);
  assert.match(backup, /legacy-receipt/);
  assert.match(backup, /legacy-content/);
  assert.match(backup, /stableJson\(payment\)/);
  assert.match(backup, /une identité de paiement historique contient des informations différentes/);
  assert.match(backup, /une identité de paiement historique contient des informations différentes/);
});


test("les sauvegardes sont validées avant filtrage ou fusion", () => {
  const start=html.indexOf("const isRecord=value=>");
  const end=html.indexOf("\ntry{const raw=localStorage",start);
  const validate=new Function(`${html.slice(start,end)}\nreturn valid;`)();
  const base={students:[{id:"s1"}],grades:[{sid:"s1",subject:"Math"}],payments:[{id:"p1"}],attendance:{"2027-01-01":{s1:true}}};
  assert.equal(validate(base),true);
  assert.equal(validate({...base,students:[null]}),false);
  assert.equal(validate({...base,grades:[[]]}),false);
  assert.equal(validate({...base,payments:[null]}),false);
  assert.equal(validate({...base,attendance:{"2027-01-01":null}}),false);
  assert.equal(validate({...base,subjectAttendance:[]} ),false);
  assert.equal(validate({...base,subjects:{CM2:["Math",7]}}),false);
  assert.equal(validate({...base,teachers:[]}),false);
  assert.equal(validate({...base,schoolProfile:[]}),false);
  assert.equal(validate({...base,events:[null]}),false);
  assert.equal(validate({...base,school:42}),false);
  assert.equal(validate({...base,demo:"yes"}),false);
  const data="data:application/pdf;base64,SGVsbG8=";
  assert.equal(validate({...base,payments:[{id:"p1",attachment:{name:"preuve.pdf",type:"application/pdf",data}}]}),true);
  assert.equal(validate({...base,payments:[{id:"p1",attachment:{name:"preuve.pdf",type:"application/pdf",data:"data:text/html;base64,SGVsbG8="}}]}),false);
  assert.equal(validate({...base,payments:[{id:"p1",attachment:{name:"preuve.pdf",type:"application/pdf",data:"data:application/pdf;base64,SGVsbG8=",size:99}}]}),false);
  assert.equal(validate({...base,incidents:[{id:"i1",attachment:{name:"preuve.svg",type:"image/svg+xml",data:"data:image/svg+xml;base64,PHN2Zz48L3N2Zz4="}}]}),false);
  assert.equal(validate({...base,events:[{id:"e1",attachment:{name:"sujet.pdf",type:"application/pdf",data}}]}),true);
  assert.equal(validate({...base,incidents:[{id:"i1",attachment:{name:"preuve.bmp",type:"image/bmp",data:"data:image/bmp;base64,SGVsbG8="}}]}),true);
  assert.equal(validate({...base,payments:[{id:"p1",attachment:{name:"vide.pdf",type:"application/pdf",data:"data:application/pdf;base64,",size:0}}]}),true);
  assert.equal(validate({...base,events:[{id:"e1",attachment:{name:"sujet.exe",type:"application/x-msdownload",data:"data:application/x-msdownload;base64,SGVsbG8="}}]}),false);
  const oversized="A".repeat(4*Math.ceil((900*1024+1)/3));
  assert.equal(validate({...base,payments:[{id:"p1",attachment:{name:"gros.pdf",type:"application/pdf",data:"data:application/pdf;base64,"+oversized}}]}),false);
});

test("les sauvegardes importées sont validées avant le filtrage enseignant", () => {
  const backup=block("async function backup(){", "function congoHolidays(");
  assert.ok(backup.indexOf("if(!valid(rawData))throw 0;")<backup.indexOf("makeTeacherScope(db).filter(rawData)"));
});

test("les pièces jointes SVG actives sont refusées dès la sélection",()=>{
  const picker=block("function evidencePicker(", "function incidents(");
  assert.ok(picker.includes('type!=="image/svg+xml"'));
  assert.ok(html.includes('allowedImage=/^image\\/(?!svg\\+xml$)[a-z0-9][a-z0-9.+-]*$/'));
});