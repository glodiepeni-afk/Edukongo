\set ON_ERROR_STOP on

-- Disposable PostgreSQL fixture: no production credentials or data.
create schema auth;
create or replace function auth.uid()
returns uuid language sql stable
as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;

create table public.edukongo_school_admins (
  school_id uuid not null,
  user_id uuid not null
);
create table public.edukongo_platform_school_controls (
  school_id uuid primary key,
  status text not null
);
create table public.edukongo_payment_orders (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null,
  created_by uuid not null,
  amount integer not null default 2600,
  currency text not null default 'XAF',
  provider text not null,
  phone text not null,
  status text not null default 'created',
  openpay_reference text,
  openpay_message text,
  raw_callback jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  paid_at timestamptz
);
create table public.edukongo_manual_payment_requests (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null,
  created_by uuid not null,
  requester_email text not null,
  customer_phone text not null,
  transaction_reference text not null,
  amount integer not null default 2600,
  currency text not null default 'XAF',
  provider text not null default 'MTN',
  status text not null default 'pending_email_verification',
  otp_hash text,
  otp_expires_at timestamptz,
  otp_attempts integer not null default 0,
  verified_at timestamptz,
  reviewed_at timestamptz,
  reviewed_by uuid,
  review_note text,
  created_at timestamptz not null default now()
);
create table public.edukongo_school_subscriptions (
  school_id uuid primary key,
  status text not null default 'inactive',
  plan_name text not null default 'Abonnement trimestriel',
  amount integer not null default 2600,
  currency text not null default 'XAF',
  started_at timestamptz,
  expires_at timestamptz,
  last_payment_reference text,
  updated_at timestamptz not null default now()
);
create or replace function public.edukongo_platform_owner_check()
returns boolean language sql stable as $$ select true $$;
create or replace function public.edukongo_platform_owner_audit_write(
  text, text, text, jsonb
) returns void language plpgsql as $$ begin return; end $$;

\ir ../../supabase/patches/20261227_subscription_price_update_proposal.sql

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', false);
insert into public.edukongo_school_admins(school_id,user_id) values
 ('10000000-0000-4000-8000-000000000001', auth.uid()),
 ('10000000-0000-4000-8000-000000000002', auth.uid()),
 ('10000000-0000-4000-8000-000000000003', auth.uid());

do $$
declare
  r jsonb;
  amount_default integer;
begin
  r := public.edukongo_payment_create_order(
    '10000000-0000-4000-8000-000000000001','MTN','242065060611',1600
  );
  if (r->>'amount')::integer <> 1600 then raise exception 'OpenPay quarterly order amount mismatch'; end if;

  r := public.edukongo_payment_create_order(
    '10000000-0000-4000-8000-000000000002','AIRTEL','242056245909',2600
  );
  if (r->>'amount')::integer <> 2600 then raise exception 'OpenPay annual order amount mismatch'; end if;

  r := public.edukongo_payment_create_order(
    '10000000-0000-4000-8000-000000000003','MTN','242065060611'
  );
  if (r->>'amount')::integer <> 1600 then raise exception 'Legacy OpenPay overload did not default to quarterly price'; end if;

  begin
    perform public.edukongo_payment_create_order(
      '10000000-0000-4000-8000-000000000001','MTN','242065060611',5200
    );
    raise exception 'Obsolete 5 200 FCFA amount was accepted for a new order';
  exception when raise_exception then
    if sqlerrm = 'Obsolete 5 200 FCFA amount was accepted for a new order' then raise; end if;
  end;

  perform public.edukongo_manual_payment_create(
    '10000000-0000-4000-8000-000000000001','director@example.test','242065060611',
    'MTN','MANUAL-1600','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',1600
  );
  update public.edukongo_manual_payment_requests set status='expired'
    where transaction_reference='MANUAL-1600';
  perform public.edukongo_manual_payment_create(
    '10000000-0000-4000-8000-000000000002','director@example.test','242056245909',
    'AIRTEL','MANUAL-2600','bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',2600
  );
  update public.edukongo_manual_payment_requests set status='expired'
    where transaction_reference='MANUAL-2600';
  perform public.edukongo_manual_payment_create(
    '10000000-0000-4000-8000-000000000003','director@example.test','242065060611',
    'MTN','MANUAL-DEFAULT','cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc'
  );
  select amount into amount_default from public.edukongo_manual_payment_requests
  where transaction_reference='MANUAL-DEFAULT';
  if amount_default <> 1600 then raise exception 'Legacy manual overload did not default to quarterly price'; end if;
end
$$;

-- Manual approval grants the correct duration for each new tariff and retains
-- the historical 4 800 / 5 200 FCFA mapping.
insert into public.edukongo_manual_payment_requests
  (id,school_id,created_by,requester_email,customer_phone,transaction_reference,amount,status)
values
 ('20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001',auth.uid(),'a@example.test','242065060611','Q-1600',1600,'pending_owner_review'),
 ('20000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000002',auth.uid(),'a@example.test','242056245909','Y-2600',2600,'pending_owner_review'),
 ('20000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000003',auth.uid(),'a@example.test','242065060611','OLD-Q-4800',4800,'pending_owner_review'),
 ('20000000-0000-4000-8000-000000000004','10000000-0000-4000-8000-000000000004',auth.uid(),'a@example.test','242056245909','OLD-Y-5200',5200,'pending_owner_review');

do $$
declare r jsonb;
begin
  r := public.edukongo_manual_payment_owner_decide('20000000-0000-4000-8000-000000000001',true,'');
  if r->>'plan' <> 'Abonnement trimestriel' then raise exception '1 600 FCFA should be quarterly'; end if;
  r := public.edukongo_manual_payment_owner_decide('20000000-0000-4000-8000-000000000002',true,'');
  if r->>'plan' <> 'Abonnement annuel' then raise exception '2 600 FCFA should be annual'; end if;
  r := public.edukongo_manual_payment_owner_decide('20000000-0000-4000-8000-000000000003',true,'');
  if r->>'plan' <> 'Abonnement trimestriel' then raise exception 'Historical 4 800 FCFA should remain quarterly'; end if;
  r := public.edukongo_manual_payment_owner_decide('20000000-0000-4000-8000-000000000004',true,'');
  if r->>'plan' <> 'Abonnement annuel' then raise exception 'Historical 5 200 FCFA should remain annual'; end if;

  if not exists(select 1 from public.edukongo_school_subscriptions
    where school_id='10000000-0000-4000-8000-000000000001'
      and expires_at > started_at + interval '89 days'
      and expires_at < started_at + interval '92 days') then
    raise exception 'Quarterly manual subscription duration is incorrect';
  end if;
  if not exists(select 1 from public.edukongo_school_subscriptions
    where school_id='10000000-0000-4000-8000-000000000002'
      and expires_at > started_at + interval '364 days'
      and expires_at < started_at + interval '367 days') then
    raise exception 'Annual manual subscription duration is incorrect';
  end if;
end
$$;

-- OpenPay callback uses the same amount-to-period mapping.
insert into public.edukongo_payment_orders
  (school_id,created_by,provider,phone,amount,status,openpay_reference)
values
 ('10000000-0000-4000-8000-000000000005',auth.uid(),'MTN','242065060611',1600,'pending','OPEN-Q-1600'),
 ('10000000-0000-4000-8000-000000000006',auth.uid(),'AIRTEL','242056245909',2600,'pending','OPEN-Y-2600');

select public.edukongo_payment_apply_callback('OPEN-Q-1600','success',1600,'MTN','{}'::jsonb);
select public.edukongo_payment_apply_callback('OPEN-Y-2600','success',2600,'AIRTEL','{}'::jsonb);

do $$
begin
  if not exists(select 1 from public.edukongo_school_subscriptions
    where school_id='10000000-0000-4000-8000-000000000005'
      and plan_name='Abonnement trimestriel'
      and expires_at > started_at + interval '89 days'
      and expires_at < started_at + interval '92 days') then
    raise exception 'OpenPay quarterly subscription duration is incorrect';
  end if;
  if not exists(select 1 from public.edukongo_school_subscriptions
    where school_id='10000000-0000-4000-8000-000000000006'
      and plan_name='Abonnement annuel'
      and expires_at > started_at + interval '364 days'
      and expires_at < started_at + interval '367 days') then
    raise exception 'OpenPay annual subscription duration is incorrect';
  end if;
end
$$;

select 'Subscription pricing isolated PostgreSQL regression checks passed' as result;
