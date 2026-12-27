\set ON_ERROR_STOP on

-- Disposable PostgreSQL fixture. No Supabase or production credentials/data.
create schema auth;
create or replace function auth.uid()
returns uuid
language sql
stable
as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;

do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    create role anon;
  end if;
end
$$;

create table public.edukongo_manual_payment_requests (
  id uuid primary key,
  created_by uuid not null,
  status text not null default 'pending_email_verification',
  otp_hash text,
  otp_expires_at timestamptz,
  otp_attempts integer not null default 0,
  verified_at timestamptz
);

-- The patch uses CREATE OR REPLACE, so provide the existing signature first.
create or replace function public.edukongo_manual_payment_verify(
  p_request_id uuid,
  p_otp_hash text
)
returns jsonb
language sql
as $$ select jsonb_build_object('success', false) $$;

grant execute on function public.edukongo_manual_payment_verify(uuid, text) to authenticated;

\ir ../../supabase/patches/20261227_manual_payment_otp_persistence_proposal.sql
\ir ../../supabase/patches/20261227_manual_payment_email_failure_proposal.sql

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', false);

insert into public.edukongo_manual_payment_requests
  (id, created_by, status, otp_hash, otp_expires_at, otp_attempts)
values
  ('10000000-0000-4000-8000-000000000001', auth.uid(), 'pending_email_verification', repeat('b',64), now() + interval '10 minutes', 0),
  ('10000000-0000-4000-8000-000000000002', auth.uid(), 'pending_email_verification', repeat('b',64), now() - interval '1 minute', 0),
  ('10000000-0000-4000-8000-000000000003', auth.uid(), 'pending_email_verification', repeat('a',64), now() + interval '10 minutes', 0),
  ('10000000-0000-4000-8000-000000000004', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'pending_email_verification', repeat('b',64), now() + interval '10 minutes', 0),
  ('10000000-0000-4000-8000-000000000005', auth.uid(), 'pending_email_verification', repeat('d',64), now() + interval '10 minutes', 0),
  ('10000000-0000-4000-8000-000000000006', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'pending_email_verification', repeat('e',64), now() + interval '10 minutes', 0);

do $$
declare
  result jsonb;
  i integer;
begin
  -- Wrong OTP attempts are committed, and the fifth closes the request.
  for i in 1..4 loop
    result := public.edukongo_manual_payment_verify(
      '10000000-0000-4000-8000-000000000001', repeat('c',64)
    );
    if result->>'code' <> 'incorrect_code'
       or (result->>'attempts_remaining')::integer <> 5-i then
      raise exception 'Unexpected response for wrong OTP attempt %: %', i, result;
    end if;
  end loop;

  result := public.edukongo_manual_payment_verify(
    '10000000-0000-4000-8000-000000000001', repeat('c',64)
  );
  if result->>'code' <> 'too_many_attempts' then
    raise exception 'Fifth wrong attempt did not lock request: %', result;
  end if;

  if not exists (
    select 1 from public.edukongo_manual_payment_requests
    where id='10000000-0000-4000-8000-000000000001'
      and otp_attempts=5 and status='expired'
      and otp_hash is null and otp_expires_at is null
  ) then
    raise exception 'Fifth attempt state was not persisted';
  end if;

  result := public.edukongo_manual_payment_verify(
    '10000000-0000-4000-8000-000000000001', repeat('b',64)
  );
  if result->>'code' <> 'not_pending' then
    raise exception 'Locked request was not closed: %', result;
  end if;

  -- Expiration is persisted without raising an exception.
  result := public.edukongo_manual_payment_verify(
    '10000000-0000-4000-8000-000000000002', repeat('b',64)
  );
  if result->>'code' <> 'expired' then
    raise exception 'Expired OTP returned unexpected response: %', result;
  end if;
  if not exists (
    select 1 from public.edukongo_manual_payment_requests
    where id='10000000-0000-4000-8000-000000000002'
      and status='expired' and otp_hash is null and otp_expires_at is null
  ) then
    raise exception 'Expired state was not persisted';
  end if;

  -- Correct OTP advances to owner review and clears the OTP secret.
  result := public.edukongo_manual_payment_verify(
    '10000000-0000-4000-8000-000000000003', repeat('a',64)
  );
  if result->>'success' <> 'true'
     or result->>'status' <> 'pending_owner_review' then
    raise exception 'Correct OTP failed: %', result;
  end if;
  if not exists (
    select 1 from public.edukongo_manual_payment_requests
    where id='10000000-0000-4000-8000-000000000003'
      and status='pending_owner_review' and verified_at is not null
      and otp_hash is null and otp_expires_at is null
  ) then
    raise exception 'Successful verification state was not persisted';
  end if;
end
$$;

-- A user cannot verify another user's request.
do $$
begin
  begin
    perform public.edukongo_manual_payment_verify(
      '10000000-0000-4000-8000-000000000004', repeat('b',64)
    );
    raise exception 'Cross-user request unexpectedly succeeded';
  exception when insufficient_privilege then
    null;
  end;
end
$$;

-- Malformed hashes must be rejected.
do $$
begin
  begin
    perform public.edukongo_manual_payment_verify(
      '10000000-0000-4000-8000-000000000003', 'not-a-sha256'
    );
    raise exception 'Malformed hash unexpectedly succeeded';
  exception when raise_exception then
    if sqlerrm = 'Malformed hash unexpectedly succeeded' then
      raise;
    end if;
  end;
end
$$;

do $$
declare cleaned boolean;
begin
  cleaned := public.edukongo_manual_payment_email_failed(
    '10000000-0000-4000-8000-000000000005'
  );
  if cleaned is not true then
    raise exception 'Own failed-email request was not cleaned up';
  end if;
  if not exists (
    select 1 from public.edukongo_manual_payment_requests
    where id='10000000-0000-4000-8000-000000000005'
      and status='expired' and otp_hash is null and otp_expires_at is null
  ) then
    raise exception 'Failed-email request state was not persisted';
  end if;
  if public.edukongo_manual_payment_email_failed(
    '10000000-0000-4000-8000-000000000005'
  ) is not false then
    raise exception 'Repeated cleanup should be a harmless no-op';
  end if;
  if public.edukongo_manual_payment_email_failed(
    '10000000-0000-4000-8000-000000000006'
  ) is not false then
    raise exception 'A user cleaned up another user request';
  end if;
  if not exists (
    select 1 from public.edukongo_manual_payment_requests
    where id='10000000-0000-4000-8000-000000000006'
      and status='pending_email_verification' and otp_hash=repeat('e',64)
  ) then
    raise exception 'Foreign request was modified';
  end if;
end
$$;

select 'OTP isolated PostgreSQL regression checks passed' as result;
