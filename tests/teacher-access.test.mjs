import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const html=readFileSync(new URL("../index.html",import.meta.url),"utf8");
const sql=readFileSync(new URL("../EduKongo-Affectations-Enseignants.sql",import.meta.url),"utf8");
const studiesSql=readFileSync(new URL("../EduKongo-Directeur-Etudes.sql",import.meta.url),"utf8");
const invite=readFileSync(new URL("../supabase/functions/edukongo-invite-staff/index.ts",import.meta.url),"utf8");

test("la connexion enseignant exige la vérification serveur des affectations",()=>{
  assert.match(html,/edukongo_teacher_assignments_self/);
  assert.match(html,/activation préalable des nouvelles règles de sécurité/);
});

test("un enseignant ne peut plus envoyer le catalogue des matières ou les événements",()=>{
  assert.match(html,/const staffWritable=\{Enseignant:\["grades","attendance","subjectAttendance"\]/);
  assert.doesNotMatch(html,/const staffWritable=\{Enseignant:\[[^\]]*["']subjects["']/);
});

test("les copies locales enseignant sont filtrées et leur accès hors ligne expire",()=>{
  assert.match(html,/function makeTeacherScope\(remote\)/);
  assert.match(html,/teacherScope=makeTeacherScope\(remote\.data\)/);
  assert.match(html,/teacherScope\.filter\(db\)/);
  assert.match(html,/role==="Enseignant"\?makeTeacherScope\(db\)\.filter\(rawData\)/);
  assert.match(html,/teacherScope\.filter\(recovery\)/);
  assert.match(html,/const allowsGrade=g=>/);
  assert.match(html,/async function restoreVaultSession/);
  assert.match(html,/if\(account\?\.role==="Enseignant"\)/);
  assert.match(html,/edukongo\.teacher\.scope\.verifiedAt/);
  assert.match(html,/age>24\*60\*60\*1000/);
  assert.match(html,/edukongo\.refused\."/);
});

test("les règles serveur limitent les lectures et écritures à l'affectation active",()=>{
  assert.match(sql,/create table if not exists public\.edukongo_teacher_assignments/);
  assert.match(sql,/alter table public\.edukongo_teacher_assignments enable row level security/);
  assert.match(sql,/create or replace function public\.edukongo_teacher_assignments_self/);
  assert.match(sql,/create or replace function public\.edukongo_teacher_assignment_manage/);
  assert.match(sql,/Note hors affectation autorisée/);
  assert.match(sql,/Présence hors classe autorisée/);
  assert.match(sql,/Présence de matière hors affectation autorisée/);
  assert.match(sql,/Aucune affectation active pour ce compte/);
});

test("les rôles enseignants, surveillants et caissiers ne reçoivent pas les coordonnées des responsables",()=>{
  assert.match(sql,/'id',st->'id','name',st->'name','cls',st->'cls'/);
  assert.match(sql,/if r in \('Secrétaire'\) then[\s\S]*?'students',coalesce\(d->'students','\[\]'::jsonb\)/);
  assert.match(sql,/elsif r='Directeur des études' then/);
});

test("les affectations sont révoquées lors du retrait du rôle enseignant",()=>{
  assert.match(sql,/edukongo_revoke_teacher_assignments_on_staff_change/);
  assert.match(sql,/after update of staff_role on public\.edukongo_staff/);
  assert.match(sql,/after delete on public\.edukongo_staff/);
});


test("le directeur des études dispose d'un rôle pédagogique distinct et limité",()=>{
  assert.match(html,/"Directeur des études":\["Suivi pédagogique","Classes","Synchronisation","Recherche","Bulletins","Calendrier et examens","Personnel en ligne","Sauvegarde","Aide","Notifications"\]/);
  assert.match(html,/if\(role==="Directeur des études"\)/);
  assert.match(html,/const staffWritable=\{[^;]*"Directeur des études":\[\]\}/);
  assert.match(sql,/m\.staff_role='Directeur des études'/);
  assert.match(sql,/'Directeur des études' then/);
});


test("le rôle Directeur des études est autorisé par la migration et l’invitation",()=>{
  assert.match(studiesSql,/staff_role in \('Enseignant','Surveillant','Secrétaire','Caissier','Directeur des études'\)/);
  assert.match(studiesSql,/edukongo_director_studies_read/);
  assert.match(invite,/allowedRoles = new Set\(\[[^\]]*"Directeur des études"\]\)/);
  assert.match(sql,/m\.staff_role='Directeur des études'/);
});


test("le directeur des études dispose d’un tableau de suivi pédagogique en lecture seule",()=>{
  assert.match(html,/views\["Suivi pédagogique"\]=\(\)=>/);
  assert.match(html,/"Directeur des études":\["Suivi pédagogique"/);
  assert.match(html,/Aucune modification des notes depuis cet espace/);
  assert.match(html,/function homeBanner|const HOME_ROLES=/);
  assert.match(html,/Suivez les résultats, les classes et les affectations pédagogiques/);
  assert.match(html,/\["Suivi pédagogique","Bulletins","Personnel en ligne"\]/);
});

test("une invitation incomplète ne supprime jamais un compte global potentiellement partagé",()=>{
  assert.match(invite,/if \(roleError\) \{/);
  assert.match(invite,/Ne jamais supprimer un compte global/);
  assert.match(invite,/Aucun accès à cet établissement n’a été accordé/);
  assert.doesNotMatch(invite,/auth\.admin\.deleteUser/);
  assert.doesNotMatch(invite,/Configuration serveur Supabase incomplète/);
});


test("la fusion des sauvegardes ne renumérote jamais les reçus et refuse les collisions",()=>{
  assert.match(html,/const paymentByKey=new Map\\(\\)/);
  assert.match(html,/previous&&!sameValue\\(previous,payment\\)/);
  assert.match(html,/const mergedPayments=\\[\\.\\.\\.paymentByKey\\.values\\(\\)\\]/);
  assert.match(html,/legacy-content/);
  assert.match(html,/legacy-receipt/);
  assert.match(html,/receiptNumbers\\.has\\(receiptNo\\)/);
  assert.match(html,/Les numéros officiels ne seront pas modifiés/);
  assert.doesNotMatch(html,/db\\.payments=join\\(db\\.payments,d\\.payments[^;]*\\.map\\(\\(x,i\\)=>\\(\\{\\.\\.\\.x,no:i\\+1\\}\\)\\)/);
  assert.match(html,/const d=unflat\\(result\\),used=new Set\\(\\);[\\s\\S]*?Fusion impossible : deux paiements portent le même numéro de reçu/);
  assert.doesNotMatch(html,/d\\.payments\\.forEach\\(x=>\\{if\\(used\\.has\\(x\\.no\\)\\)x\\.no=\\+\\+next/);
});

test("les reçus de caisse sont immuables et numérotés par le serveur",()=>{
  assert.match(sql,/Les nouveaux numéros sont\s*attribués ici, sous le verrou de version/);
  assert.match(sql,/Un reçu enregistré ne peut pas être modifié/);
  assert.match(sql,/Paiement invalide ou élève introuvable/);
  assert.match(sql,/v_next_payment_no:=v_next_payment_no\+1/);
  assert.match(html,/await autoSyncHandler\(\);[\s\S]*const confirmed=db\.payments\.find\(item=>item\.id===p\.id\)/);
  assert.match(html,/Le reçu officiel sera disponible après synchronisation/);
});
