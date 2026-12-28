\set ON_ERROR_STOP on

-- Disposable PostgreSQL fixture: no production credentials or data.
create role anon;
create role authenticated;
create role service_role;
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
  plan_months integer,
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
  plan_months integer,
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
  plan_months integer,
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

-- Legacy records seeded before the proposal runs. The historical 2 600 FCFA
-- rows must stay quarterly even though 2 600 FCFA becomes the new annual price.
insert into public.edukongo_payment_orders
  (id,school_id,created_by,provider,phone,amount,status,openpay_reference)
values
 ('30000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000007','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','MTN','242065060611',2600,'pending','LEGACY-OPEN-Q-2600'),
 ('30000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000008','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','AIRTEL','242056245909',5200,'pending','LEGACY-OPEN-Y-5200'),
 ('30000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000009','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','MTN','242065060611',4800,'pending','LEGACY-OPEN-Q-4800'),
 ('30000000-0000-4000-8000-000000000004','10000000-0000-4000-8000-000000000010','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','MTN','242065060611',1600,'pending','LEGACY-OPEN-M-1600');
insert into public.edukongo_manual_payment_requests
  (id,school_id,created_by,requester_email,customer_phone,transaction_reference,amount,status,created_at)
values
 ('20000000-0000-4000-8000-000000000007','10000000-0000-4000-8000-000000000007','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','old@example.test','242065060611','LEGACY-MANUAL-Q-2600',2600,'pending_owner_review',now()-interval '1 hour'),
 ('20000000-0000-4000-8000-000000000008','10000000-0000-4000-8000-000000000008','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','old@example.test','242056245909','LEGACY-MANUAL-Y-5200',5200,'pending_owner_review',now()-interval '1 hour'),
 ('20000000-0000-4000-8000-000000000009','10000000-0000-4000-8000-000000000009','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','old@example.test','242065060611','LEGACY-MANUAL-Q-4800',4800,'pending_owner_review',now()-interval '1 hour'),
 ('20000000-0000-4000-8000-000000000010','10000000-0000-4000-8000-000000000011','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','old@example.test','242065060611','LEGACY-MANUAL-M-1600',1600,'pending_owner_review',now()-interval '1 hour');
insert into public.edukongo_school_subscriptions
  (school_id,status,plan_name,amount,started_at,expires_at)
values
 ('10000000-0000-4000-8000-000000000007','active','Abonnement trimestriel',2600,now()-interval '1 month',now()+interval '2 months'),
 ('10000000-0000-4000-8000-000000000008','active','Abonnement annuel',5200,now()-interval '1 month',now()+interval '11 months'),
 ('10000000-0000-4000-8000-000000000012','active','Abonnement mensuel',1600,now()-interval '10 days',now()+interval '20 days');

\ir ../../supabase/patches/20261227_subscription_price_update_proposal.sql

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', false);
do $$
begin
  if has_function_privilege('anon','public.edukongo_payment_create_order(uuid,text,text,integer,integer)','EXECUTE') then
    raise exception 'Anonymous users must not execute the new OpenPay RPC';
  end if;
  if not has_function_privilege('authenticated','public.edukongo_payment_create_order(uuid,text,text,integer,integer)','EXECUTE') then
    raise exception 'Authenticated users must execute the new OpenPay RPC';
  end if;
  if has_function_privilege('anon','public.edukongo_manual_payment_create(uuid,text,text,text,text,text,integer,integer)','EXECUTE') then
    raise exception 'Anonymous users must not execute the new manual payment RPC';
  end if;
  if not has_function_privilege('authenticated','public.edukongo_manual_payment_create(uuid,text,text,text,text,text,integer,integer)','EXECUTE') then
    raise exception 'Authenticated users must execute the new manual payment RPC';
  end if;
  if has_function_privilege('anon','public.edukongo_payment_apply_callback(text,text,integer,text,jsonb)','EXECUTE')
    or has_function_privilege('authenticated','public.edukongo_payment_apply_callback(text,text,integer,text,jsonb)','EXECUTE') then
    raise exception 'Browser roles must not execute the privileged payment callback RPC';
  end if;
  if not has_function_privilege('service_role','public.edukongo_payment_apply_callback(text,text,integer,text,jsonb)','EXECUTE') then
    raise exception 'Only service_role must execute the privileged payment callback RPC';
  end if;
end
$$;

insert into public.edukongo_school_admins(school_id,user_id) values
 ('10000000-0000-4000-8000-000000000001', auth.uid()),
 ('10000000-0000-4000-8000-000000000002', auth.uid()),
 ('10000000-0000-4000-8000-000000000003', auth.uid()),
 ('10000000-0000-4000-8000-000000000004', auth.uid()),
 ('10000000-0000-4000-8000-000000000005', auth.uid()),
 ('10000000-0000-4000-8000-000000000006', auth.uid()),
 ('10000000-0000-4000-8000-000000000007', auth.uid()),
 ('10000000-0000-4000-8000-000000000008', auth.uid()),
 ('10000000-0000-4000-8000-000000000009', auth.uid()),
 ('10000000-0000-4000-8000-000000000010', auth.uid()),
 ('10000000-0000-4000-8000-000000000011', auth.uid()),
 ('10000000-0000-4000-8000-000000000012', auth.uid());

do $$
declare
  r jsonb;
  amount_default integer;
  new_q_id uuid;
  new_y_id uuid;
begin
  r := public.edukongo_payment_create_order(
    '10000000-0000-4000-8000-000000000001','MTN','242065060611',1600,3
  );
  if (r->>'amount')::integer <> 1600 or (r->>'plan_months')::integer <> 3 then
    raise exception 'New 1 600 FCFA OpenPay order must be quarterly';
  end if;
  new_q_id := (r->>'order_id')::uuid;

  r := public.edukongo_payment_create_order(
    '10000000-0000-4000-8000-000000000002','AIRTEL','242056245909',2600,12
  );
  if (r->>'amount')::integer <> 2600 or (r->>'plan_months')::integer <> 12 then
    raise exception 'New 2 600 FCFA OpenPay order must be annual';
  end if;
  new_y_id := (r->>'order_id')::uuid;

  r := public.edukongo_payment_create_order(
    '10000000-0000-4000-8000-000000000004','MTN','242065060611',2600
  );
  if (r->>'plan_months')::integer <> 3 then raise exception 'Legacy 2 600 FCFA OpenPay RPC must remain quarterly'; end if;
  r := public.edukongo_payment_create_order(
    '10000000-0000-4000-8000-000000000005','AIRTEL','242056245909',5200
  );
  if (r->>'plan_months')::integer <> 12 then raise exception 'Legacy 5 200 FCFA OpenPay RPC must remain annual'; end if;
  r := public.edukongo_payment_create_order(
    '10000000-0000-4000-8000-000000000001','MTN','242065060611',1600
  );
  if (r->>'plan_months')::integer <> 1 then
    raise exception 'Legacy 1 600 FCFA OpenPay RPC must remain monthly';
  end if;

  r := public.edukongo_payment_create_order(
    '10000000-0000-4000-8000-000000000003','MTN','242065060611'
  );
  if (r->>'amount')::integer <> 2600 or (r->>'plan_months')::integer <> 3 then
    raise exception 'Legacy OpenPay overload must preserve the historical 2 600 XAF quarterly default';
  end if;

  begin
    perform public.edukongo_payment_create_order(
      '10000000-0000-4000-8000-000000000001','MTN','242065060611',5200,12
    );
    raise exception 'Obsolete 5 200 FCFA amount was accepted for a new order';
  exception when raise_exception then
    if sqlerrm = 'Obsolete 5 200 FCFA amount was accepted for a new order' then raise; end if;
  end;

  perform public.edukongo_manual_payment_create(
    '10000000-0000-4000-8000-000000000004','director@example.test','242065060611',
    'MTN','MANUAL-1600','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',1600,3
  );
  update public.edukongo_manual_payment_requests set status='expired'
    where transaction_reference='MANUAL-1600';
  perform public.edukongo_manual_payment_create(
    '10000000-0000-4000-8000-000000000005','director@example.test','242056245909',
    'AIRTEL','MANUAL-2600','bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',2600,12
  );
  update public.edukongo_manual_payment_requests set status='expired'
    where transaction_reference='MANUAL-2600';
  perform public.edukongo_manual_payment_create(
    '10000000-0000-4000-8000-000000000004','director@example.test','242065060611',
    'MTN','LEGACY-API-2600','dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd',2600
  );
  if (select plan_months from public.edukongo_manual_payment_requests where transaction_reference='LEGACY-API-2600') <> 3 then
    raise exception 'Legacy 2 600 FCFA manual RPC must remain quarterly';
  end if;
  update public.edukongo_manual_payment_requests set status='expired'
    where transaction_reference='LEGACY-API-2600';
  perform public.edukongo_manual_payment_create(
    '10000000-0000-4000-8000-000000000005','director@example.test','242056245909',
    'AIRTEL','LEGACY-API-5200','eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee',5200
  );
  if (select plan_months from public.edukongo_manual_payment_requests where transaction_reference='LEGACY-API-5200') <> 12 then
    raise exception 'Legacy 5 200 FCFA manual RPC must remain annual';
  end if;
  update public.edukongo_manual_payment_requests set status='expired'
    where transaction_reference='LEGACY-API-5200';
  perform public.edukongo_manual_payment_create(
    '10000000-0000-4000-8000-000000000006','director@example.test','242065060611',
    'MTN','LEGACY-API-1600','ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff',1600
  );
  if (select plan_months from public.edukongo_manual_payment_requests where transaction_reference='LEGACY-API-1600') <> 1 then
    raise exception 'Legacy 1 600 FCFA manual RPC must remain monthly';
  end if;
  update public.edukongo_manual_payment_requests set status='expired'
    where transaction_reference='LEGACY-API-1600';
  perform public.edukongo_manual_payment_create(
    '10000000-0000-4000-8000-000000000006','director@example.test','242065060611',
    'MTN','MANUAL-DEFAULT','cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc'
  );
  select amount into amount_default from public.edukongo_manual_payment_requests
  where transaction_reference='MANUAL-DEFAULT';
  if amount_default <> 2600 then raise exception 'Legacy manual overload must preserve the historical 2 600 XAF quarterly default'; end if;

  if (select plan_months from public.edukongo_payment_orders where openpay_reference='LEGACY-OPEN-Q-2600') <> 3 then
    raise exception 'Historical 2 600 FCFA OpenPay order was not preserved as quarterly';
  end if;
  if (select plan_months from public.edukongo_payment_orders where openpay_reference='LEGACY-OPEN-Q-4800') <> 3 then
    raise exception 'Historical 4 800 FCFA OpenPay order was not preserved as quarterly';
  end if;
  if (select plan_months from public.edukongo_payment_orders where openpay_reference='LEGACY-OPEN-M-1600') <> 1 then
    raise exception 'Historical 1 600 FCFA OpenPay order was not preserved as monthly';
  end if;
  if (select plan_months from public.edukongo_manual_payment_requests where transaction_reference='LEGACY-MANUAL-M-1600') <> 1 then
    raise exception 'Historical 1 600 FCFA manual request was not preserved as monthly';
  end if;
  if (select plan_months from public.edukongo_school_subscriptions where school_id='10000000-0000-4000-8000-000000000012') <> 1 then
    raise exception 'Historical 1 600 FCFA subscription was not preserved as monthly';
  end if;
  if (select plan_months from public.edukongo_manual_payment_requests where transaction_reference='LEGACY-MANUAL-Q-2600') <> 3 then
    raise exception 'Historical 2 600 FCFA manual request was not preserved as quarterly';
  end if;
  if (select plan_months from public.edukongo_school_subscriptions where school_id='10000000-0000-4000-8000-000000000007') <> 3 then
    raise exception 'Historical 2 600 FCFA subscription was not preserved as quarterly';
  end if;

  update public.edukongo_manual_payment_requests
    set status='pending_owner_review'
    where transaction_reference='MANUAL-1600';
  update public.edukongo_manual_payment_requests
    set status='pending_owner_review'
    where transaction_reference='MANUAL-2600';

  r := public.edukongo_manual_payment_owner_list();
  if not exists(select 1 from jsonb_array_elements(r) x
    where x->>'transaction_reference'='MANUAL-2600' and (x->>'plan_months')::integer=12) then
    raise exception 'Owner payment list does not expose the selected subscription duration';
  end if;
end
$$;

-- Manual approvals: new 1 600 / 2 600 plans plus legacy 2 600 / 4 800 / 5 200.
do $$
declare r jsonb;
begin
  r := public.edukongo_manual_payment_owner_decide(
    (select id from public.edukongo_manual_payment_requests where transaction_reference='MANUAL-1600'),true,'');
  if r->>'plan' <> 'Abonnement trimestriel' then raise exception 'New 1 600 FCFA should be quarterly'; end if;

  r := public.edukongo_manual_payment_owner_decide(
    (select id from public.edukongo_manual_payment_requests where transaction_reference='MANUAL-2600'),true,'');
  if r->>'plan' <> 'Abonnement annuel' then raise exception 'New 2 600 FCFA should be annual'; end if;

  r := public.edukongo_manual_payment_owner_decide('20000000-0000-4000-8000-000000000007',true,'');
  if r->>'plan' <> 'Abonnement trimestriel' then raise exception 'Historical 2 600 FCFA should remain quarterly'; end if;
  r := public.edukongo_manual_payment_owner_decide('20000000-0000-4000-8000-000000000008',true,'');
  if r->>'plan' <> 'Abonnement annuel' then raise exception 'Historical 5 200 FCFA should remain annual'; end if;
  r := public.edukongo_manual_payment_owner_decide('20000000-0000-4000-8000-000000000009',true,'');
  if r->>'plan' <> 'Abonnement trimestriel' then raise exception 'Historical 4 800 FCFA should remain quarterly'; end if;
  r := public.edukongo_manual_payment_owner_decide('20000000-0000-4000-8000-000000000010',true,'');
  if r->>'plan' <> 'Abonnement mensuel' or (r->>'plan_months')::integer <> 1 then
    raise exception 'Historical 1 600 FCFA manual payment should remain monthly';
  end if;

  if not exists(select 1 from public.edukongo_school_subscriptions
    where school_id='10000000-0000-4000-8000-000000000004'
      and plan_months=3 and expires_at > started_at + interval '89 days'
      and expires_at < started_at + interval '92 days') then
    raise exception 'Quarterly manual subscription duration is incorrect';
  end if;
  if not exists(select 1 from public.edukongo_school_subscriptions
    where school_id='10000000-0000-4000-8000-000000000005'
      and plan_months=12 and expires_at > started_at + interval '364 days'
      and expires_at < started_at + interval '367 days') then
    raise exception 'Annual manual subscription duration is incorrect';
  end if;
end
$$;

-- OpenPay callbacks use the persisted plan duration, not the ambiguous amount.
update public.edukongo_payment_orders
set openpay_reference='OPEN-Q-1600',status='pending'
where id=(select id from public.edukongo_payment_orders
  where school_id='10000000-0000-4000-8000-000000000001' order by created_at desc limit 1);
update public.edukongo_payment_orders
set openpay_reference='OPEN-Y-2600',status='pending'
where id=(select id from public.edukongo_payment_orders
  where school_id='10000000-0000-4000-8000-000000000002' order by created_at desc limit 1);

select public.edukongo_payment_apply_callback('OPEN-Q-1600','success',1600,'MTN','{}'::jsonb);
select public.edukongo_payment_apply_callback('OPEN-Y-2600','success',2600,'AIRTEL','{}'::jsonb);
select public.edukongo_payment_apply_callback('LEGACY-OPEN-Q-2600','success',2600,'MTN','{}'::jsonb);
select public.edukongo_payment_apply_callback('LEGACY-OPEN-Y-5200','success',5200,'AIRTEL','{}'::jsonb);
select public.edukongo_payment_apply_callback('LEGACY-OPEN-Q-4800','success',4800,'MTN','{}'::jsonb);
select public.edukongo_payment_apply_callback('LEGACY-OPEN-M-1600','success',1600,'MTN','{}'::jsonb);

do $$
begin
  if not exists(select 1 from public.edukongo_school_subscriptions
    where school_id='10000000-0000-4000-8000-000000000001'
      and plan_name='Abonnement trimestriel' and plan_months=3
      and expires_at > started_at + interval '89 days'
      and expires_at < started_at + interval '92 days') then
    raise exception 'OpenPay quarterly subscription duration is incorrect';
  end if;
  if not exists(select 1 from public.edukongo_school_subscriptions
    where school_id='10000000-0000-4000-8000-000000000002'
      and plan_name='Abonnement annuel' and plan_months=12
      and expires_at > started_at + interval '364 days'
      and expires_at < started_at + interval '367 days') then
    raise exception 'OpenPay annual subscription duration is incorrect';
  end if;
  if not exists(select 1 from public.edukongo_school_subscriptions
    where school_id='10000000-0000-4000-8000-000000000007'
      and plan_name='Abonnement trimestriel' and plan_months=3) then
    raise exception 'Historical 2 600 FCFA OpenPay payment was not preserved as quarterly';
  end if;
  if not exists(select 1 from public.edukongo_school_subscriptions
    where school_id='10000000-0000-4000-8000-000000000008'
      and plan_name='Abonnement annuel' and plan_months=12) then
    raise exception 'Historical 5 200 FCFA OpenPay payment was not preserved as annual';
  end if;
  if not exists(select 1 from public.edukongo_school_subscriptions
    where school_id='10000000-0000-4000-8000-000000000009'
      and plan_name='Abonnement trimestriel' and plan_months=3) then
    raise exception 'Historical 4 800 FCFA OpenPay payment was not preserved as quarterly';
  end if;
  if not exists(select 1 from public.edukongo_school_subscriptions
    where school_id='10000000-0000-4000-8000-000000000010'
      and plan_name='Abonnement mensuel' and plan_months=1
      and expires_at > started_at + interval '29 days'
      and expires_at < started_at + interval '32 days') then
    raise exception 'Historical 1 600 FCFA OpenPay payment was not preserved as monthly';
  end if;
end
$$;


-- Replaying a confirmed success callback must not extend the subscription twice.
do $replay$
declare
  before_expiry timestamptz;
  after_expiry timestamptz;
begin
  select expires_at into before_expiry
  from public.edukongo_school_subscriptions
  where school_id='10000000-0000-4000-8000-000000000001';

  perform public.edukongo_payment_apply_callback(
    'OPEN-Q-1600','success',1600,'MTN','{"replay":true}'::jsonb
  );

  select expires_at into after_expiry
  from public.edukongo_school_subscriptions
  where school_id='10000000-0000-4000-8000-000000000001';

  if after_expiry is distinct from before_expiry then
    raise exception 'Replayed success callback extended the subscription twice';
  end if;
end
$replay$;


-- A late pending callback must never reopen a terminal failed/cancelled order.
do $$
declare
  r jsonb;
  order_id uuid;
begin
  r := public.edukongo_payment_create_order(
    '10000000-0000-4000-8000-000000000003','MTN','242065060611',1600,3
  );
  order_id := (r->>'order_id')::uuid;
  update public.edukongo_payment_orders
    set openpay_reference='STATE-FAILED-PENDING',status='pending'
    where id=order_id;
  perform public.edukongo_payment_apply_callback('STATE-FAILED-PENDING','failed',1600,'MTN','{}'::jsonb);
  perform public.edukongo_payment_apply_callback('STATE-FAILED-PENDING','pending',1600,'MTN','{}'::jsonb);
  if (select status from public.edukongo_payment_orders where id=order_id) <> 'failed' then
    raise exception 'Late pending callback reopened a failed payment order';
  end if;

  r := public.edukongo_payment_create_order(
    '10000000-0000-4000-8000-000000000006','AIRTEL','242056245909',2600,12
  );
  order_id := (r->>'order_id')::uuid;
  update public.edukongo_payment_orders
    set openpay_reference='STATE-CANCELLED-PENDING',status='pending'
    where id=order_id;
  perform public.edukongo_payment_apply_callback('STATE-CANCELLED-PENDING','cancelled',2600,'AIRTEL','{}'::jsonb);
  perform public.edukongo_payment_apply_callback('STATE-CANCELLED-PENDING','pending',2600,'AIRTEL','{}'::jsonb);
  if (select status from public.edukongo_payment_orders where id=order_id) <> 'cancelled' then
    raise exception 'Late pending callback reopened a cancelled payment order';
  end if;
end
$$;

select 'Subscription pricing, historical plan preservation and payment state tests passed' as result;
