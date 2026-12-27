-- PROPOSITION DE MISE À JOUR TARIFAIRE EDUKONGO
-- NO PAS APPLIQUER DIRECTEMENT EN PRODUCTION SANS REVUE ET FENÊTRE DE MAINTENANCE.
-- Nouveau tarif : 1 600 XAF / 3 mois ; 2 600 XAF / 12 mois.
-- Les anciennes transactions validées ne sont pas réécrites.
-- Les commandes échouées historiques restent dans l'historique sans effet sur l'accès.

begin;

-- Les anciennes surcharges sans paramètre montant restent compatibles :
-- elles créent désormais le forfait trimestriel au nouveau prix.
alter table public.edukongo_payment_orders alter column amount set default 1600;
alter table public.edukongo_manual_payment_requests alter column amount set default 1600;
alter table public.edukongo_school_subscriptions alter column amount set default 1600;

create or replace function public.edukongo_payment_create_order(
  p_school_id uuid, p_provider text, p_phone text, p_amount integer
) returns jsonb
language plpgsql security definer set search_path to ''
as $function$
declare v_order public.edukongo_payment_orders;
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
  insert into public.edukongo_payment_orders(school_id,created_by,provider,phone,amount)
  values(p_school_id,auth.uid(),p_provider,p_phone,p_amount) returning * into v_order;
  return jsonb_build_object('order_id',v_order.id,'amount',v_order.amount,'currency',v_order.currency,'provider',v_order.provider,'status',v_order.status);
end
$function$;

-- Compatibilité avec les anciennes applications qui appellent la surcharge à 3 paramètres.
create or replace function public.edukongo_payment_create_order(
  p_school_id uuid, p_provider text, p_phone text
) returns jsonb
language plpgsql security definer set search_path to ''
as $function$
begin
  return public.edukongo_payment_create_order(p_school_id,p_provider,p_phone,1600);
end
$function$;

create or replace function public.edukongo_manual_payment_create(
  p_school_id uuid, p_email text, p_phone text, p_provider text,
  p_reference text, p_otp_hash text, p_amount integer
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
    or p_otp_hash !~ '^[a-f0-9]{64}$' or p_amount not in (1600,2600) then
    raise exception 'Informations de paiement invalides';
  end if;
  if exists(select 1 from public.edukongo_manual_payment_requests
    where created_by=auth.uid() and status in ('pending_email_verification','pending_owner_review')
    and created_at>now()-interval '15 minutes') then
    raise exception 'Une demande est déjà en cours. Réessayez dans quelques minutes.';
  end if;
  insert into public.edukongo_manual_payment_requests(
    school_id,created_by,requester_email,customer_phone,provider,
    transaction_reference,otp_hash,otp_expires_at,amount
  ) values(
    p_school_id,auth.uid(),lower(trim(p_email)),p_phone,p_provider,
    trim(p_reference),p_otp_hash,now()+interval '10 minutes',p_amount
  ) returning id into v_id;
  return jsonb_build_object('request_id',v_id,'expires_in_seconds',600);
end
$function$;

-- Compatibilité de l'ancienne surcharge à 6 paramètres : forfait trimestriel.
create or replace function public.edukongo_manual_payment_create(
  p_school_id uuid, p_email text, p_phone text, p_provider text,
  p_reference text, p_otp_hash text
) returns jsonb
language plpgsql security definer set search_path to ''
as $function$
begin
  return public.edukongo_manual_payment_create(
    p_school_id,p_email,p_phone,p_provider,p_reference,p_otp_hash,1600
  );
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

  -- 1 600 = nouveau trimestre ; 2 600 = nouvelle année.
  -- 4 800 (ancien trimestre) et 5 200 (ancienne année) sont conservés pour les demandes historiques.
  v_period := case when v.amount in (2600,5200) then interval '12 months'
                   when v.amount in (1600,4800) then interval '3 months'
                   else interval '30 days' end;
  v_plan := case when v.amount in (2600,5200) then 'Abonnement annuel'
                 when v.amount in (1600,4800) then 'Abonnement trimestriel'
                 else 'Ancien abonnement mensuel' end;
  if p_approve then
    insert into public.edukongo_school_subscriptions(
      school_id,status,plan_name,amount,currency,started_at,expires_at,last_payment_reference,updated_at
    ) values(
      v.school_id,'active',v_plan,v.amount,'XAF',now(),now()+v_period,'MANUAL-'||v.transaction_reference,now()
    )
    on conflict(school_id) do update set
      status='active',plan_name=excluded.plan_name,amount=excluded.amount,currency='XAF',
      started_at=coalesce(public.edukongo_school_subscriptions.started_at,now()),
      expires_at=greatest(coalesce(public.edukongo_school_subscriptions.expires_at,now()),now())+v_period,
      last_payment_reference='MANUAL-'||v.transaction_reference,updated_at=now()
    returning expires_at into v_exp;
    update public.edukongo_manual_payment_requests
      set status='approved',reviewed_at=now(),reviewed_by=auth.uid(),review_note=left(coalesce(p_note,''),1000)
      where id=v.id;
    perform public.edukongo_platform_owner_audit_write(
      'manual_payment_approved','manual_payment',v.id::text,
      jsonb_build_object('school_id',v.school_id,'amount',v.amount,'transaction_reference',v.transaction_reference)
    );
    return jsonb_build_object('success',true,'status','approved','expires_at',v_exp,'amount',v.amount,'plan',v_plan);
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

  v_period := case when v_order.amount in (2600,5200) then interval '12 months'
                   when v_order.amount in (1600,4800) then interval '3 months'
                   else interval '30 days' end;
  v_plan := case when v_order.amount in (2600,5200) then 'Abonnement annuel'
                 when v_order.amount in (1600,4800) then 'Abonnement trimestriel'
                 else 'Ancien abonnement mensuel' end;
  if p_status='success' then
    if v_order.status<>'success' then
      update public.edukongo_payment_orders
        set status='success',paid_at=coalesce(paid_at,now()),raw_callback=coalesce(p_payload,'{}'::jsonb),updated_at=now()
        where id=v_order.id;
      insert into public.edukongo_school_subscriptions(
        school_id,status,plan_name,amount,currency,started_at,expires_at,last_payment_reference,updated_at
      ) values(
        v_order.school_id,'active',v_plan,v_order.amount,'XAF',now(),now()+v_period,p_reference,now()
      )
      on conflict(school_id) do update set
        status='active',plan_name=excluded.plan_name,amount=excluded.amount,currency='XAF',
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
      where id=v_order.id and status<>'success';
  end if;
  return jsonb_build_object('received',true,'order_id',v_order.id,'status',p_status);
end
$function$;

commit;
