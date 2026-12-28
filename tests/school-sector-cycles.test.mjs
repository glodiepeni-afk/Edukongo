import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const app = readFileSync(new URL("../index.html", import.meta.url), "utf8");
const registrationPatch = readFileSync(
  new URL("../supabase/patches/20261228_school_sector_cycles_registration_proposal.sql", import.meta.url),
  "utf8"
);

const start = app.indexOf("function schoolEnrollment(container)");
const end = app.indexOf("\nfunction platformAdmin(container)", start);
assert.ok(start >= 0 && end > start, "le parcours d'inscription doit être présent");
const enrollment = app.slice(start, end);

test("l'inscription guide le responsable par des pages et conserve les demandes existantes", () => {
  assert.match(enrollment, /1\. Identité de l’établissement/);
  assert.match(enrollment, /2\. Secteur d’enseignement/);
  assert.match(enrollment, /3\. Cycles réellement proposés/);
  assert.match(enrollment, /Récapitulatif et confirmation/);
  assert.match(enrollment, /renderRequests\(\)/);
  assert.match(enrollment, /Précédent/);
});

test("les secteurs et cycles sont indépendants et les cycles simples sont acceptés", () => {
  assert.match(enrollment, /educationSector="general"/);
  assert.match(enrollment, /technicalCycles=\[\]/);
  assert.match(enrollment, /educationSector!=="technical"/);
  assert.match(enrollment, /educationSector!=="general"/);
  assert.match(enrollment, /college:"Collège",lycee:"Lycée"/);
  assert.match(enrollment, /Un collège seul ou un lycée seul est accepté/);
  assert.match(enrollment, /Parcours général/);
  assert.match(enrollment, /Parcours technique et professionnel/);
});

test("les cycles de même niveau restent configurés séparément par parcours", () => {
  assert.match(enrollment, /academicSetup=\{general:\{\},technical:\{\}\}/);
  assert.match(enrollment, /academicSetup\[p\.track\]\[p\.cycle\]/);
  assert.match(enrollment, /Ateliers et équipements pédagogiques/);
  assert.match(enrollment, /Pratiques, stages et périodes en entreprise/);
  assert.match(enrollment, /Matières enseignées/);
});

test("le client transmet le nouveau contrat RPC sans les anciens paramètres non persistés", () => {
  assert.match(enrollment, /p_name:schoolName\.trim\(\)/);
  assert.match(enrollment, /p_manager_title:managerTitle/);
  assert.match(enrollment, /p_education_sector:educationSector/);
  assert.match(enrollment, /p_general_cycles:generalCycles/);
  assert.match(enrollment, /p_technical_cycles:technicalCycles/);
  assert.match(enrollment, /p_academic_setup:academicSetup/);
  assert.match(enrollment, /missingIndex=pages\.findIndex/);
  assert.match(enrollment, /classes et les matières ou filières principales/);
  assert.doesNotMatch(enrollment, /p_school_type/);
});

test("la proposition SQL reste additive et garde le RPC historique à un argument", () => {
  assert.match(registrationPatch, /add column if not exists education_sector text/i);
  assert.match(registrationPatch, /add column if not exists general_cycles text\[\]/i);
  assert.match(registrationPatch, /add column if not exists technical_cycles text\[\]/i);
  assert.match(registrationPatch, /add column if not exists academic_setup jsonb/i);
  assert.match(registrationPatch, /L'ancien RPC à un seul argument reste utilisable/i);
  assert.doesNotMatch(registrationPatch, /drop function[^;]*edukongo_request_school/i);
  assert.match(registrationPatch, /edukongo_request_school\(\s*p_name text,\s*p_manager_title text,\s*p_education_sector text,\s*p_general_cycles text\[\],\s*p_technical_cycles text\[\],\s*p_academic_setup jsonb/s);
});

test("le serveur refuse les combinaisons incohérentes et les cycles non reconnus", () => {
  assert.match(registrationPatch, /Compte e-mail confirmé requis/);
  assert.match(registrationPatch, /Cycle général non reconnu/);
  assert.match(registrationPatch, /Cycle technique non reconnu/);
  assert.match(registrationPatch, /Classes et matières principales requises/);
  assert.match(registrationPatch, /Classes et filières principales requises/);
  assert.match(registrationPatch, /Les cycles ne correspondent pas au secteur sélectionné/);
  assert.match(registrationPatch, /is distinct from 'object'/);
  assert.match(registrationPatch, /education_sector='mixed'.*cardinality\(v_technical\)>0/s);
});

test("l'approbation copie le parcours validé dans le dossier initial de l'école", () => {
  assert.match(registrationPatch, /initial_data:=initial_data\|\|pg_catalog\.jsonb_build_object/);
  assert.match(registrationPatch, /'education_sector',r\.education_sector/);
  assert.match(registrationPatch, /'general_cycles',r\.general_cycles/);
  assert.match(registrationPatch, /'technical_cycles',r\.technical_cycles/);
  assert.match(registrationPatch, /'schoolType',legacy_school_type/);
  assert.match(registrationPatch, /schoolProfile.*managerTitle/s);
  assert.match(registrationPatch, /'academic_setup',r\.academic_setup/);
  assert.match(registrationPatch, /for update/i);
});

test("le nouveau RPC est réservé aux comptes authentifiés", () => {
  assert.match(registrationPatch, /revoke all on function public\.edukongo_request_school\(text,text,text,text\[\],text\[\],jsonb\) from public, anon/i);
  assert.match(registrationPatch, /grant execute on function public\.edukongo_request_school\(text,text,text,text\[\],text\[\],jsonb\) to authenticated/i);
});
