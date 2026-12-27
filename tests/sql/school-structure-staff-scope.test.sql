\set ON_ERROR_STOP on

-- Disposable PostgreSQL schema contract checks.
-- These tests validate the proposed schema objects; they do NOT prove that
-- teacher read/write payloads are filtered. That remains a release blocker.
CREATE SCHEMA auth;
CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid LANGUAGE sql STABLE AS $$
  SELECT NULLIF(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;

DO $$
BEGIN
  IF to_regclass('public.edukongo_schools') IS NULL
     OR to_regclass('public.edukongo_school_requests') IS NULL
     OR to_regclass('public.edukongo_school_admins') IS NULL
     OR to_regclass('public.edukongo_staff') IS NULL
     OR to_regclass('public.edukongo_staff_classes') IS NULL THEN
    RAISE EXCEPTION 'Required baseline EduKongo tables are missing from fixture';
  END IF;
END
$$;

CREATE TABLE public.edukongo_schools (
  id uuid PRIMARY KEY,
  name text NOT NULL,
  data jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE TABLE public.edukongo_school_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  requester uuid NOT NULL,
  status text NOT NULL DEFAULT 'pending',
  school_id uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  reviewed_at timestamptz
);
CREATE TABLE public.edukongo_school_admins (
  school_id uuid NOT NULL,
  user_id uuid NOT NULL,
  PRIMARY KEY(school_id,user_id)
);
CREATE TABLE public.edukongo_staff (
  school_id uuid NOT NULL,
  user_id uuid NOT NULL,
  staff_role text NOT NULL,
  PRIMARY KEY(school_id,user_id)
);
CREATE TABLE public.edukongo_staff_classes (
  school_id uuid NOT NULL,
  user_id uuid NOT NULL,
  cls text NOT NULL,
  PRIMARY KEY(school_id,user_id,cls),
  FOREIGN KEY(school_id,user_id) REFERENCES public.edukongo_staff(school_id,user_id) ON DELETE CASCADE
);
CREATE TABLE auth.users (
  id uuid PRIMARY KEY,
  email text,
  email_confirmed_at timestamptz
);
CREATE OR REPLACE FUNCTION public.edukongo_platform_owner_check()
RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT false $$;
CREATE OR REPLACE FUNCTION public.edukongo_platform_owner_audit_write(text,text,text,jsonb)
RETURNS void LANGUAGE sql AS $$ SELECT $$;

\ir ../../supabase/patches/20261227_school_structure_and_staff_scope_proposal.sql

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.edukongo_school_requests'::regclass
      AND conname='edukongo_school_requests_school_type_check'
  ) THEN RAISE EXCEPTION 'School type constraint was not created'; END IF;

  IF to_regclass('public.edukongo_staff_subjects') IS NULL THEN
    RAISE EXCEPTION 'Teacher subject assignment table was not created';
  END IF;

  IF (SELECT relrowsecurity FROM pg_class WHERE oid='public.edukongo_staff_subjects'::regclass) IS NOT TRUE THEN
    RAISE EXCEPTION 'Teacher subject assignment table must have RLS enabled';
  END IF;

  IF has_table_privilege('authenticated','public.edukongo_staff_subjects','SELECT')
     OR has_table_privilege('authenticated','public.edukongo_staff_subjects','INSERT')
     OR has_table_privilege('authenticated','public.edukongo_staff_subjects','UPDATE')
     OR has_table_privilege('authenticated','public.edukongo_staff_subjects','DELETE') THEN
    RAISE EXCEPTION 'Authenticated role must not access assignment table directly';
  END IF;

  IF to_regprocedure('public.edukongo_request_school(text,text)') IS NULL
     OR to_regprocedure('public.edukongo_staff_assignments_set(uuid,text,jsonb)') IS NULL
     OR to_regprocedure('public.edukongo_staff_assignments_list(uuid)') IS NULL THEN
    RAISE EXCEPTION 'Expected school/assignment RPC signature is missing';
  END IF;
END
$$;

SELECT 'School structure and teacher assignment schema checks passed' AS result;
