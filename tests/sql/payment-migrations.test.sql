\set ON_ERROR_STOP on
\i tests/sql/stubs.sql
do $roles$ begin create role service_role; exception when duplicate_object then null; end $roles$;
grant usage on schema auth, public to service_role;

insert into auth.users(id,email,email_confirmed_at) values
 ('00000000-0000-0000-0000-0000000000a1','director@school.test',now()),
 ('00000000-0000-0000-0000-0000000000b1','owner@edukongo.test',now());

-- Rejoue les migrations de base réellement requises par la chaîne propriétaire/paiement.
\i EduKongo-Supabase.sql
insert into public.edukongo_schools(id,name) values
 ('10000000-0000-0000-0000-0000000000a1','Établissement test paiements');
insert into public.edukongo_school_admins(school_id,user_id) values
 ('10000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000a1');
\i EduKongo-Equipe.sql
\i EduKongo-Inscriptions.sql
\i EduKongo-Portail-Eleves.sql
\i EduKongo-Platform-Owner.sql

-- Initialisation explicite du propriétaire de test après installation du schéma.
insert into public.edukongo_platform_owners(user_id)
 values ('00000000-0000-0000-0000-0000000000b1');
insert into public.edukongo_platform_admins(user_id)
 values ('00000000-0000-0000-0000-0000000000b1')
 on conflict (user_id) do nothing;

select set_config('t.uid','00000000-0000-0000-0000-0000000000b1',false);
do $owner$ begin
 if not public.edukongo_platform_owner_check() then
   raise exception 'ECHEC : propriétaire confirmé non reconnu';
 end if;
 if not has_function_privilege('authenticated','public.edukongo_platform_owner_overview()','EXECUTE')
    or has_function_privilege('anon','public.edukongo_platform_owner_overview()','EXECUTE') then
   raise exception 'ECHEC : droits RPC propriétaire incorrects';
 end if;
 perform public.edukongo_platform_owner_overview();
 if not public.edukongo_platform_owner_plan_save('quarterly-test','Forfait trimestriel test',1600,'quarterly',500,true) then
   raise exception 'ECHEC : sauvegarde du forfait trimestriel refusée';
 end if;
 if not exists(select 1 from public.edukongo_platform_plans where id='quarterly-test' and billing_period='quarterly' and price=1600) then
   raise exception 'ECHEC : forfait trimestriel non enregistré correctement';
 end if;
 perform public.edukongo_platform_owner_audit_write('payment_migration_test','test','owner-check','{}'::jsonb);
 perform public.edukongo_platform_owner_set_school_status(
   '10000000-0000-0000-0000-0000000000a1','suspended','test de sécurité');
 perform public.edukongo_platform_owner_set_school_status(
   '10000000-0000-0000-0000-0000000000a1','active','fin du test');
end $owner$;

\i EduKongo-OpenPay.sql
\i EduKongo-Paiement-MTN-Manuel.sql
\i EduKongo-Paiement-MTN-Airtel-Migration.sql

-- L'historique préexistant est injecté AVANT la migration tarifaire.
insert into public.edukongo_payment_orders(id,school_id,created_by,amount,currency,provider,phone,status,openpay_reference) values
 ('20000000-0000-0000-0000-0000000000a1','10000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000a1',2600,'XAF','MTN','242060000001','pending','OLD-OPENPAY-REF');
insert into public.edukongo_manual_payment_requests(id,school_id,created_by,requester_email,customer_phone,transaction_reference,amount,provider,status) values
 ('30000000-0000-0000-0000-0000000000a1','10000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000a1','director@school.test','242060000001', 'OLD-MANUAL-REF',2600,'MTN','rejected');

\i EduKongo-Tarifs-2027.sql

do $migration$ begin
 if not exists(select 1 from public.edukongo_payment_orders where id='20000000-0000-0000-0000-0000000000a1' and amount=2600 and status='pending' and plan_code is null) then raise exception 'ECHEC : commande OpenPay historique modifiée ou reclassée'; end if;
 if not exists(select 1 from public.edukongo_manual_payment_requests where id='30000000-0000-0000-0000-0000000000a1' and amount=2600 and status='rejected' and plan_code is null) then raise exception 'ECHEC : demande manuelle historique modifiée ou reclassée'; end if;
 if has_function_privilege('authenticated','public.edukongo_payment_create_order(uuid,text,text)','EXECUTE') or has_function_privilege('authenticated','public.edukongo_manual_payment_create(uuid,text,text,text,text,text)','EXECUTE') then raise exception 'ECHEC : une ancienne signature de paiement reste exécutable'; end if;
 if not has_function_privilege('authenticated','public.edukongo_payment_create_order(uuid,text,text,integer)','EXECUTE') or not has_function_privilege('authenticated','public.edukongo_manual_payment_create(uuid,text,text,text,text,text,integer)','EXECUTE') then raise exception 'ECHEC : nouvelles signatures non accessibles'; end if;
 if has_function_privilege('anon','public.edukongo_payment_create_order(uuid,text,text,integer)','EXECUTE') or has_function_privilege('anon','public.edukongo_manual_payment_create(uuid,text,text,text,text,text,integer)','EXECUTE') then raise exception 'ECHEC : rôle anonyme autorisé'; end if;
 if has_function_privilege('authenticated','public.edukongo_payment_apply_callback(text,text,integer,text,jsonb)','EXECUTE') or not has_function_privilege('service_role','public.edukongo_payment_apply_callback(text,text,integer,text,jsonb)','EXECUTE') then raise exception 'ECHEC : droits callback incorrects'; end if;
end $migration$;

do $legacy_amount$ declare rejected boolean:=false; begin
 begin insert into public.edukongo_payment_orders(school_id,created_by,amount,provider,phone) values('10000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000a1',5200,'MTN','242060000001');
 exception when check_violation then rejected:=true; end;
 if not rejected then raise exception 'ECHEC : contrainte historique 5 200 FCFA inattendue'; end if;
end $legacy_amount$;

select set_config('t.uid','00000000-0000-0000-0000-0000000000a1',false);
select public.edukongo_payment_create_order('10000000-0000-0000-0000-0000000000a1','MTN','242060000002',1600);
update public.edukongo_payment_orders set openpay_reference='NEW-OPENPAY-1600' where school_id='10000000-0000-0000-0000-0000000000a1' and amount=1600 and status='created';
select public.edukongo_payment_apply_callback('NEW-OPENPAY-1600','success',1600,'MTN','{"verified":true}');
do $callback$ declare first_exp timestamptz; second_exp timestamptz; begin
 select expires_at into first_exp from public.edukongo_school_subscriptions where school_id='10000000-0000-0000-0000-0000000000a1';
 perform public.edukongo_payment_apply_callback('NEW-OPENPAY-1600','success',1600,'MTN','{"verified":true,"repeat":true}');
 select expires_at into second_exp from public.edukongo_school_subscriptions where school_id='10000000-0000-0000-0000-0000000000a1';
 if first_exp is distinct from second_exp then raise exception 'ECHEC : callback répété prolonge deux fois'; end if;
 if first_exp < now()+interval '89 days' then raise exception 'ECHEC : forfait trimestriel ne dure pas 90 jours'; end if;
end $callback$;

-- Le forfait annuel OpenPay doit rester à 12 mois avec son code explicite.
select public.edukongo_payment_create_order('10000000-0000-0000-0000-0000000000a1','MTN','242060000005',2600);
update public.edukongo_payment_orders
 set openpay_reference='NEW-OPENPAY-2600'
 where school_id='10000000-0000-0000-0000-0000000000a1' and amount=2600 and status='created';
do $openpay_annual$ begin
 if not exists(select 1 from public.edukongo_payment_orders where openpay_reference='NEW-OPENPAY-2600' and plan_code='yearly') then
   raise exception 'ECHEC : commande OpenPay annuelle mal codée';
 end if;
end $openpay_annual$;
select public.edukongo_payment_apply_callback('NEW-OPENPAY-2600','success',2600,'MTN','{"verified":true}');
do $openpay_annual_duration$ declare expiry timestamptz; begin
 select expires_at into expiry from public.edukongo_school_subscriptions where school_id='10000000-0000-0000-0000-0000000000a1';
 if expiry < now()+interval '360 days' then raise exception 'ECHEC : forfait annuel OpenPay inférieur à 12 mois'; end if;
end $openpay_annual_duration$;

select public.edukongo_manual_payment_create('10000000-0000-0000-0000-0000000000a1','director@school.test','242060000003','AIRTEL','UNIQUE-REF-2027','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',2600);
do $duplicate$ declare rejected boolean:=false; begin
 begin perform public.edukongo_manual_payment_create('10000000-0000-0000-0000-0000000000a1','director@school.test','242060000003','AIRTEL','UNIQUE-REF-2027','bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',1600);
 exception when others then rejected:=true; end;
 if not rejected then raise exception 'ECHEC : référence de transaction réutilisée'; end if;
end $duplicate$;
do $otp$ declare request_id uuid; response jsonb; i integer; begin
 select id into request_id from public.edukongo_manual_payment_requests where transaction_reference='UNIQUE-REF-2027';
 for i in 1..5 loop
  response:=public.edukongo_manual_payment_verify(request_id,'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc');
  if (response->>'success')::boolean then raise exception 'ECHEC : code OTP incorrect accepté'; end if;
 end loop;
 if response->>'attempts_remaining'<>'0' then raise exception 'ECHEC : cinquième tentative OTP non bloquée'; end if;
end $otp$;

-- Un second paiement manuel valide vérifie le forfait annuel explicite à 2 600 FCFA.
update public.edukongo_manual_payment_requests
 set status='expired',otp_hash=null,otp_expires_at=null
 where transaction_reference='UNIQUE-REF-2027';
select public.edukongo_manual_payment_create('10000000-0000-0000-0000-0000000000a1','director@school.test','242060000004','MTN','APPROVED-ANNUAL-2027','dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd',2600);
do $manual_approval$ declare request_id uuid; response jsonb; expiry timestamptz; begin
 select id into request_id from public.edukongo_manual_payment_requests where transaction_reference='APPROVED-ANNUAL-2027';
 response:=public.edukongo_manual_payment_verify(request_id,'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd');
 if (response->>'success')::boolean is distinct from true then raise exception 'ECHEC : OTP valide refusé'; end if;
 perform set_config('t.uid','00000000-0000-0000-0000-0000000000b1',false);
 response:=public.edukongo_manual_payment_owner_decide(request_id,true,'validation de test');
 if response->>'plan'<>'Abonnement annuel' then raise exception 'ECHEC : 2 600 FCFA nouveau forfait non reconnu comme annuel'; end if;
 select expires_at into expiry from public.edukongo_school_subscriptions where school_id='10000000-0000-0000-0000-0000000000a1';
 if expiry < now()+interval '360 days' then raise exception 'ECHEC : forfait annuel inférieur à 12 mois'; end if;
end $manual_approval$;

-- Vérification de l'essai gratuit et du verrouillage serveur après échéance.
\i EduKongo-Essai-30-Jours.sql
\i EduKongo-Essai-30-Jours-Personnel.sql
select set_config('t.uid','00000000-0000-0000-0000-0000000000a1',false);
select public.edukongo_school_trial_start('10000000-0000-0000-0000-0000000000a1');
do $trial$ declare access_result jsonb; start_at timestamptz; expiry_at timestamptz; begin
 select trial_started_at,trial_expires_at into start_at,expiry_at
 from public.edukongo_schools where id='10000000-0000-0000-0000-0000000000a1';
 if start_at is null or expiry_at < start_at + interval '29 days 23 hours' then
   raise exception 'ECHEC : essai gratuit de 30 jours non initialisé';
 end if;
 update public.edukongo_school_subscriptions set expires_at=now()-interval '1 second'
 where school_id='10000000-0000-0000-0000-0000000000a1';
 access_result:=public.edukongo_school_access_check('10000000-0000-0000-0000-0000000000a1');
 if (access_result->>'allowed')::boolean is distinct from true or access_result->>'reason'<>'trial' then
   raise exception 'ECHEC : accès refusé pendant l’essai gratuit';
 end if;
 update public.edukongo_schools set trial_expires_at=now()-interval '1 second'
 where id='10000000-0000-0000-0000-0000000000a1';
 access_result:=public.edukongo_school_access_check('10000000-0000-0000-0000-0000000000a1');
 if (access_result->>'allowed')::boolean is distinct from false or access_result->>'reason'<>'trial_expired' then
   raise exception 'ECHEC : établissement non bloqué après expiration de l’essai';
 end if;
end $trial$;

-- Les mêmes règles doivent bloquer le personnel et les élèves, pas uniquement le directeur.
insert into auth.users(id,email,email_confirmed_at) values
 ('00000000-0000-0000-0000-0000000000c1','teacher@school.test',now()),
 ('00000000-0000-0000-0000-0000000000d1','student@school.test',now());
insert into public.edukongo_staff(school_id,user_id,staff_role)
 values('10000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000c1','Enseignant');
insert into public.edukongo_student_accounts(school_id,student_id,user_id,enabled)
 values('10000000-0000-0000-0000-0000000000a1','student-test','00000000-0000-0000-0000-0000000000d1',true);

select set_config('t.uid','00000000-0000-0000-0000-0000000000c1',false);
do $staff_expired$ declare access_result jsonb; denied_read boolean:=false; denied_write boolean:=false; begin
 access_result:=public.edukongo_school_access_check('10000000-0000-0000-0000-0000000000a1');
 if (access_result->>'allowed')::boolean is distinct from false then
   raise exception 'ECHEC : personnel autorisé après expiration';
 end if;
 begin perform public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1');
 exception when insufficient_privilege then denied_read:=true; end;
 if not denied_read then raise exception 'ECHEC : lecture du personnel non bloquée après expiration'; end if;
 begin perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',0,'{}'::jsonb);
 exception when insufficient_privilege then denied_write:=true; end;
 if not denied_write then raise exception 'ECHEC : écriture du personnel non bloquée après expiration'; end if;
end $staff_expired$;

select set_config('t.uid','00000000-0000-0000-0000-0000000000d1',false);
do $student_expired$ declare access_result jsonb; denied boolean:=false; message_text text; begin
 access_result:=public.edukongo_school_access_check('10000000-0000-0000-0000-0000000000a1');
 if (access_result->>'allowed')::boolean is distinct from false then
   raise exception 'ECHEC : élève autorisé après expiration';
 end if;
 begin perform public.edukongo_student_bulletin(null);
 exception when insufficient_privilege then
   get stacked diagnostics message_text = message_text;
   denied:=position('Établissement bloqué' in message_text)>0;
 end;
 if not denied then raise exception 'ECHEC : bulletin élève non bloqué explicitement par expiration'; end if;
end $student_expired$;

-- Un compte sans rattachement ne doit jamais accéder à l'école ; le propriétaire conserve son accès.
insert into auth.users(id,email,email_confirmed_at)
 values ('00000000-0000-0000-0000-0000000000e1','outsider@school.test',now());
select set_config('t.uid','00000000-0000-0000-0000-0000000000e1',false);
do $outsider$ declare denied boolean:=false; begin
 begin perform public.edukongo_school_access_check('10000000-0000-0000-0000-0000000000a1');
 exception when insufficient_privilege then denied:=true; end;
 if not denied then raise exception 'ECHEC : compte non rattaché autorisé dans une école'; end if;
end $outsider$;

select set_config('t.uid','00000000-0000-0000-0000-0000000000b1',false);
do $owner_bypass$ declare access_result jsonb; begin
 access_result:=public.edukongo_school_access_check('10000000-0000-0000-0000-0000000000a1');
 if (access_result->>'allowed')::boolean is distinct from true
    or (access_result->>'bypass')::boolean is distinct from true then
   raise exception 'ECHEC : propriétaire bloqué par expiration de l’école';
 end if;
end $owner_bypass$;

select 'OK : chaîne propriétaire + OpenPay + MTN/Airtel + tarifs + essai 30 jours + blocage directeur/personnel/élèves + séparation des comptes + accès propriétaire' as result;
