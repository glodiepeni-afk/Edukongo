-- EduKongo — tarifs actuels : trimestriel 1 600 FCFA, annuel 2 600 FCFA.
-- Migration à examiner et appliquer séparément après validation de la PR.
-- Les anciennes demandes restent identifiables : plan_code NULL conserve l'ancienne
-- interprétation tarifaire (2 600/4 800 trimestriel, 5 200 annuel).
begin;

alter table public.edukongo_payment_orders
  add column if not exists plan_code text;
alter table public.edukongo_manual_payment_requests
  add column if not exists plan_code text;

alter table public.edukongo_payment_orders
  drop constraint if exists edukongo_payment_orders_plan_code_check;
alter table public.edukongo_payment_orders
  add constraint edukongo_payment_orders_plan_code_check
  check (plan_code is null or plan_code in ('quarterly','yearly'));

alter table public.edukongo_manual_payment_requests
  drop constraint if exists edukongo_manual_payment_requests_plan_code_check;
alter table public.edukongo_manual_payment_requests
  add constraint edukongo_manual_payment_requests_plan_code_check
  check (plan_code is null or plan_code in ('quarterly','yearly'));

create or replace function public.edukongo_payment_create_order(
  p_school_id uuid,p_provider text,p_phone text,p_amount integer
) returns jsonb
language plpgsql security definer set search_path = '' as $function$
declare v_order public.edukongo_payment_orders; v_plan text;
begin
  if auth.uid() is null then raise exception 'Connexion requise' using errcode='42501'; end if;
  if p_provider not in ('MTN','AIRTEL') then raise exception 'Opérateur invalide'; end if;
  if p_phone !~ '^242[0-9]{9}$' then raise exception 'Numéro invalide : utilisez le format 242XXXXXXXXX'; end if;
  if p_amount not in (1600,2600) then raise exception 'Forfait invalide'; end if;
  if not exists(select 1 from public.edukongo_school_admins a where a.school_id=p_school_id and a.user_id=auth.uid()) then
    raise exception 'Vous ne gérez pas cette école' using errcode='42501';
  end if;
  if exists(select 1 from public.edukongo_platform_school_controls c where c.school_id=p_school_id and c.status='suspended') then
    raise exception 'Cet établissement est suspendu';
  end if;
  v_plan:=case when p_amount=1600 then 'quarterly' else 'yearly' end;
  insert into public.edukongo_payment_orders(school_id,created_by,provider,phone,amount,plan_code)
  values(p_school_id,auth.uid(),p_provider,p_phone,p_amount,v_plan) returning * into v_order;
  return jsonb_build_object('order_id',v_order.id,'amount',v_order.amount,'currency',v_order.currency,
    'provider',v_order.provider,'status',v_order.status);
end $function$;

create or replace function public.edukongo_manual_payment_create(
  p_school_id uuid,p_email text,p_phone text,p_provider text,p_reference text,p_otp_hash text,p_amount integer
) returns jsonb
language plpgsql security definer set search_path = '' as $function$
declare v_id uuid; v_plan text;
begin
  if auth.uid() is null then raise exception 'Connexion requise' using errcode='42501'; end if;
  if not exists(select 1 from public.edukongo_school_admins a where a.school_id=p_school_id and a.user_id=auth.uid()) then
    raise exception 'Vous ne gérez pas cette école' using errcode='42501';
  end if;
  if exists(select 1 from public.edukongo_platform_school_controls c where c.school_id=p_school_id and c.status='suspended') then
    raise exception 'Cet établissement est suspendu';
  end if;
  if p_phone !~ '^242[0-9]{9}$' or p_provider not in ('MTN','AIRTEL')
    or char_length(trim(coalesce(p_reference,''))) not between 4 and 120
    or p_otp_hash !~ '^[a-f0-9]{64}$' or p_amount not in (1600,2600) then
    raise exception 'Informations de paiement invalides';
  end if;
  if exists(select 1 from public.edukongo_manual_payment_requests
    where created_by=auth.uid() and status in ('pending_email_verification','pending_owner_review')
      and created_at>now()-interval '15 minutes') then
    raise exception 'Une demande est déjà en cours. Réessayez dans quelques minutes.';
  end if;
  -- Sérialise les demandes portant sur une même référence opérateur.
  -- Une référence déjà déclarée ne peut pas servir à financer une seconde école/demande.
  perform pg_advisory_xact_lock(hashtextextended(
    'edukongo-manual-payment:'||p_provider||':'||lower(trim(p_reference)),0));
  if exists(select 1 from public.edukongo_manual_payment_requests
    where provider=p_provider and lower(trim(transaction_reference))=lower(trim(p_reference))) then
    raise exception 'Cette référence de transaction a déjà été déclarée. Vérifiez le reçu auprès de l’opérateur.';
  end if;
  v_plan:=case when p_amount=1600 then 'quarterly' else 'yearly' end;
  insert into public.edukongo_manual_payment_requests(
    school_id,created_by,requester_email,customer_phone,provider,transaction_reference,
    otp_hash,otp_expires_at,amount,plan_code
  ) values(
    p_school_id,auth.uid(),lower(trim(p_email)),p_phone,p_provider,trim(p_reference),
    p_otp_hash,now()+interval '10 minutes',p_amount,v_plan
  ) returning id into v_id;
  return jsonb_build_object('request_id',v_id,'expires_in_seconds',600);
end $function$;

create or replace function public.edukongo_manual_payment_owner_decide(
  p_request_id uuid,p_approve boolean,p_note text default ''
) returns jsonb
language plpgsql security definer set search_path = '' as $function$
declare v public.edukongo_manual_payment_requests; v_exp timestamptz; v_period interval; v_plan text;
begin
  if not public.edukongo_platform_owner_check() then raise exception 'Accès propriétaire refusé' using errcode='42501'; end if;
  select * into v from public.edukongo_manual_payment_requests where id=p_request_id for update;
  if not found then raise exception 'Demande introuvable'; end if;
  if v.status<>'pending_owner_review' then raise exception 'Cette demande n’est plus en attente'; end if;
  -- Dernière barrière lors de l'approbation, y compris pour les demandes historiques.
  perform pg_advisory_xact_lock(hashtextextended(
    'edukongo-manual-payment:'||v.provider||':'||lower(trim(v.transaction_reference)),0));
  if exists(select 1 from public.edukongo_manual_payment_requests
    where id<>v.id and provider=v.provider
      and lower(trim(transaction_reference))=lower(trim(v.transaction_reference))
      and status='approved') then
    raise exception 'Cette référence a déjà été utilisée pour un paiement approuvé.';
  end if;
  if v.plan_code='yearly' then
    v_period:=interval '12 months'; v_plan:='Abonnement annuel';
  elsif v.plan_code='quarterly' then
    v_period:=interval '3 months'; v_plan:='Abonnement trimestriel';
  else
    -- Anciennes demandes déjà enregistrées avant l'introduction de plan_code.
    v_period:=case when v.amount=5200 then interval '12 months' else interval '3 months' end;
    v_plan:=case when v.amount=5200 then 'Ancien abonnement annuel' else 'Ancien abonnement trimestriel' end;
  end if;
  if p_approve then
    insert into public.edukongo_school_subscriptions(
      school_id,status,plan_name,amount,currency,started_at,expires_at,last_payment_reference,updated_at
    ) values(v.school_id,'active',v_plan,v.amount,'XAF',now(),now()+v_period,'MANUAL-'||v.transaction_reference,now())
    on conflict(school_id) do update set status='active',plan_name=excluded.plan_name,amount=excluded.amount,currency='XAF',
      started_at=coalesce(public.edukongo_school_subscriptions.started_at,now()),
      expires_at=greatest(coalesce(public.edukongo_school_subscriptions.expires_at,now()),now())+v_period,
      last_payment_reference='MANUAL-'||v.transaction_reference,updated_at=now()
    returning expires_at into v_exp;
    update public.edukongo_manual_payment_requests set status='approved',reviewed_at=now(),
      reviewed_by=auth.uid(),review_note=left(coalesce(p_note,''),1000) where id=v.id;
    perform public.edukongo_platform_owner_audit_write('manual_payment_approved','manual_payment',v.id::text,
      jsonb_build_object('school_id',v.school_id,'amount',v.amount,'plan_code',v.plan_code,'transaction_reference',v.transaction_reference));
    return jsonb_build_object('success',true,'status','approved','expires_at',v_exp,'amount',v.amount,'plan',v_plan);
  else
    update public.edukongo_manual_payment_requests set status='rejected',reviewed_at=now(),
      reviewed_by=auth.uid(),review_note=left(coalesce(p_note,''),1000) where id=v.id;
    perform public.edukongo_platform_owner_audit_write('manual_payment_rejected','manual_payment',v.id::text,
      jsonb_build_object('school_id',v.school_id,'reason',left(coalesce(p_note,''),1000)));
    return jsonb_build_object('success',true,'status','rejected');
  end if;
end $function$;

create or replace function public.edukongo_payment_apply_callback(
  p_reference text,p_status text,p_amount integer,p_provider text,p_payload jsonb
) returns jsonb
language plpgsql security definer set search_path = '' as $function$
declare v_order public.edukongo_payment_orders; v_period interval; v_plan text;
begin
  select * into v_order from public.edukongo_payment_orders where openpay_reference=p_reference for update;
  if not found then raise exception 'Référence de paiement inconnue'; end if;
  if p_amount<>v_order.amount or p_provider<>v_order.provider then raise exception 'Montant ou opérateur non conforme'; end if;
  if v_order.plan_code='yearly' then
    v_period:=interval '12 months'; v_plan:='Abonnement annuel';
  elsif v_order.plan_code='quarterly' then
    v_period:=interval '3 months'; v_plan:='Abonnement trimestriel';
  else
    -- Compatibilité avec les commandes historiques sans code de forfait.
    v_period:=case when v_order.amount=5200 then interval '12 months' else interval '3 months' end;
    v_plan:=case when v_order.amount=5200 then 'Ancien abonnement annuel' else 'Ancien abonnement trimestriel' end;
  end if;
  if p_status='success' then
    if v_order.status<>'success' then
      update public.edukongo_payment_orders set status='success',paid_at=coalesce(paid_at,now()),
        raw_callback=coalesce(p_payload,'{}'::jsonb),updated_at=now() where id=v_order.id;
      insert into public.edukongo_school_subscriptions(
        school_id,status,plan_name,amount,currency,started_at,expires_at,last_payment_reference,updated_at
      ) values(v_order.school_id,'active',v_plan,v_order.amount,'XAF',now(),now()+v_period,p_reference,now())
      on conflict(school_id) do update set status='active',plan_name=excluded.plan_name,amount=excluded.amount,currency='XAF',
        started_at=coalesce(public.edukongo_school_subscriptions.started_at,now()),
        expires_at=greatest(coalesce(public.edukongo_school_subscriptions.expires_at,now()),now())+v_period,
        last_payment_reference=p_reference,updated_at=now();
    end if;
  elsif p_status in ('failed','cancelled') then
    update public.edukongo_payment_orders set status=case when p_status='cancelled' then 'cancelled' else 'failed' end,
      raw_callback=coalesce(p_payload,'{}'::jsonb),updated_at=now()
    where id=v_order.id and status<>'success';
  else
    update public.edukongo_payment_orders set status='pending',raw_callback=coalesce(p_payload,'{}'::jsonb),
      updated_at=now() where id=v_order.id and status<>'success';
  end if;
  return jsonb_build_object('received',true,'order_id',v_order.id,'status',p_status);
end $function$;


-- Corriger la vérification OTP : une exception après UPDATE annulerait aussi
-- l'incrément du compteur. Les refus sont donc retournés sans lever d'exception.
create or replace function public.edukongo_manual_payment_verify(
  p_request_id uuid,p_otp_hash text
) returns jsonb
language plpgsql security definer set search_path = '' as $function$
declare v public.edukongo_manual_payment_requests; v_attempts integer;
begin
  select * into v from public.edukongo_manual_payment_requests
    where id=p_request_id and created_by=auth.uid() for update;
  if not found then raise exception 'Demande introuvable' using errcode='42501'; end if;
  if v.status<>'pending_email_verification' then
    return jsonb_build_object('success',false,'error','Cette demande a déjà été vérifiée ou clôturée');
  end if;
  if v.otp_expires_at<now() then
    update public.edukongo_manual_payment_requests set status='expired',otp_hash=null where id=v.id;
    return jsonb_build_object('success',false,'error','Code expiré. Recommencez la demande.');
  end if;
  if v.otp_attempts>=5 then
    return jsonb_build_object('success',false,'error','Trop de tentatives. Recommencez la demande.');
  end if;
  if v.otp_hash is distinct from p_otp_hash then
    update public.edukongo_manual_payment_requests set otp_attempts=otp_attempts+1 where id=v.id
      returning otp_attempts into v_attempts;
    return jsonb_build_object('success',false,'error',
      case when v_attempts>=5 then 'Trop de tentatives. Recommencez la demande.' else 'Code incorrect' end,
      'attempts_remaining',greatest(0,5-v_attempts));
  end if;
  update public.edukongo_manual_payment_requests set status='pending_owner_review',
    verified_at=now(),otp_hash=null,otp_expires_at=null where id=v.id;
  return jsonb_build_object('success',true,'status','pending_owner_review');
end $function$;


-- Exposer le code de forfait à la console propriétaire. Le montant seul ne suffit
-- plus à distinguer un ancien trimestre à 2 600 FCFA du nouvel abonnement annuel.
create or replace function public.edukongo_manual_payment_owner_list()
returns jsonb
language plpgsql stable security definer set search_path = '' as $function$
declare v jsonb;
begin
  if not public.edukongo_platform_owner_check() then
    raise exception 'Accès propriétaire refusé' using errcode='42501';
  end if;
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at asc),'[]'::jsonb) into v
  from (
    select id,school_id,created_by,requester_email,customer_phone,transaction_reference,
      amount,plan_code,currency,status,verified_at,created_at,review_note
    from public.edukongo_manual_payment_requests
    where status in ('pending_owner_review','approved','rejected')
    order by created_at desc limit 100
  ) x;
  return v;
end $function$;


-- Verrouiller explicitement les droits des nouvelles signatures SECURITY DEFINER.
-- Les fonctions appelées par les utilisateurs sont réservées aux sessions authentifiées.
revoke all on function public.edukongo_payment_create_order(uuid,text,text,text,integer)
  from public, anon, authenticated;
grant execute on function public.edukongo_payment_create_order(uuid,text,text,text,integer)
  to authenticated;

revoke all on function public.edukongo_manual_payment_create(uuid,text,text,text,text,text,text,integer)
  from public, anon, authenticated;
grant execute on function public.edukongo_manual_payment_create(uuid,text,text,text,text,text,text,integer)
  to authenticated;

revoke all on function public.edukongo_manual_payment_verify(uuid,text)
  from public, anon, authenticated;
grant execute on function public.edukongo_manual_payment_verify(uuid,text)
  to authenticated;

revoke all on function public.edukongo_manual_payment_owner_decide(uuid,boolean,text)
  from public, anon, authenticated;
grant execute on function public.edukongo_manual_payment_owner_decide(uuid,boolean,text)
  to authenticated;

revoke all on function public.edukongo_manual_payment_owner_list()
  from public, anon, authenticated;
grant execute on function public.edukongo_manual_payment_owner_list()
  to authenticated;

-- Seul le rôle serveur peut appliquer un retour de paiement OpenPay.
-- La fonction modifie les commandes et les abonnements sans identité utilisateur.
revoke all on function public.edukongo_payment_apply_callback(text,text,integer,text,jsonb)
  from public, anon, authenticated;
grant execute on function public.edukongo_payment_apply_callback(text,text,integer,text,jsonb)
  to service_role;

-- Désactiver les anciennes signatures RPC qui ne reçoivent pas le montant.
-- Sans ce retrait, un client authentifié pourrait encore appeler les anciennes
-- fonctions et contourner les nouveaux tarifs et contrôles anti-réutilisation.
revoke all on function public.edukongo_payment_create_order(uuid,text,text)
  from public, anon, authenticated;
revoke all on function public.edukongo_manual_payment_create(uuid,text,text,text,text,text)
  from public, anon, authenticated;

commit;
