\set ON_ERROR_STOP on

-- Disposable PostgreSQL fixture: multi-school isolation for the legacy RPC.
-- No Supabase or production credentials/data are used.
create schema if not exists auth;
create or replace function auth.uid()
returns uuid
language sql
stable
as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;

create table public.edukongo_school_admins (
  user_id uuid not null,
  school_id uuid not null
);
create table public.edukongo_student_accounts (
  school_id uuid not null,
  student_id text not null,
  enabled boolean not null,
  primary key (school_id, student_id)
);

create or replace function public.edukongo_student_account_toggle(
  p_student_id text,
  p_enabled boolean
)
returns boolean
language sql
as $$ select false $$;

\ir ../../supabase/patches/20261227_student_account_toggle_multischool_guard_proposal.sql

-- User A belongs to exactly one school; only that school's duplicate student
-- identifier may be updated.
select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', false);
insert into public.edukongo_school_admins(user_id, school_id) values
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111');
insert into public.edukongo_student_accounts(school_id, student_id, enabled) values
 ('11111111-1111-4111-8111-111111111111','STU-001',true),
 ('22222222-2222-4222-8222-222222222222','STU-001',true);

do $$
begin
  if public.edukongo_student_account_toggle('STU-001', false) is not true then
    raise exception 'Single-school toggle did not return true';
  end if;
  if (select enabled from public.edukongo_student_accounts where school_id='11111111-1111-4111-8111-111111111111' and student_id='STU-001') is not false then
    raise exception 'The authorized school account was not updated';
  end if;
  if (select enabled from public.edukongo_student_accounts where school_id='22222222-2222-4222-8222-222222222222' and student_id='STU-001') is not true then
    raise exception 'The other school account was modified';
  end if;
end
$$;

-- Reset the fixture so any subsequent false value can only come from User B.\nupdate public.edukongo_student_accounts set enabled = true;\n\n-- User B belongs to two schools: the ambiguous legacy call must fail closed\n-- and must not update either matching account.\nselect set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', false);
insert into public.edukongo_school_admins(user_id, school_id) values
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','11111111-1111-4111-8111-111111111111'),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','22222222-2222-4222-8222-222222222222');

do $$
begin
  begin
    perform public.edukongo_student_account_toggle('STU-001', false);
    raise exception 'Multi-school toggle unexpectedly succeeded';
  exception when sqlstate '22023' then
    null;
  end;
  if exists (select 1 from public.edukongo_student_accounts where student_id='STU-001' and enabled is false) then
    raise exception 'Ambiguous multi-school request modified an account';
  end if;
end
$$;

-- User C has no school membership and must be denied.
select set_config('request.jwt.claim.sub', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc', false);
do $$
begin
  begin
    perform public.edukongo_student_account_toggle('STU-001', false);
    raise exception 'Unassigned user unexpectedly succeeded';
  exception when insufficient_privilege then
    null;
  end;
end
$$;

select 'Multi-school legacy RPC isolation checks passed' as result;
