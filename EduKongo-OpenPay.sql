-- EduKongo : abonnements et paiements OpenPay
-- À exécuter une seule fois dans Supabase SQL Editor.
begin;

create table if not exists public.edukongo_payment_orders (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.edukongo_schools(id) on delete cascade,
  created_by uuid not null references auth.users(id),
  amount integer not null default 2600 check (amount in (1600,2600,4800)),
  currency text not null default 'XAF' check (currency = 'XAF'),
  provider text not null check (provider in ('MTN','AIRTEL')),
  phone text not null check (phone ~ '^242[0-9]{9}$'),
  status text not null default 'created' check (status in ('created','pending','success','failed','cancelled')),
  openpay_reference text unique,
  openpay_message text,
  raw_callback jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  paid_at timestamptz
);
create index if not exists edukongo_payment_orders_school_created_idx
  on public.edukongo_payment_orders(school_id, created_at desc);

create table if not exists public.edukongo_school_subscriptions (
  school_id uuid primary key references public.edukongo_schools(id) on delete cascade,
  status text not null default 'inactive' check (status in ('active','inactive','expired')),
  plan_name text not null default 'Abonnement trimestriel',
  amount integer not null default 2600,
  currency text not null default 'XAF',
  started_at timestamptz,
  expires_at timestamptz,
  last_payment_reference text,
  updated_at timestamptz not null default now()
);

alter table public.edukongo_payment_orders enable row level security;
alter table public.edukongo_school_subscriptions enable row level security;
revoke all on public.edukongo_payment_orders, public.edukongo_school_subscriptions from public, anon, authenticated;
grant select on public.edukongo_payment_orders, public.edukongo_school_subscriptions to authenticated;

drop policy if exists edukongo_school_payment_orders_read on public.edukongo_payment_orders;
create policy edukongo_school_payment_orders_read on public.edukongo_payment_orders
for select to authenticated using (
  exists (select 1 from public.edukongo_school_admins a
    where a.school_id = edukongo_payment_orders.school_id and a.user_id = (select auth.uid()))
);
drop policy if exists edukongo_school_subscription_read on public.edukongo_school_subscriptions;
create policy edukongo_school_subscription_read on public.edukongo_school_subscriptions
for select to authenticated using (
  exists (select 1 from public.edukongo_school_admins a
    where a.school_id = edukongo_school_subscriptions.school_id and a.user_id = (select auth.uid()))
);

create or replace function public.edukongo_payment_create_order(p_school_id uuid, p_provider text, p_phone text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_order public.edukongo_payment_orders;
begin
  if auth.uid() is null then raise exception 'Connexion requise' using errcode='42501'; end if;
  if p_provider not in ('MTN','AIRTEL') then raise exception 'Opérateur invalide'; end if;
  if p_phone !~ '^242[0-9]{9}$' then raise exception 'Numéro invalide : utilisez le format 242XXXXXXXXX'; end if;
  if not exists(select 1 from public.edukongo_school_admins a
    where a.school_id=p_school_id and a.user_id=auth.uid()) then
    raise exception 'Vous ne gérez pas cette école' using errcode='42501';
  end if;
  if exists(select 1 from public.edukongo_platform_school_controls c
    where c.school_id=p_school_id and c.status='suspended') then
    raise exception 'Cet établissement est suspendu';
  end if;
  insert into public.edukongo_payment_orders(school_id,created_by,provider,phone)
  values(p_school_id,auth.uid(),p_provider,p_phone) returning * into v_order;
  return jsonb_build_object('order_id',v_order.id,'amount',v_order.amount,'currency',v_order.currency,
    'provider',v_order.provider,'status',v_order.status);
end $$;

create or replace function public.edukongo_payment_set_reference(
  p_order_id uuid, p_reference text, p_status text, p_message text default null
) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if p_status not in ('pending','failed') or nullif(trim(p_reference),'') is null then
    raise exception 'Réponse OpenPay invalide';
  end if;
  update public.edukongo_payment_orders set openpay_reference=p_reference,status=p_status,
    openpay_message=p_message,updated_at=now()
  where id=p_order_id and status='created' and openpay_reference is null;
  return found;
end $$;

create or replace function public.edukongo_payment_apply_callback(
  p_reference text, p_status text, p_amount integer, p_provider text, p_payload jsonb
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_order public.edukongo_payment_orders; v_exp timestamptz;
begin
  select * into v_order from public.edukongo_payment_orders
    where openpay_reference=p_reference for update;
  if not found then raise exception 'Référence de paiement inconnue'; end if;
  if p_amount <> v_order.amount or p_provider <> v_order.provider then
    raise exception 'Montant ou opérateur non conforme';
  end if;
  if p_status='success' then
    if v_order.status <> 'success' then
      update public.edukongo_payment_orders set status='success',paid_at=coalesce(paid_at,now()),
        raw_callback=coalesce(p_payload,'{}'::jsonb),updated_at=now() where id=v_order.id;
      insert into public.edukongo_school_subscriptions(school_id,status,plan_name,amount,currency,started_at,expires_at,last_payment_reference,updated_at)
      values(v_order.school_id,'active',case when v_order.amount in (2600,4800) then 'Abonnement trimestriel' else 'Ancien abonnement mensuel' end,v_order.amount,'XAF',now(),now()+case when v_order.amount in (2600,4800) then interval '3 months' else interval '30 days' end,p_reference,now())
      on conflict (school_id) do update set status='active',plan_name=excluded.plan_name,amount=excluded.amount,currency='XAF',
        started_at=coalesce(public.edukongo_school_subscriptions.started_at,now()),
        expires_at=greatest(coalesce(edukongo_school_subscriptions.expires_at,now()),now())+case when v_order.amount in (2600,4800) then interval '3 months' else interval '30 days' end,
        last_payment_reference=p_reference,updated_at=now();
    end if;
  elsif p_status in ('failed','cancelled') then
    update public.edukongo_payment_orders set status=case when p_status='cancelled' then 'cancelled' else 'failed' end,
      raw_callback=coalesce(p_payload,'{}'::jsonb),updated_at=now()
    where id=v_order.id and status <> 'success';
  else
    update public.edukongo_payment_orders set status='pending',
      raw_callback=coalesce(p_payload,'{}'::jsonb),updated_at=now()
    where id=v_order.id and status <> 'success';
  end if;
  return jsonb_build_object('received',true,'order_id',v_order.id,'status',p_status);
end $$;

create or replace function public.edukongo_school_subscription_get(p_school_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_sub public.edukongo_school_subscriptions; v_orders jsonb;
begin
  if auth.uid() is null or not exists(select 1 from public.edukongo_school_admins a
    where a.school_id=p_school_id and a.user_id=auth.uid()) then
    raise exception 'Accès refusé' using errcode='42501';
  end if;
  select * into v_sub from public.edukongo_school_subscriptions where school_id=p_school_id;
  select coalesce(jsonb_agg(jsonb_build_object('amount',amount,'provider',provider,'status',status,
    'reference',openpay_reference,'created_at',created_at,'paid_at',paid_at) order by created_at desc),'[]'::jsonb)
  into v_orders from (select * from public.edukongo_payment_orders where school_id=p_school_id
    order by created_at desc limit 10) q;
  return jsonb_build_object('subscription',case when v_sub.school_id is null then null else
    jsonb_build_object('status',case when v_sub.expires_at<=now() then 'expired' else v_sub.status end,
      'started_at',v_sub.started_at,'expires_at',v_sub.expires_at,'amount',v_sub.amount,
      'last_payment_reference',v_sub.last_payment_reference) end,'payments',v_orders);
end $$;

revoke all on function public.edukongo_payment_create_order(uuid,text,text) from public, anon;
revoke all on function public.edukongo_payment_set_reference(uuid,text,text,text) from public, anon, authenticated;
revoke all on function public.edukongo_payment_apply_callback(text,text,integer,text,jsonb) from public, anon, authenticated;
revoke all on function public.edukongo_school_subscription_get(uuid) from public, anon;
grant execute on function public.edukongo_payment_create_order(uuid,text,text) to authenticated;
grant execute on function public.edukongo_school_subscription_get(uuid) to authenticated;
grant execute on function public.edukongo_payment_set_reference(uuid,text,text,text) to service_role;
grant execute on function public.edukongo_payment_apply_callback(text,text,integer,text,jsonb) to service_role;
commit;
