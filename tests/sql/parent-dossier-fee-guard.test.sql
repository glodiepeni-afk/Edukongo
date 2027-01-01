\set ON_ERROR_STOP on

-- Disposable PostgreSQL regression fixture; never connects to Supabase/prod.
CREATE SCHEMA auth;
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

INSERT INTO public.edukongo_parent_accounts VALUES
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', true);
INSERT INTO public.edukongo_parent_student_links VALUES
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111','STU-1',true);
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

SELECT 'Parent dossier fee guard regression checks passed' AS result;
