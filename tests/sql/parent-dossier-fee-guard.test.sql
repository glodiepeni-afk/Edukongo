\set ON_ERROR_STOP on

-- Disposable PostgreSQL regression fixture; never connects to Supabase/prod.
CREATE SCHEMA auth;
DO $
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
END
$;
CREATE TABLE auth.users (id uuid PRIMARY KEY,email text,email_confirmed_at timestamptz);
CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid LANGUAGE sql STABLE AS $$
  SELECT NULLIF(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;

CREATE TABLE public.edukongo_parent_accounts (
  user_id uuid PRIMARY KEY,
  enabled boolean NOT NULL
);
CREATE TABLE public.edukongo_parent_student_links (
  parent_user_id uuid NOT NULL,
  school_id uuid NOT NULL,
  student_id text NOT NULL,
  enabled boolean NOT NULL
);
CREATE TABLE public.edukongo_schools (
  id uuid PRIMARY KEY,
  data jsonb NOT NULL,
  version integer NOT NULL DEFAULT 1
);
CREATE TABLE public.edukongo_student_accounts (
  school_id uuid NOT NULL,
  student_id text NOT NULL,
  user_id uuid NOT NULL,
  enabled boolean NOT NULL DEFAULT true,
  PRIMARY KEY(school_id,student_id),
  UNIQUE(user_id)
);
CREATE TABLE public.edukongo_school_access (
  school_id uuid PRIMARY KEY,
  allowed boolean NOT NULL
);
CREATE OR REPLACE FUNCTION public.edukongo_school_access_check(p_school_id uuid)
RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT jsonb_build_object('allowed', COALESCE(
    (SELECT allowed FROM public.edukongo_school_access WHERE school_id=p_school_id), false
  ))
$$;

CREATE OR REPLACE FUNCTION public.edukongo_parent_dossier(
  p_school_id uuid, p_student_id text, p_term text DEFAULT NULL
)
RETURNS jsonb LANGUAGE sql AS $$ SELECT '{}'::jsonb $$;

\ir ../../supabase/patches/20261227_parent_dossier_fee_guard_proposal.sql
\ir ../../supabase/patches/20261228_parent_portal_read_receipts_proposal.sql

INSERT INTO auth.users(id,email,email_confirmed_at) VALUES
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','parent1@example.test',now()),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','parent2@example.test',now()),
 ('cccccccc-cccc-4ccc-8ccc-cccccccccccc','student@example.test',now());
INSERT INTO public.edukongo_parent_accounts VALUES
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', true),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', true);
INSERT INTO public.edukongo_student_accounts VALUES
 ('11111111-1111-4111-8111-111111111111','STU-1','cccccccc-cccc-4ccc-8ccc-cccccccccccc',true);
INSERT INTO public.edukongo_parent_student_links VALUES
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111','STU-1',true),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','11111111-1111-4111-8111-111111111111','STU-1',true);
INSERT INTO public.edukongo_school_access VALUES
 ('11111111-1111-4111-8111-111111111111',true);
SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',false);

-- Valid fixture factory: one child, one grade, no payments by default.
INSERT INTO public.edukongo_schools(id,data,version) VALUES
 ('11111111-1111-4111-8111-111111111111',
  '{"school":"École test","students":[{"id":"STU-1","cls":"6e","name":"Élève"}],"schoolProfile":{"fees":{"6e":100000},"timetable":{"6e":[]}},"payments":[],"grades":[{"sid":"STU-1","subject":"Maths","note":"15","coef":"1","term":"T1"}],"parentMessages":[],"attendance":{},"incidents":[]}',
  1);

DO $$
DECLARE result jsonb;
BEGIN
  -- Positive balance: dossier may open, but grades stay hidden.
  result := public.edukongo_parent_dossier('11111111-1111-4111-8111-111111111111','STU-1');
  IF result->'grades' IS NOT NULL AND result->'grades' <> 'null'::jsonb THEN
    RAISE EXCEPTION 'Grades were exposed while a balance remained due';
  END IF;
  IF (result->'payment'->>'remaining')::numeric <> 100000 THEN
    RAISE EXCEPTION 'Unexpected remaining balance';
  END IF;

  -- Missing fee: never fail open, even if there are no payments.
  UPDATE public.edukongo_schools
  SET data=jsonb_set(data,'{schoolProfile,fees}','{}'::jsonb)
  WHERE id='11111111-1111-4111-8111-111111111111';
  result := public.edukongo_parent_dossier('11111111-1111-4111-8111-111111111111','STU-1');
  IF result->'grades' IS NOT NULL AND result->'grades' <> 'null'::jsonb THEN
    RAISE EXCEPTION 'Grades were exposed when annual fee was missing';
  END IF;
  IF result->'payment'->'annual_fee' <> 'null'::jsonb THEN
    RAISE EXCEPTION 'Missing fee was not represented as null';
  END IF;

  -- Negative fee: reject grade access.
  UPDATE public.edukongo_schools
  SET data=jsonb_set(data,'{schoolProfile,fees}','{"6e":-1}'::jsonb)
  WHERE id='11111111-1111-4111-8111-111111111111';
  result := public.edukongo_parent_dossier('11111111-1111-4111-8111-111111111111','STU-1');
  IF result->'grades' IS NOT NULL AND result->'grades' <> 'null'::jsonb THEN
    RAISE EXCEPTION 'Grades were exposed for negative annual fee';
  END IF;

  -- A negative tuition payment must not increase the amount considered paid.
  UPDATE public.edukongo_schools
  SET data=jsonb_set(data,'{schoolProfile,fees}','{"6e":100000}'::jsonb)
  WHERE id='11111111-1111-4111-8111-111111111111';
  UPDATE public.edukongo_schools
  SET data=jsonb_set(data,'{payments}',
    '[{"sid":"STU-1","amount":"-100000","motif":"Frais de scolarité"}]'::jsonb)
  WHERE id='11111111-1111-4111-8111-111111111111';
  result := public.edukongo_parent_dossier('11111111-1111-4111-8111-111111111111','STU-1');
  IF (result->'payment'->>'paid')::numeric <> 0
     OR (result->'payment'->>'remaining')::numeric <> 100000 THEN
    RAISE EXCEPTION 'Negative tuition payment incorrectly reduced the balance';
  END IF;
  IF result->'grades' IS NOT NULL AND result->'grades' <> 'null'::jsonb THEN
    RAISE EXCEPTION 'Negative tuition payment unlocked grades';
  END IF;

  -- Fully paid valid fee: grades become available.
  UPDATE public.edukongo_schools
  SET data=jsonb_set(data,'{schoolProfile,fees}','{"6e":100000}'::jsonb)
  WHERE id='11111111-1111-4111-8111-111111111111';
  UPDATE public.edukongo_schools
  SET data=jsonb_set(data,'{payments}',
    '[{"sid":"STU-1","amount":"100000","motif":"Frais de scolarité"}]'::jsonb)
  WHERE id='11111111-1111-4111-8111-111111111111';
  result := public.edukongo_parent_dossier('11111111-1111-4111-8111-111111111111','STU-1');
  IF jsonb_typeof(result->'grades') <> 'array'
     OR jsonb_array_length(result->'grades') <> 1 THEN
    RAISE EXCEPTION 'Grades were not available after full payment';
  END IF;
  IF (result->'payment'->>'remaining')::numeric <> 0 THEN
    RAISE EXCEPTION 'Fully paid account still has a balance';
  END IF;

  -- Legitimate zero fee is a valid no-balance case.
  UPDATE public.edukongo_schools
  SET data=jsonb_set(data,'{schoolProfile,fees}','{"6e":0}'::jsonb)
  WHERE id='11111111-1111-4111-8111-111111111111';
  UPDATE public.edukongo_schools
  SET data=jsonb_set(data,'{payments}','[]'::jsonb)
  WHERE id='11111111-1111-4111-8111-111111111111';
  result := public.edukongo_parent_dossier('11111111-1111-4111-8111-111111111111','STU-1');
  IF jsonb_typeof(result->'grades') <> 'array' THEN
    RAISE EXCEPTION 'Valid zero-fee school did not unlock grades';
  END IF;
END
$$;

-- Inactive subscription must deny the whole dossier.
UPDATE public.edukongo_school_access SET allowed=false
WHERE school_id='11111111-1111-4111-8111-111111111111';
DO $$
BEGIN
  BEGIN
    PERFORM public.edukongo_parent_dossier('11111111-1111-4111-8111-111111111111','STU-1');
    RAISE EXCEPTION 'Inactive subscription unexpectedly allowed dossier';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$$;
UPDATE public.edukongo_school_access SET allowed=true
WHERE school_id='11111111-1111-4111-8111-111111111111';

-- A parent without an active link must be denied.
DELETE FROM public.edukongo_parent_student_links;
DO $$
BEGIN
  BEGIN
    PERFORM public.edukongo_parent_dossier('11111111-1111-4111-8111-111111111111','STU-1');
    RAISE EXCEPTION 'Unlinked parent unexpectedly accessed dossier';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$$;


-- Parent/student read receipts are isolated by recipient and do not mutate
-- the shared school JSON or its version.
INSERT INTO public.edukongo_schools(id,data,version) VALUES
 ('22222222-2222-4222-8222-222222222222',
  '{"school":"École messages","students":[{"id":"STU-2","cls":"6e","name":"Élève 2"}],"schoolProfile":{"fees":{"6e":0},"timetable":{"6e":[]}},"payments":[],"grades":[],"parentMessages":[{"id":"MSG-1","sid":"STU-2","type":"Information","message":"Message un","createdAt":"2026-12-01T10:00:00Z","readAt":null},{"id":"MSG-2","sid":"STU-2","type":"Information","message":"Message deux","createdAt":"2026-12-02T10:00:00Z","readAt":"2026-12-02T12:00:00Z"}],"attendance":{},"incidents":[]}',
  7);
-- Use the same linked accounts for this second school and its student.
INSERT INTO public.edukongo_schools(id,data,version) VALUES
 ('11111111-1111-4111-8111-111111111111',
  '{"school":"École test","students":[{"id":"STU-1","cls":"6e","name":"Élève"}],"schoolProfile":{"fees":{"6e":0},"timetable":{"6e":[]}},"payments":[],"grades":[],"parentMessages":[{"id":"MSG-1","sid":"STU-1","type":"Information","message":"Message un","createdAt":"2026-12-01T10:00:00Z","readAt":null},{"id":"MSG-2","sid":"STU-1","type":"Information","message":"Message deux","createdAt":"2026-12-02T10:00:00Z","readAt":"2026-12-02T12:00:00Z"}],"attendance":{},"incidents":[]}',
  7)
ON CONFLICT (id) DO UPDATE SET data=excluded.data,version=excluded.version;

DO $$
DECLARE
  result jsonb;
  before_version integer;
  after_version integer;
BEGIN
  -- The first parent sees only the accessible child's minimal information.
  PERFORM set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',false);
  result:=public.edukongo_parent_portal_children();
  IF jsonb_array_length(result)<>1
     OR result->0->>'access_allowed'<>'true'
     OR result->0->'student'->>'name'<>'Élève' THEN
    RAISE EXCEPTION 'Parent portal child list did not return the authorized minimal child';
  END IF;

  SELECT version INTO before_version FROM public.edukongo_schools
  WHERE id='11111111-1111-4111-8111-111111111111';
  result:=public.edukongo_parent_dossier('11111111-1111-4111-8111-111111111111','STU-1');
  IF jsonb_array_length(result->'messages')<>2
     OR result->'messages'->0->>'readAt' IS NULL
     OR result->'messages'->1->>'readAt' IS NULL THEN
    RAISE EXCEPTION 'Parent messages were not marked read for the first parent';
  END IF;
  SELECT version INTO after_version FROM public.edukongo_schools
  WHERE id='11111111-1111-4111-8111-111111111111';
  IF after_version<>before_version THEN
    RAISE EXCEPTION 'Reading parent messages unexpectedly changed the shared school version';
  END IF;
  IF (SELECT count(*) FROM public.edukongo_message_read_receipts
      WHERE school_id='11111111-1111-4111-8111-111111111111'
        AND recipient_user_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
        AND recipient_type='parent')<>2 THEN
    RAISE EXCEPTION 'The first parent must receive two individual read receipts';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.edukongo_message_read_receipts
    WHERE school_id='11111111-1111-4111-8111-111111111111'
      AND recipient_user_id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
  ) THEN
    RAISE EXCEPTION 'Reading by one parent must not mark messages read for another parent';
  END IF;

  -- The second parent gets an independent receipt, not the first parent's readAt.
  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',false);
  result:=public.edukongo_parent_dossier('11111111-1111-4111-8111-111111111111','STU-1');
  IF jsonb_array_length(result->'messages')<>2
     OR (SELECT count(*) FROM public.edukongo_message_read_receipts
         WHERE school_id='11111111-1111-4111-8111-111111111111'
           AND recipient_user_id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
           AND recipient_type='parent')<>2 THEN
    RAISE EXCEPTION 'The second parent must receive their own read receipts';
  END IF;

  -- The student has a separate recipient type and separate read state.
  PERFORM set_config('request.jwt.claim.sub','cccccccc-cccc-4ccc-8ccc-cccccccccccc',false);
  result:=public.edukongo_student_messages();
  IF jsonb_array_length(result)<>2
     OR (SELECT count(*) FROM public.edukongo_message_read_receipts
         WHERE school_id='11111111-1111-4111-8111-111111111111'
           AND recipient_user_id='cccccccc-cccc-4ccc-8ccc-cccccccccccc'
           AND recipient_type='student')<>2 THEN
    RAISE EXCEPTION 'Student messages must have independent read receipts';
  END IF;
END
$$;

-- Expired subscription is hidden in the parent chooser and blocks student messages.
UPDATE public.edukongo_school_access SET allowed=false
WHERE school_id='11111111-1111-4111-8111-111111111111';
DO $$
DECLARE result jsonb;
BEGIN
  PERFORM set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',false);
  result:=public.edukongo_parent_portal_children();
  IF jsonb_array_length(result)<>1
     OR result->0->>'access_allowed'<>'false'
     OR result->0 ? 'student' THEN
    RAISE EXCEPTION 'Blocked school must not expose child details in parent chooser';
  END IF;

  PERFORM set_config('request.jwt.claim.sub','cccccccc-cccc-4ccc-8ccc-cccccccccccc',false);
  BEGIN
    PERFORM public.edukongo_student_messages();
    RAISE EXCEPTION 'Expired subscription unexpectedly allowed student messages';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$$;
UPDATE public.edukongo_school_access SET allowed=true
WHERE school_id='11111111-1111-4111-8111-111111111111';

DO $$
BEGIN
  IF NOT has_function_privilege('authenticated','public.edukongo_student_messages()','EXECUTE') THEN
    RAISE EXCEPTION 'Authenticated students must be able to call the secured messages RPC';
  END IF;
  IF has_function_privilege('anon','public.edukongo_student_messages()','EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous users must not execute the student messages RPC';
  END IF;
  IF has_table_privilege('authenticated','public.edukongo_message_read_receipts','SELECT') THEN
    RAISE EXCEPTION 'Read receipt table must not be directly readable through the Data API';
  END IF;
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid='public.edukongo_message_read_receipts'::regclass) THEN
    RAISE EXCEPTION 'Read receipt table must have RLS enabled';
  END IF;
END
$$;

SELECT 'Parent dossier fee guard regression checks passed' AS result;
