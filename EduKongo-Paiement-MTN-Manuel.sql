-- EduKongo : paiement MTN manuel avec vérification e-mail et approbation propriétaire.
-- À exécuter dans Supabase SQL Editor après EduKongo-OpenPay.sql et EduKongo-Platform-Owner.sql.
begin;

create table if not exists public.edukongo_manual_payment_requests (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.edukongo_schools(id) on delete cascade,
  created_by uuid not null references auth.users(id),
  requester_email text not null,
  customer_phone text not null check (customer_phone ~ '^242[0-9]{9}$'),
  transaction_reference text not null check (char_length(trim(transaction_reference)) between 4 and 120),
  amount integer not null default 2600 check (amount in (1600,2600,4800)),
  currency text not null default 'XAF' check (currency='XAF'),
  provider text not null default 'MTN' check (provider='MTN'),
  status text not null default 'pending_email_verification'
    check (status in ('pending_email_verification','pending_owner_review','approved','rejected','expired')),
  otp_hash text,
  otp_expires_at timestamptz,
  otp_attempts integer not null default 0,
  verified_at timestamptz,
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id),
  review_note text,
  created_at timestamptz not null default now()
);
create index if not exists edukongo_manual_payment_school_idx
  on public.edukongo_manual_payment_requests(school_id,created_at desc);
create index if not exists edukongo_manual_payment_pending_idx
  on public.edukongo_manual_payment_requests(status,created_at desc);
alter table public.edukongo_manual_payment_requests enable row level security;
revoke all on public.edukongo_manual_payment_requests from public, anon, authenticated;

create or replace function public.edukongo_manual_payment_create(
  p_school_id uuid,p_email text,p_phone text,p_reference text,p_otp_hash text
) returns jsonb language plpgsql security definer set search_path='' as $$
declare v_id uuid;
begin
  if auth.uid() is null then raise exception 'Connexion requise' using errcode='42501'; end if;
  if not exists(select 1 from public.edukongo_school_admins a
    where a.school_id=p_school_id and a.user_id=auth.uid()) then
    raise exception 'Vous ne gérez pas cette école' using errcode='42501';
  end if;
  if exists(select 1 from public.edukongo_platform_school_controls c
    where c.school_id=p_school_id and c.status='suspended') then
    raise exception 'Cet établissement est suspendu';
  end if;
  if p_phone !~ '^242[0-9]{9}$' or char_length(trim(coalesce(p_reference,''))) not between 4 and 120
     or p_otp_hash !~ '^[a-f0-9]{64}$' then raise exception 'Informations de paiement invalides'; end if;
  if exists(select 1 from public.edukongo_manual_payment_requests
    where created_by=auth.uid() and status in ('pending_email_verification','pending_owner_review')
      and created_at>now()-interval '15 minutes') then
    raise exception 'Une demande est déjà en cours. Réessayez dans quelques minutes.';
  end if;
  insert into public.edukongo_manual_payment_requests
    (school_id,created_by,requester_email,customer_phone,transaction_reference,otp_hash,otp_expires_at)
  values(p_school_id,auth.uid(),lower(trim(p_email)),p_phone,trim(p_reference),p_otp_hash,now()+interval '10 minutes')
  returning id into v_id;
  return jsonb_build_object('request_id',v_id,'expires_in_seconds',600);
end $$;

create or replace function public.edukongo_manual_payment_verify(p_request_id uuid,p_otp_hash text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v public.edukongo_manual_payment_requests;
begin
  select * into v from public.edukongo_manual_payment_requests
    where id=p_request_id and created_by=auth.uid() for update;
  if not found then raise exception 'Demande introuvable' using errcode='42501'; end if;
  if v.status<>'pending_email_verification' then raise exception 'Cette demande a déjà été vérifiée ou clôturée'; end if;
  if v.otp_expires_at<now() then
    update public.edukongo_manual_payment_requests set status='expired',otp_hash=null where id=v.id;
    raise exception 'Code expiré. Recommencez la demande.';
  end if;
  if v.otp_attempts>=5 then raise exception 'Trop de tentatives. Recommencez la demande.'; end if;
  if v.otp_hash is distinct from p_otp_hash then
    update public.edukongo_manual_payment_requests set otp_attempts=otp_attempts+1 where id=v.id;
    raise exception 'Code incorrect';
  end if;
  update public.edukongo_manual_payment_requests set status='pending_owner_review',
    verified_at=now(),otp_hash=null,otp_expires_at=null where id=v.id;
  return jsonb_build_object('success',true,'status','pending_owner_review');
end $$;

create or replace function public.edukongo_manual_payment_owner_list()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v jsonb;
begin
  if not public.edukongo_platform_owner_check() then raise exception 'Accès propriétaire refusé' using errcode='42501'; end if;
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at asc),'[]'::jsonb) into v
  from (select id,school_id,created_by,requester_email,customer_phone,transaction_reference,
    amount,currency,status,verified_at,created_at,review_note
    from public.edukongo_manual_payment_requests
    where status in ('pending_owner_review','approved','rejected')
    order by created_at desc limit 100) x;
  return v;
end $$;

create or replace function public.edukongo_manual_payment_owner_decide(
  p_request_id uuid,p_approve boolean,p_note text default ''
) returns jsonb language plpgsql security definer set search_path='' as $$
declare v public.edukongo_manual_payment_requests; v_exp timestamptz; v_email text;
begin
  if not public.edukongo_platform_owner_check() then raise exception 'Accès propriétaire refusé' using errcode='42501'; end if;
  select * into v from public.edukongo_manual_payment_requests where id=p_request_id for update;
  if not found then raise exception 'Demande introuvable'; end if;
  if v.status<>'pending_owner_review' then raise exception 'Cette demande n’est plus en attente'; end if;
  select email into v_email from auth.users where id=auth.uid();
  if p_approve then
    insert into public.edukongo_school_subscriptions(school_id,status,plan_name,amount,currency,started_at,expires_at,last_payment_reference,updated_at)
    values(v.school_id,'active',case when v.amount in (2600,4800) then 'Abonnement trimestriel' else 'Ancien abonnement mensuel' end,v.amount,'XAF',now(),now()+case when v.amount in (2600,4800) then interval '3 months' else interval '30 days' end,'MTN-MANUAL-'||v.transaction_reference,now())
    on conflict(school_id) do update set status='active',plan_name=excluded.plan_name,amount=excluded.amount,currency='XAF',
      started_at=coalesce(public.edukongo_school_subscriptions.started_at,now()),
      expires_at=greatest(coalesce(public.edukongo_school_subscriptions.expires_at,now()),now())+case when v.amount in (2600,4800) then interval '3 months' else interval '30 days' end,
      last_payment_reference='MTN-MANUAL-'||v.transaction_reference,updated_at=now()
    returning expires_at into v_exp;
    update public.edukongo_manual_payment_requests set status='approved',reviewed_at=now(),
      reviewed_by=auth.uid(),review_note=left(coalesce(p_note,''),1000) where id=v.id;
    perform public.edukongo_platform_owner_audit_write('manual_mtn_payment_approved','manual_payment',v.id::text,
      jsonb_build_object('school_id',v.school_id,'amount',v.amount,'transaction_reference',v.transaction_reference));
    return jsonb_build_object('success',true,'status','approved','expires_at',v_exp);
  else
    update public.edukongo_manual_payment_requests set status='rejected',reviewed_at=now(),
      reviewed_by=auth.uid(),review_note=left(coalesce(p_note,''),1000) where id=v.id;
    perform public.edukongo_platform_owner_audit_write('manual_mtn_payment_rejected','manual_payment',v.id::text,
      jsonb_build_object('school_id',v.school_id,'reason',left(coalesce(p_note,''),1000)));
    return jsonb_build_object('success',true,'status','rejected');
  end if;
end $$;

revoke all on function public.edukongo_manual_payment_create(uuid,text,text,text,text) from public,anon;
revoke all on function public.edukongo_manual_payment_verify(uuid,text) from public,anon;
revoke all on function public.edukongo_manual_payment_owner_list() from public,anon,authenticated;
revoke all on function public.edukongo_manual_payment_owner_decide(uuid,boolean,text) from public,anon,authenticated;
grant execute on function public.edukongo_manual_payment_create(uuid,text,text,text,text) to authenticated;
grant execute on function public.edukongo_manual_payment_verify(uuid,text) to authenticated;
grant execute on function public.edukongo_manual_payment_owner_list() to authenticated;
grant execute on function public.edukongo_manual_payment_owner_decide(uuid,boolean,text) to authenticated;
commit;
