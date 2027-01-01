import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const html=readFileSync(new URL("../index.html",import.meta.url),"utf8");
const openpay=readFileSync(new URL("../supabase/functions/edukongo-openpay-start/index.ts",import.meta.url),"utf8");
const manual=readFileSync(new URL("../supabase/functions/edukongo-manual-mtn/index.ts",import.meta.url),"utf8");
const edge=manual;
const sql=readFileSync(new URL("../EduKongo-Tarifs-2027.sql",import.meta.url),"utf8");
const callback=readFileSync(new URL("../supabase/functions/edukongo-openpay-callback/index.ts",import.meta.url),"utf8");

test("les forfaits affichés respectent les tarifs actuels",()=>{
  assert.match(html,/Trimestriel · 1 600 FCFA \/ 90 jours/);
  assert.match(html,/Annuel · 2 600 FCFA \/ 12 mois/);
  assert.doesNotMatch(html,/Trimestriel · 2 600 FCFA|Annuel · 5 200 FCFA/);
});

test("OpenPay et paiement manuel acceptent uniquement les nouveaux tarifs",()=>{
  assert.match(openpay,/\[1600, 2600\]\.includes\(amount\)/);
  assert.match(manual,/\[1600, 2600\]\.includes\(amount\)/);
});

test("les nouveaux paiements conservent le type de forfait et les anciens restent interprétables",()=>{
  assert.match(sql,/add column if not exists plan_code text/);
  assert.match(sql,/v_plan:=case when p_amount=1600 then 'quarterly' else 'yearly' end/);
  assert.match(sql,/if v_order\.plan_code='yearly' then/);
  assert.match(sql,/Anciennes demandes déjà enregistrées avant l'introduction de plan_code/);
  assert.match(sql,/v_period:=case when v\.amount=5200 then interval '12 months' else interval '3 months' end/);
  assert.match(sql,/v_order\.amount=5200 then interval '12 months' else interval '3 months'/);
});

test("une référence de paiement manuel ne peut financer deux demandes",()=>{
  assert.match(sql,/pg_advisory_xact_lock\(hashtextextended\(/);
  assert.match(sql,/where provider=p_provider and lower\(trim\(transaction_reference\)\)=lower\(trim\(p_reference\)\)/);
  assert.match(sql,/and status='approved'/);
  assert.match(sql,/Cette référence de transaction a déjà été déclarée/);
  assert.match(sql,/Cette référence a déjà été utilisée pour un paiement approuvé/);
});

test("la confirmation de paiement affiche le forfait réellement activé, sans confondre les anciens montants",()=>{
  assert.match(html,/const decision=await rpc\("edukongo_manual_payment_owner_decide"/);
  assert.match(html,/decision\?\.plan\?\?"Abonnement activé"/);
  assert.doesNotMatch(html,/\[2600,5200\]\.includes\(Number\(r\.amount\)\)/);
});

test("les anciennes signatures RPC sans montant ne restent pas appelables par les clients",()=>{
  assert.match(sql,/revoke all on function public\.edukongo_payment_create_order\(uuid,text,text\)\s+from public, anon, authenticated/i);
  assert.match(sql,/revoke all on function public\.edukongo_manual_payment_create\(uuid,text,text,text,text,text\)\s+from public, anon, authenticated/i);
});

test("les horodatages des signatures OpenPay acceptent bien les chiffres décimaux",()=>{
  assert.match(callback,/!\/\^\[0-9\]\+\$\//);
  assert.doesNotMatch(callback,/\\\\d\+/);
});

test("la limite OTP persiste les tentatives incorrectes sans exception transactionnelle",()=>{
  assert.match(sql,/update public\.edukongo_manual_payment_requests set otp_attempts=otp_attempts\+1[\s\S]*?returning otp_attempts into v_attempts/);
  assert.match(sql,/attempts_remaining/);
  assert.match(sql,/Trop de tentatives\. Recommencez la demande\./);
  assert.match(edge,/if \(result\?\.success !== true\) return json\(\{ error: result\?\.error/);
});

test("la console propriétaire distingue les nouveaux forfaits des anciennes demandes de même montant",()=>{
  assert.match(sql,/edukongo_manual_payment_owner_list\(\)[\s\S]*?amount,plan_code,currency/);
  assert.match(html,/r\.plan_code==="yearly"\?"Annuel · 12 mois"/);
  assert.match(html,/r\.plan_code==="quarterly"\?"Trimestriel · 90 jours"/);
  assert.match(html,/Number\(r\.amount\)===5200\?"Ancien annuel · 12 mois"/);
});

test("les RPC de paiement SECURITY DEFINER ont des droits explicites et minimaux",()=>{
  assert.match(sql,/revoke all on function public\\.edukongo_payment_create_order\\(uuid,text,text,integer\\)\\s+from public, anon, authenticated/i);
  assert.match(sql,/grant execute on function public\\.edukongo_payment_create_order\\(uuid,text,text,integer\\)\\s+to authenticated/i);
  assert.match(sql,/revoke all on function public\\.edukongo_manual_payment_create\\(uuid,text,text,text,text,text,integer\\)\\s+from public, anon, authenticated/i);
  assert.match(sql,/grant execute on function public\\.edukongo_manual_payment_create\\(uuid,text,text,text,text,text,integer\\)\\s+to authenticated/i);
  assert.match(sql,/revoke all on function public\\.edukongo_manual_payment_verify\\(uuid,text\\)\\s+from public, anon, authenticated/i);
  assert.match(sql,/grant execute on function public\\.edukongo_manual_payment_verify\\(uuid,text\\)\\s+to authenticated/i);
  assert.match(sql,/revoke all on function public\\.edukongo_manual_payment_owner_decide\\(uuid,boolean,text\\)\\s+from public, anon, authenticated/i);
  assert.match(sql,/grant execute on function public\\.edukongo_manual_payment_owner_decide\\(uuid,boolean,text\\)\\s+to authenticated/i);
  assert.match(sql,/revoke all on function public\\.edukongo_manual_payment_owner_list\\(\\)\\s+from public, anon, authenticated/i);
  assert.match(sql,/grant execute on function public\\.edukongo_manual_payment_owner_list\\(\\)\\s+to authenticated/i);
  assert.match(sql,/revoke all on function public\\.edukongo_payment_apply_callback\\(text,text,integer,text,jsonb\\)\\s+from public, anon, authenticated/i);
  assert.match(sql,/grant execute on function public\\.edukongo_payment_apply_callback\\(text,text,integer,text,jsonb\\)\\s+to service_role/i);
});
