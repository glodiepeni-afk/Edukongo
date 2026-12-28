import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const app=readFileSync(new URL("../index.html",import.meta.url),"utf8");
const ownerPatch=readFileSync(new URL("../supabase/patches/20261228_owner_mfa_enforcement_proposal.sql",import.meta.url),"utf8");
const start=app.indexOf("function platformAdmin(container){");
const end=app.indexOf("\nfunction ",start+10);
assert.ok(start>=0&&end>start,"console propriétaire présente");
const admin=app.slice(start,end);

test("la connexion propriétaire ne contient plus d'adresse ou d'indice codé en dur",()=>{
  assert.doesNotMatch(admin,/glodiepeni@gmail\.com/i);
  assert.doesNotMatch(admin,/ownerEmail\b/);
  assert.doesNotMatch(admin,/toLowerCase\(\)!==/);
  assert.match(admin,/placeholder:"Adresse de connexion"/);
  assert.match(admin,/field\("Identifiant de connexion",email\)/);
  assert.doesNotMatch(admin,/Connecté en tant que/);
});

test("les informations du propriétaire sont masquées dans les vues et journaux",()=>{
  assert.match(admin,/ownerEmailForRedaction=session\.user\?\.email\?\?email\.value\.trim\(\)/);
  assert.match(admin,/const safeOwnerLabel=value=>/);
  assert.match(admin,/const safeOwnerValue=value=>/);
  assert.match(admin,/safeOwnerLabel\(r\.email/);
  assert.match(admin,/safeOwnerLabel\(a\.actor_email/);
  assert.match(admin,/safeOwnerValue\(a\.details/);
  assert.match(admin,/safeOwnerLabel\(d\.email/);
});

test("le parcours TOTP comprend enrôlement, challenge, vérification et annulation",()=>{
  assert.match(admin,/const showOwnerMfa=async/);
  assert.match(admin,/factor_type:"totp"/);
  assert.match(admin,/friendly_name:"EduKongo · Propriétaire"/);
  assert.match(admin,/\/factors\/"\+encodeURIComponent\(factorId\)\+"\/challenge"/);
  assert.match(admin,/\/factors\/"\+encodeURIComponent\(factorId\)\+"\/verify"/);
  assert.match(admin,/challenge_id:challenge\.id,code:digits/);
  assert.match(admin,/Annuler la configuration/);
  assert.match(admin,/undefined,"DELETE"/);
  assert.match(admin,/ownerEmailForRedaction=""/);
});

test("le tableau de bord n'est ouvert qu'après vérification serveur du propriétaire",()=>{
  assert.match(admin,/const showOwnerDashboard=async/);
  assert.match(admin,/edukongo_platform_owner_check/);
  assert.match(admin,/Identité et second facteur vérifiés/);
  assert.match(admin,/token=verified\.access_token/);
});

test("le client peut envoyer une requête Auth DELETE pour annuler un facteur non vérifié",()=>{
  assert.match(app,/const cloudRequest=async\(host,key,token,path,body,method=body===undefined\?"GET":"POST"\)/);
  assert.match(admin,/authApi=\(accessToken,path,body,method\)=>cloudRequest/);
});

test("la proposition serveur exige AAL2 et confirme l'identité propriétaire",()=>{
  assert.match(ownerPatch,/auth\.jwt\(\)->>'aal'/);
  assert.match(ownerPatch,/= 'aal2'/);
  assert.match(ownerPatch,/edukongo_platform_owners/);
  assert.match(ownerPatch,/email_confirmed_at is not null/);
  assert.match(ownerPatch,/actor_id=\(select auth\.uid\(\)\)/);
  assert.doesNotMatch(ownerPatch,/glodiepeni@gmail\.com/i);
});
