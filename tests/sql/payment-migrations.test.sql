\set ON_ERROR_STOP on
\i tests/sql/stubs.sql
do $roles$ begin create role service_role; exception when duplicate_object then null; end $roles$;
grant usage on schema auth, public to service_role;
insert into auth.users(id,email,email_confirmed_at) values
 ('00000000-0000-0000-0000-0000000000a1','director@school.test',now()),
 ('00000000-0000-0000-0000-0000000000b1','owner@edukongo.test',now());
\i EduKongo-Supabase.sql
insert into public.edukongo_schools(id,name) values
 ('10000000-0000-0000-0000-0000000000a1','Établissement test paiements');
insert into public.edukongo_school_admins(school_id,user_id) values
 ('10000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000a1');
create table public.edukongo_platform_school_controls(school_id uuid primary key references public.edukongo_schools(id),status text not null default 'active');
create table public.edukongo_platform_owners(user_id uuid primary key references auth.users(id));
create table public.edukongo_platform_audit(id bigint generated always as identity primary key,actor_id uuid,action text,target_type text,target_id text,details jsonb default '{}'::jsonb);
insert into public.edukongo_platform_owners values ('00000000-0000-0000-0000-0000000000b1');
create function public.edukongo_platform_owner_check() returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from public.edukongo_platform_owners where user_id=(select auth.uid())) $$;
create function public.edukongo_platform_owner_audit_write(p_action text,p_target_type text default null,p_target_id text default null,p_details jsonb default '{}'::jsonb) returns bigint language plpgsql security definer set search_path='' as $$ declare v bigint; begin insert into public.edukongo_platform_audit(actor_id,action,target_type,target_id,details) values((select auth.uid()),p_action,p_target_type,p_target_id,coalesce(p_details,'{}'::jsonb)) returning id into v; return v; end $$;
\i EduKongo-OpenPay.sql
\i EduKongo-Paiement-MTN-Manuel.sql
\i EduKongo-Paiement-MTN-Airtel-Migration.sql
insert into public.edukongo_payment_orders(id,school_id,created_by,amount,currency,provider,phone,status,openpay_reference) values
 ('20000000-0000-0000-0000-0000000000a1','10000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000a1',2600,'XAF','MTN','242060000001','pending','OLD-OPENPAY-REF');
insert into public.edukongo_manual_payment_requests(id,school_id,created_by,requester_email,customer_phone,transaction_reference,amount,provider,status) values
 ('30000000-0000-0000-0000-0000000000a1','10000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000a1','director@school.test','242060000001','OLD-MANUAL-REF',2600,'MTN','pending_owner_review');
\i EduKongo-Tarifs-2027.sql
do $migration$ begin
 if not exists(select 1 from public.edukongo_payment_orders where id='20000000-0000-0000-0000-0000000000a1' and amount=2600 and status='pending' and plan_code is null) then raise exception 'ECHEC : commande OpenPay historique modifiée ou reclassée'; end if;
 if not exists(select 1 from public.edukongo_manual_payment_requests where id='30000000-0000-0000-0000-0000000000a1' and amount=2600 and status='pending_owner_review' and plan_code is null) then raise exception 'ECHEC : demande manuelle historique modifiée ou reclassée'; end if;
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
end $callback$;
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
select 'OK : migrations paiement, historique, permissions, idempotence OpenPay, références et OTP' as result;
