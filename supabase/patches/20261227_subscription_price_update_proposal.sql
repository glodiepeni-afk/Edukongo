-- PROPOSITION DE MISE À JOUR TARIFAIRE EDUKONGO
-- NE PAS APPLIQUER EN PRODUCTION SANS REVUE ET PLAN DE DÉPLOIEMENT.
-- Nouveaux tarifs : 1 600 XAF / 3 mois ; 2 600 XAF / 12 mois.
-- Avant ce changement, 2 600 XAF correspondait au trimestre.
-- Les durées sont stockées explicitement pour préserver les anciens paiements.
-- Les anciennes signatures RPC restent compatibles pendant le déploiement progressif.

begin;

alter table public.edukongo_payment_orders add column if not exists plan_months integer;
alter table public.edukongo_manual_payment_requests add column if not exists plan_months integer;
alter table public.edukongo_school_subscriptions add column if not exists plan_months integer;

-- Backfill historique : avant les nouveaux forfaits, 1 600 FCFA correspondait
-- au parcours mensuel historique (30 jours), 2 600/4 800 au trimestre,
-- et 5 200 à l'année. Ne jamais requalifier un ancien 1 600 en trimestre.
update public.edukongo_payment_orders
set plan_months = case when amount = 5200 then 12 when amount = 1600 then 1 when amount in (2600,4800) then 3 else null end
where plan_months is null;
update public.edukongo_manual_payment_requests
set plan_months = case when amount = 5200 then 12 when amount = 1600 then 1 when amount in (2600,4800) then 3 else null end
where plan_months is null;
update public.edukongo_school_subscriptions
set plan_months = case
  when plan_name ilike '%annuel%' then 12
  when plan_name ilike '%trimestriel%' then 3
  when plan_name ilike '%mensuel%' then 1
  when amount = 5200 then 12
  when amount = 1600 then 1
  when amount in (2600,4800) then 3
  else null
end
where plan_months is null;

-- Fail closed rather than silently assigning an unknown historical duration.
do $guard$
begin
  if exists(select 1 from public.edukongo_payment_orders where plan_months not in (1,3,12) or plan_months is null)
    or exists(select 1 from public.edukongo_manual_payment_requests where plan_months not in (1,3,12) or plan_months is null)
    or exists(select 1 from public.edukongo_school_subscriptions where plan_months not in (1,3,12) or plan_months is null) then
    raise exception 'Migration tarif interrompue : durée historique inconnue ou invalide. Examiner les lignes avant reprise.';
  end if;
end
$guard$;

alter table public.edukongo_payment_orders alter column plan_months set default 3;
alter table public.edukongo_payment_orders alter column plan_months set not null;
alter table public.edukongo_manual_payment_requests alter column plan_months set default 3;
alter table public.edukongo_manual_payment_requests alter column plan_months set not null;
alter table public.edukongo_school_subscriptions alter column plan_months set default 3;
alter table public.edukongo_school_subscriptions alter column plan_months set not null;

-- Constrain persisted durations, while retaining the historical one-month plan.
do $constraints$
begin
  if not exists(select 1 from pg_constraint where conname='edukongo_payment_orders_plan_months_check') then
    alter table public.edukongo_payment_orders
      add constraint edukongo_payment_orders_plan_months_check check (plan_months in (1,3,12));
  end if;
  if not exists(select 1 from pg_constraint where conname='edukongo_manual_payment_requests_plan_months_check') then
    alter table public.edukongo_manual_payment_requests
      add constraint edukongo_manual_payment_requests_plan_months_check check (plan_months in (1,3,12));
  end if;
  if not exists(select 1 from pg_constraint where conname='edukongo_school_subscriptions_plan_months_check') then
    alter table public.edukongo_school_subscriptions
      add constraint edukongo_school_subscriptions_plan_months_check check (plan_months in (1,3,12));
  end if;
end
$constraints$;

-- Keep legacy table defaults at 2 600 XAF. New clients must send amount and duration explicitly.

-- New RPC signature: explicit duration disambiguates new 2 600 annual payments.
create or replace function public.edukongo_payment_create_order(
  p_school_id uuid, p_provider text, p_phone text, p_amount integer, p_plan_months integer
) returns jsonb
language plpgsql security definer set search_path to ''
as $function$
declare v_order public.edukongo_payment_orders;
begin
  if auth.uid() is null then raise exception 'Connexion requise' using errcode='42501'; end if;
  if p_provider not in ('MTN','AIRTEL') then raise exception 'Opérateur invalide'; end if;
  if p_phone !~ '^242[0-9]{9}$' then raise exception 'Numéro invalide : utilisez le format 242XXXXXXXXX'; end if;
  if not ((p_amount=1600 and p_plan_months=3) or (p_amount=2600 and p_plan_months=12)) then
    raise exception 'Forfait ou durée invalide';
  end if;
  if not exists(select 1 from public.edukongo_school_admins a where a.school_id=p_school_id and a.user_id=auth.uid()) then
    raise exception 'Vous ne gérez pas cette école' using errcode='42501';
  end if;
  if exists(select 1 from public.edukongo_platform_school_controls c where c.school_id=p_school_id and c.status='suspended') then
    raise exception 'Cet établissement est suspendu';
  end if;
  insert into public.edukongo_payment_orders(school_id,created_by,provider,phone,amount,plan_months)
  values(p_school_id,auth.uid(),p_provider,p_phone,p_amount,p_plan_months)
  returning * into v_order;
  return jsonb_build_object(
    'order_id',v_order.id,'amount',v_order.amount,'plan_months',v_order.plan_months,
    'currency',v_order.currency,'provider',v_order.provider,'status',v_order.status
  );
end
$function$;

revoke all on function public.edukongo_payment_create_order(uuid,text,text,integer,integer) from public, anon;
grant execute on function public.edukongo_payment_create_order(uuid,text,text,integer,integer) to authenticated;

-- Legacy 4-argument RPC: 2 600 FCFA garde son ancienne signification trimestrielle.
create or replace function public.edukongo_payment_create_order(
  p_school_id uuid, p_provider text, p_phone text, p_amount integer
) returns jsonb
language plpgsql security definer set search_path to ''
as $function$
declare v_order public.edukongo_payment_orders; v_months integer;
begin
  if auth.uid() is null then raise exception 'Connexion requise' using errcode='42501'; end if;
  if p_provider not in ('MTN','AIRTEL') then raise exception 'Opérateur invalide'; end if;
  if p_phone !~ '^242[0-9]{9}$' then raise exception 'Numéro invalide : utilisez le format 242XXXXXXXXX'; end if;
  if p_amount not in (1600,2600,4800,5200) then raise exception 'Forfait historique invalide'; end if;
  if not exists(select 1 from public.edukongo_school_admins a where a.school_id=p_school_id and a.user_id=auth.uid()) then
    raise exception 'Vous ne gérez pas cette école' using errcode='42501';
  end if;
  if exists(select 1 from public.edukongo_platform_school_controls c where c.school_id=p_school_id and c.status='suspended') then
    raise exception 'Cet établissement est suspendu';
  end if;
  v_months := case when p_amount=5200 then 12 when p_amount=1600 then 1 else 3 end;
  insert into public.edukongo_payment_orders(school_id,created_by,provider,phone,amount,plan_months)
  values(p_school_id,auth.uid(),p_provider,p_phone,p_amount,v_months)
  returning * into v_order;
  return jsonb_build_object(
    'order_id',v_order.id,'amount',v_order.amount,'plan_months',v_order.plan_months,
    'currency',v_order.currency,'provider',v_order.provider,'status',v_order.status
  );
end
$function$;

-- Legacy 3-argument RPC: new default quarterly price.
create or replace function public.edukongo_payment_create_order(
  p_school_id uuid, p_provider text, p_phone text
) returns jsonb
language plpgsql security definer set search_path to ''
as $function$
begin
  -- Preserve the historical three-argument contract: 2 600 XAF / 3 months.
  return public.edukongo_payment_create_order(p_school_id,p_provider,p_phone,2600);
end
$function$;

-- New manual RPC signature with explicit duration.
create or replace function public.edukongo_manual_payment_create(
  p_school_id uuid, p_email text, p_phone text, p_provider text,
  p_reference text, p_otp_hash text, p_amount integer, p_plan_months integer
) returns jsonb
language plpgsql security definer set search_path to ''
as $function$
declare v_id uuid;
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
    or p_otp_hash !~ '^[a-f0-9]{64}$'
    or not ((p_amount=1600 and p_plan_months=3) or (p_amount=2600 and p_plan_months=12)) then
    raise exception 'Informations de paiement invalides';
  end if;
  if exists(select 1 from public.edukongo_manual_payment_requests
    where created_by=auth.uid() and status in ('pending_email_verification','pending_owner_review')
    and created_at>now()-interval '15 minutes') then
    raise exception 'Une demande est déjà en cours. Réessayez dans quelques minutes.';
  end if;
  insert into public.edukongo_manual_payment_requests(
    school_id,created_by,requester_email,customer_phone,provider,
    transaction_reference,otp_hash,otp_expires_at,amount,plan_months
  ) values(
    p_school_id,auth.uid(),lower(trim(p_email)),p_phone,p_provider,
    trim(p_reference),p_otp_hash,now()+interval '10 minutes',p_amount,p_plan_months
  ) returning id into v_id;
  return jsonb_build_object('request_id',v_id,'expires_in_seconds',600);
end
$function$;

-- Legacy 7-argument RPC: preserve 2 600 FCFA as quarterly for old app versions.
create or replace function public.edukongo_manual_payment_create(
  p_school_id uuid, p_email text, p_phone text, p_provider text,
  p_reference text, p_otp_hash text, p_amount integer
) returns jsonb
language plpgsql security definer set search_path to ''
as $function$
declare v_id uuid; v_months integer;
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
    or p_otp_hash !~ '^[a-f0-9]{64}$' or p_amount not in (1600,2600,4800,5200) then
    raise exception 'Informations de paiement invalides';
  end if;
  if exists(select 1 from public.edukongo_manual_payment_requests
    where created_by=auth.uid() and status in ('pending_email_verification','pending_owner_review')
    and created_at>now()-interval '15 minutes') then
    raise exception 'Une demande est déjà en cours. Réessayez dans quelques minutes.';
  end if;
  v_months := case when p_amount=5200 then 12 when p_amount=1600 then 1 else 3 end;
  insert into public.edukongo_manual_payment_requests(
    school_id,created_by,requester_email,customer_phone,provider,
    transaction_reference,otp_hash,otp_expires_at,amount,plan_months
  ) values(
    p_school_id,auth.uid(),lower(trim(p_email)),p_phone,p_provider,
    trim(p_reference),p_otp_hash,now()+interval '10 minutes',p_amount,v_months
  ) returning id into v_id;
  return jsonb_build_object('request_id',v_id,'expires_in_seconds',600);
end
$function$;

revoke all on function public.edukongo_manual_payment_create(uuid,text,text,text,text,text,integer,integer) from public, anon;
grant execute on function public.edukongo_manual_payment_create(uuid,text,text,text,text,text,integer,integer) to authenticated;

-- Legacy 6-argument RPC: new default quarterly price.
create or replace function public.edukongo_manual_payment_create(
  p_school_id uuid, p_email text, p_phone text, p_provider text,
  p_reference text, p_otp_hash text
) returns jsonb
language plpgsql security definer set search_path to ''
as $function$
begin
  -- Preserve the historical six-argument contract: 2 600 XAF / 3 months.
  return public.edukongo_manual_payment_create(
    p_school_id,p_email,p_phone,p_provider,p_reference,p_otp_hash,2600
  );
end
$function$;

create or replace function public.edukongo_manual_payment_owner_list()
returns jsonb
language plpgsql stable security definer set search_path to ''
as $function$
declare v jsonb;
begin
  if not public.edukongo_platform_owner_check() then
    raise exception 'Accès propriétaire refusé' using errcode='42501';
  end if;
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at asc),'[]'::jsonb) into v
  from (
    select id,school_id,created_by,requester_email,customer_phone,transaction_reference,
      amount,plan_months,currency,status,verified_at,created_at,review_note
    from public.edukongo_manual_payment_requests
    where status in ('pending_owner_review','approved','rejected')
    order by created_at desc limit 100
  ) x;
  return v;
end
$function$;

create or replace function public.edukongo_manual_payment_owner_decide(
  p_request_id uuid, p_approve boolean, p_note text default ''
) returns jsonb
language plpgsql security definer set search_path to ''
as $function$
declare v public.edukongo_manual_payment_requests; v_exp timestamptz; v_period interval; v_plan text;
begin
  if not public.edukongo_platform_owner_check() then raise exception 'Accès propriétaire refusé' using errcode='42501'; end if;
  select * into v from public.edukongo_manual_payment_requests where id=p_request_id for update;
  if not found then raise exception 'Demande introuvable'; end if;
  if v.status<>'pending_owner_review' then raise exception 'Cette demande n’est plus en attente'; end if;
  if v.plan_months not in (1,3,12) then raise exception 'Durée du forfait invalide'; end if;
  v_period := make_interval(months => v.plan_months);
  v_plan := case when v.plan_months=12 then 'Abonnement annuel'
    when v.plan_months=1 then 'Abonnement mensuel' else 'Abonnement trimestriel' end;
  if p_approve then
    insert into public.edukongo_school_subscriptions(
      school_id,status,plan_name,amount,plan_months,currency,started_at,expires_at,last_payment_reference,updated_at
    ) values(
      v.school_id,'active',v_plan,v.amount,v.plan_months,'XAF',now(),now()+v_period,'MANUAL-'||v.transaction_reference,now()
    )
    on conflict(school_id) do update set
      status='active',plan_name=excluded.plan_name,amount=excluded.amount,plan_months=excluded.plan_months,currency='XAF',
      started_at=coalesce(public.edukongo_school_subscriptions.started_at,now()),
      expires_at=greatest(coalesce(public.edukongo_school_subscriptions.expires_at,now()),now())+v_period,
      last_payment_reference='MANUAL-'||v.transaction_reference,updated_at=now()
    returning expires_at into v_exp;
    update public.edukongo_manual_payment_requests
      set status='approved',reviewed_at=now(),reviewed_by=auth.uid(),review_note=left(coalesce(p_note,''),1000)
      where id=v.id;
    perform public.edukongo_platform_owner_audit_write(
      'manual_payment_approved','manual_payment',v.id::text,
      jsonb_build_object('school_id',v.school_id,'amount',v.amount,'plan_months',v.plan_months,'transaction_reference',v.transaction_reference)
    );
    return jsonb_build_object('success',true,'status','approved','expires_at',v_exp,'amount',v.amount,'plan_months',v.plan_months,'plan',v_plan);
  else
    update public.edukongo_manual_payment_requests
      set status='rejected',reviewed_at=now(),reviewed_by=auth.uid(),review_note=left(coalesce(p_note,''),1000)
      where id=v.id;
    perform public.edukongo_platform_owner_audit_write(
      'manual_payment_rejected','manual_payment',v.id::text,
      jsonb_build_object('school_id',v.school_id,'reason',left(coalesce(p_note,''),1000))
    );
    return jsonb_build_object('success',true,'status','rejected');
  end if;
end
$function$;

create or replace function public.edukongo_payment_apply_callback(
  p_reference text, p_status text, p_amount integer, p_provider text, p_payload jsonb
) returns jsonb
language plpgsql security definer set search_path to ''
as $function$
declare v_order public.edukongo_payment_orders; v_period interval; v_plan text;
begin
  select * into v_order from public.edukongo_payment_orders where openpay_reference=p_reference for update;
  if not found then raise exception 'Référence de paiement inconnue'; end if;
  if p_amount<>v_order.amount or p_provider<>v_order.provider then raise exception 'Montant ou opérateur non conforme'; end if;
  if v_order.plan_months not in (1,3,12) then raise exception 'Durée du forfait invalide'; end if;
  v_period := make_interval(months => v_order.plan_months);
  v_plan := case when v_order.plan_months=12 then 'Abonnement annuel'
    when v_order.plan_months=1 then 'Abonnement mensuel' else 'Abonnement trimestriel' end;
  if p_status='success' then
    if v_order.status<>'success' then
      update public.edukongo_payment_orders
        set status='success',paid_at=coalesce(paid_at,now()),raw_callback=coalesce(p_payload,'{}'::jsonb),updated_at=now()
        where id=v_order.id;
      insert into public.edukongo_school_subscriptions(
        school_id,status,plan_name,amount,plan_months,currency,started_at,expires_at,last_payment_reference,updated_at
      ) values(
        v_order.school_id,'active',v_plan,v_order.amount,v_order.plan_months,'XAF',now(),now()+v_period,p_reference,now()
      )
      on conflict(school_id) do update set
        status='active',plan_name=excluded.plan_name,amount=excluded.amount,plan_months=excluded.plan_months,currency='XAF',
        started_at=coalesce(public.edukongo_school_subscriptions.started_at,now()),
        expires_at=greatest(coalesce(public.edukongo_school_subscriptions.expires_at,now()),now())+v_period,
        last_payment_reference=p_reference,updated_at=now();
    end if;
  elsif p_status in ('failed','cancelled') then
    update public.edukongo_payment_orders
      set status=case when p_status='cancelled' then 'cancelled' else 'failed' end,
          raw_callback=coalesce(p_payload,'{}'::jsonb),updated_at=now()
      where id=v_order.id and status<>'success';
  else
    update public.edukongo_payment_orders
      set status='pending',raw_callback=coalesce(p_payload,'{}'::jsonb),updated_at=now()
      where id=v_order.id and status in ('created','pending');
  end if;
  return jsonb_build_object('received',true,'order_id',v_order.id,'status',p_status,'plan_months',v_order.plan_months);
end
$function$;

-- This RPC is the privileged endpoint called only by the verified callback Edge Function.
-- Never expose it to browser roles: it can activate a subscription.
revoke all on function public.edukongo_payment_apply_callback(text,text,integer,text,jsonb)
  from public, anon, authenticated;
grant execute on function public.edukongo_payment_apply_callback(text,text,integer,text,jsonb)
  to service_role;

commit;
