\set ON_ERROR_STOP on

CREATE SCHEMA auth;
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
END
$$;
CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid LANGUAGE sql STABLE AS $$
  SELECT NULLIF(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;

CREATE TABLE public.edukongo_schools (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  data jsonb NOT NULL DEFAULT '{}'::jsonb,
  version bigint NOT NULL DEFAULT 1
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
CREATE TABLE public.edukongo_platform_admins (
  user_id uuid PRIMARY KEY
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
  email_confirmed_at timestamptz,
  raw_user_meta_data jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE OR REPLACE FUNCTION public.edukongo_platform_owner_check()
RETURNS boolean LANGUAGE sql STABLE AS $owner$ SELECT true $owner$;
CREATE OR REPLACE FUNCTION public.edukongo_platform_owner_audit_write(text,text,text,jsonb)
RETURNS void LANGUAGE sql AS $$ SELECT $$;
CREATE OR REPLACE FUNCTION public.edukongo_school_access_check(p_school uuid)
RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT '{"allowed":true}'::jsonb $$;

\ir ../../supabase/patches/20261227_school_structure_and_staff_scope_proposal.sql
\ir ../../supabase/patches/20261228_school_sector_cycles_registration_proposal.sql

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.edukongo_school_requests'::regclass AND conname='edukongo_school_requests_school_type_check') THEN
    RAISE EXCEPTION 'School type constraint missing';
  END IF;
  IF to_regclass('public.edukongo_staff_subjects') IS NULL THEN RAISE EXCEPTION 'Teacher subject assignment table missing'; END IF;
  IF (SELECT relrowsecurity FROM pg_class WHERE oid='public.edukongo_staff_subjects'::regclass) IS NOT TRUE THEN RAISE EXCEPTION 'RLS must be enabled'; END IF;
  IF has_table_privilege('authenticated','public.edukongo_staff_subjects','SELECT')
     OR has_table_privilege('authenticated','public.edukongo_staff_subjects','INSERT')
     OR has_table_privilege('authenticated','public.edukongo_staff_subjects','UPDATE')
     OR has_table_privilege('authenticated','public.edukongo_staff_subjects','DELETE') THEN
    RAISE EXCEPTION 'Authenticated users must not access assignment table directly';
  END IF;
END
$$;

INSERT INTO public.edukongo_schools(id,name,data,version) VALUES
('00000000-0000-0000-0000-000000000001','École Test',
 jsonb_build_object(
   'school','École Test',
   'students',jsonb_build_array(
     jsonb_build_object('id','s1','cls','CP1','name','Élève A'),
     jsonb_build_object('id','s2','cls','CP2','name','Élève B')
   ),
   'attendance',jsonb_build_object('2026-12-27',jsonb_build_object('s1',true,'s2',false)),
   'subjectAttendance',jsonb_build_object(
     '2026-12-27|CP1|Français',jsonb_build_object('s1',true,'s2',false),
     '2026-12-27|CP1|Mathématiques',jsonb_build_object('s1',true),
     '2026-12-27|CP2|Mathématiques',jsonb_build_object('s2',true)
   ),
   'grades',jsonb_build_array(
     jsonb_build_object('sid','s1','term','1','subject','Français','composition',15),
     jsonb_build_object('sid','s1','term','1','subject','Mathématiques','composition',17),
     jsonb_build_object('sid','s2','term','1','subject','Mathématiques','composition',18)
   ),
   'subjects',jsonb_build_object('CP1',jsonb_build_array('Français','Mathématiques')),
   'events',jsonb_build_array(
     jsonb_build_object('id','e1','cls','CP1','subject','Français','title','Événement classe CP1'),
     jsonb_build_object('id','e2','cls','CP2','subject','Mathématiques','title','Événement classe CP2')
   ),
   'schoolProfile',jsonb_build_object(
     'managerTitle','Proviseur',
     'fees',jsonb_build_object('CP1',125000),
     'timetable',jsonb_build_object('CP1','[]'::jsonb)
   ),
   'payments',jsonb_build_array()
 ),1);

INSERT INTO auth.users(id,email,email_confirmed_at) VALUES
('00000000-0000-0000-0000-000000000010','admin@example.test',now()),
('00000000-0000-0000-0000-000000000011','teacher@example.test',now()),
('00000000-0000-0000-0000-000000000012','teacher2@example.test',now()),
('00000000-0000-0000-0000-000000000013','promoter@example.test',now()),
('00000000-0000-0000-0000-000000000014','proviseur@example.test',now()),
('00000000-0000-0000-0000-000000000015','requester@example.test',now());
INSERT INTO public.edukongo_platform_admins(user_id) VALUES ('00000000-0000-0000-0000-000000000010');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000010',false);
SELECT public.edukongo_request_school('École Primaire Démo','primaire','Promoteur');
DO $$
DECLARE req record;
BEGIN
  SELECT school_type,manager_title INTO req FROM public.edukongo_school_requests
  WHERE requester='00000000-0000-0000-0000-000000000010' AND name='École Primaire Démo';
  IF req.school_type<>'primaire' OR req.manager_title<>'Promoteur' THEN
    RAISE EXCEPTION 'School type and initial leader title were not persisted';
  END IF;
END
$$;

-- Approval must carry the selected cycle and initial leader title into the new school.
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000015',false);
SELECT public.edukongo_request_school('Lycée Démo','lycee','Proviseur');
DO $$
DECLARE request_id uuid; created_school_id uuid; school_data jsonb;
BEGIN
  SELECT id INTO request_id FROM public.edukongo_school_requests
  WHERE requester='00000000-0000-0000-0000-000000000015' AND name='Lycée Démo';
  created_school_id:=public.edukongo_review_school(request_id,true);
  SELECT data INTO school_data FROM public.edukongo_schools WHERE id=created_school_id;
  IF school_data->>'schoolType'<>'lycee'
     OR school_data#>>'{schoolProfile,managerTitle}'<>'Proviseur' THEN
    RAISE EXCEPTION 'School approval did not persist cycle and initial leader title';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.edukongo_school_admins a
    WHERE a.school_id=created_school_id AND a.user_id='00000000-0000-0000-0000-000000000015'
  ) THEN RAISE EXCEPTION 'Approved school requester was not made initial administrator'; END IF;
END
$$;

INSERT INTO public.edukongo_school_admins VALUES
('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000010');
INSERT INTO public.edukongo_staff VALUES
('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000011','Enseignant'),
('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000012','Enseignant');

SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000010',false);
SELECT public.edukongo_staff_assignments_set(
 '00000000-0000-0000-0000-000000000001',
 'teacher@example.test',
 '[{"cls":"CP1","subject":"Français"},{"cls":"CP1","subject":"Mathématiques"}]'::jsonb
);

DO $$
DECLARE rejected boolean;
BEGIN
  rejected:=false;
  BEGIN
    PERFORM public.edukongo_staff_assignments_set(
      '00000000-0000-0000-0000-000000000001',
      'teacher2@example.test',
      '[{"cls":"CP1","subject":"Matière inventée"}]'::jsonb
    );
  EXCEPTION WHEN OTHERS THEN rejected:=true;
  END;
  IF NOT rejected THEN RAISE EXCEPTION 'Unknown subject assignment unexpectedly succeeded'; END IF;

  rejected:=false;
  BEGIN
    PERFORM public.edukongo_staff_assignments_set(
      '00000000-0000-0000-0000-000000000001',
      'teacher2@example.test',
      '[{"cls":"Classe inconnue","subject":"Français"}]'::jsonb
    );
  EXCEPTION WHEN OTHERS THEN rejected:=true;
  END;
  IF NOT rejected THEN RAISE EXCEPTION 'Unknown class assignment unexpectedly succeeded'; END IF;
END
$$;

DO $$
DECLARE memberships jsonb; snapshot jsonb; title_value text;
BEGIN
  memberships := public.edukongo_my_staff();
  IF memberships->0->>'role'<>'Directeur'
     OR memberships->0->>'title'<>'Proviseur' THEN
    RAISE EXCEPTION 'Initial administrator must retain a separate permission role and displayed professional title';
  END IF;
  FOR title_value IN SELECT unnest(ARRAY['Promoteur','Directeur','Proviseur']) LOOP
    UPDATE public.edukongo_schools
    SET data=jsonb_set(data,'{schoolProfile,managerTitle}',to_jsonb(title_value),true)
    WHERE id='00000000-0000-0000-0000-000000000001';
    snapshot := public.edukongo_staff_read('00000000-0000-0000-0000-000000000001');
    IF snapshot->>'role'<>'Directeur'
       OR NOT (snapshot->'data' ? 'payments')
       OR NOT (snapshot->'data' ? 'schoolProfile') THEN
      RAISE EXCEPTION 'Initial administrator lost full administrative scope for title %',title_value;
    END IF;
  END LOOP;
  UPDATE public.edukongo_schools
  SET data=jsonb_set(data,'{schoolProfile,managerTitle}','"Proviseur"'::jsonb,true)
  WHERE id='00000000-0000-0000-0000-000000000001';
END
$$;

SELECT public.edukongo_staff_manage(
 '00000000-0000-0000-0000-000000000001','promoter@example.test','Promoteur'
);

SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000011',false);

DO $$
DECLARE snapshot jsonb; result jsonb; current_version bigint;
BEGIN
  snapshot := public.edukongo_staff_read('00000000-0000-0000-0000-000000000001');
  IF jsonb_array_length(snapshot#>'{data,students}')<>1 THEN RAISE EXCEPTION 'Teacher must see only assigned class students'; END IF;
  IF jsonb_array_length(snapshot#>'{data,grades}')<>2 THEN RAISE EXCEPTION 'Teacher must see both assigned subjects and no other class grades'; END IF;
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(snapshot#>'{data,grades}') g WHERE g->>'subject'='Français')
     OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(snapshot#>'{data,grades}') g WHERE g->>'subject'='Mathématiques') THEN
    RAISE EXCEPTION 'Teacher must receive each assigned subject';
  END IF;
  IF (SELECT count(*) FROM jsonb_object_keys(snapshot#>'{data,subjectAttendance}'))<>2 THEN RAISE EXCEPTION 'Teacher must see both assigned subject attendance keys'; END IF;
  IF jsonb_array_length(snapshot#>'{data,subjects,CP1}')<>2 THEN
    RAISE EXCEPTION 'Teacher must receive only both assigned subjects in the class catalogue';
  END IF;
  IF (SELECT count(*) FROM jsonb_object_keys(snapshot#>'{data,subjectAttendance,2026-12-27|CP1|Français}'))<>1 THEN
    RAISE EXCEPTION 'Teacher must not see a different-class student inside a subject-attendance key';
  END IF;
  IF (SELECT count(*) FROM jsonb_object_keys(snapshot#>'{data,attendance,2026-12-27}'))<>1 THEN RAISE EXCEPTION 'Teacher must see attendance only for assigned class students'; END IF;
  IF jsonb_array_length(snapshot#>'{data,events}')<>1
     OR snapshot#>>'{data,events,0,id}'<>'e1' THEN
    RAISE EXCEPTION 'Teacher must see only events in assigned class and subject';
  END IF;

  SELECT version INTO current_version FROM public.edukongo_schools WHERE id='00000000-0000-0000-0000-000000000001';
  BEGIN
    PERFORM public.edukongo_staff_write(
      '00000000-0000-0000-0000-000000000001',current_version,
      '{"grades":[{"sid":"s2","term":"1","subject":"Mathématiques","composition":19}]}'::jsonb
    );
    RAISE EXCEPTION 'Out-of-scope grade write unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  SELECT version INTO current_version FROM public.edukongo_schools WHERE id='00000000-0000-0000-0000-000000000001';
  BEGIN
    PERFORM public.edukongo_staff_write(
      '00000000-0000-0000-0000-000000000001',current_version,
      '{"subjects":{"CP1":["Fraude"]}}'::jsonb
    );
    RAISE EXCEPTION 'Teacher subject catalog write unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  result := public.edukongo_staff_write(
    '00000000-0000-0000-0000-000000000001',current_version,
    '{"grades":[{"sid":"s1","term":"1","subject":"Français","composition":16},{"sid":"s1","term":"1","subject":"Mathématiques","composition":18}]}'::jsonb
  );
  IF jsonb_array_length(result#>'{data,grades}')<>2 THEN RAISE EXCEPTION 'Valid assigned grade write did not return both assigned subjects'; END IF;

  -- Teacher syncs are partial views: writing one class must never erase
  -- another teacher's grades, attendance or subject-attendance entries.
  SELECT version INTO current_version FROM public.edukongo_schools
  WHERE id='00000000-0000-0000-0000-000000000001';
  PERFORM public.edukongo_staff_write(
    '00000000-0000-0000-0000-000000000001',current_version,
    '{"attendance":{"2026-12-27":{"s1":false}}}'::jsonb
  );
  SELECT version INTO current_version FROM public.edukongo_schools
  WHERE id='00000000-0000-0000-0000-000000000001';
  PERFORM public.edukongo_staff_write(
    '00000000-0000-0000-0000-000000000001',current_version,
    '{"subjectAttendance":{"2026-12-27|CP1|Français":{"s1":false}}}'::jsonb
  );
  SELECT version INTO current_version FROM public.edukongo_schools
  WHERE id='00000000-0000-0000-0000-000000000001';
  result := public.edukongo_staff_write(
    '00000000-0000-0000-0000-000000000001',current_version,
    '{"events":[{"id":"e3","cls":"CP1","subject":"Français","title":"Nouvel événement"}]}'::jsonb
  );
  IF jsonb_array_length(result#>'{data,events}')<>2 THEN
    RAISE EXCEPTION 'Teacher event creation should retain existing assigned events';
  END IF;
  IF (SELECT jsonb_array_length(data->'events') FROM public.edukongo_schools
      WHERE id='00000000-0000-0000-0000-000000000001')<>3 THEN
    RAISE EXCEPTION 'Teacher event sync must preserve existing events from all classes';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.edukongo_schools s,
      jsonb_array_elements(s.data->'events') ev
    WHERE s.id='00000000-0000-0000-0000-000000000001' AND ev->>'id'='e2'
  ) THEN RAISE EXCEPTION 'Teacher event sync erased another class event'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.edukongo_schools s,
      jsonb_array_elements(s.data->'grades') g
    WHERE s.id='00000000-0000-0000-0000-000000000001'
      AND g->>'sid'='s2' AND g->>'subject'='Mathématiques'
  ) THEN RAISE EXCEPTION 'Teacher sync erased another class grade'; END IF;
  IF (SELECT data#>>'{attendance,2026-12-27,s2}' FROM public.edukongo_schools
      WHERE id='00000000-0000-0000-0000-000000000001') IS DISTINCT FROM 'false' THEN
    RAISE EXCEPTION 'Teacher sync erased another class attendance';
  END IF;
  IF (SELECT data#>>'{subjectAttendance,2026-12-27|CP2|Mathématiques,s2}' FROM public.edukongo_schools
      WHERE id='00000000-0000-0000-0000-000000000001') IS DISTINCT FROM 'true' THEN
    RAISE EXCEPTION 'Teacher sync erased another class subject attendance';
  END IF;
  IF (SELECT data#>>'{subjectAttendance,2026-12-27|CP1|Français,s2}' FROM public.edukongo_schools
      WHERE id='00000000-0000-0000-0000-000000000001') IS DISTINCT FROM 'false' THEN
    RAISE EXCEPTION 'Teacher sync erased a different-class entry sharing an attendance key';
  END IF;
  IF (SELECT data#>>'{subjectAttendance,2026-12-27|CP1|Mathématiques,s1}' FROM public.edukongo_schools
      WHERE id='00000000-0000-0000-0000-000000000001') IS DISTINCT FROM 'true' THEN
    RAISE EXCEPTION 'Teacher sync erased another assigned subject attendance key';
  END IF;
END
$$;

-- A regular teacher must not gain staff-management powers.
DO $$
BEGIN
  BEGIN
    PERFORM public.edukongo_staff_manage(
      '00000000-0000-0000-0000-000000000001','teacher2@example.test','Caissier'
    );
    RAISE EXCEPTION 'Teacher unexpectedly managed school staff';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$$;

-- No assignments means no pedagogical student data.
DO $$
DECLARE snapshot jsonb;
BEGIN
  PERFORM set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000012',false);
  snapshot := public.edukongo_staff_read('00000000-0000-0000-0000-000000000001');
  IF jsonb_array_length(snapshot#>'{data,students}')<>0 THEN
    RAISE EXCEPTION 'Teacher without assignments must not see students';
  END IF;
  BEGIN
    PERFORM public.edukongo_staff_write(
      '00000000-0000-0000-0000-000000000001',
      (SELECT version FROM public.edukongo_schools WHERE id='00000000-0000-0000-0000-000000000001'),
      '{"grades":[{"sid":"s1","term":"1","subject":"Français","composition":12}]}'::jsonb
    );
    RAISE EXCEPTION 'Teacher without assignments unexpectedly wrote a grade';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM public.edukongo_staff_write(
      '00000000-0000-0000-0000-000000000001',
      (SELECT version FROM public.edukongo_schools WHERE id='00000000-0000-0000-0000-000000000001'),
      '{"attendance":{"2026-12-27":{"s1":false}}}'::jsonb
    );
    RAISE EXCEPTION 'Teacher without assignments unexpectedly wrote attendance';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$$;

-- Promoter can manage school staff; only the initial school administrator can
-- appoint another promoter/director.
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000013',false);
DO $$
DECLARE staff_rows jsonb;
BEGIN
  staff_rows := public.edukongo_staff_list('00000000-0000-0000-0000-000000000001');
  IF jsonb_array_length(staff_rows)<2 THEN RAISE EXCEPTION 'Promoter cannot list school staff'; END IF;
  PERFORM public.edukongo_staff_manage(
    '00000000-0000-0000-0000-000000000001','proviseur@example.test','Proviseur'
  );
  BEGIN
    PERFORM public.edukongo_staff_manage(
      '00000000-0000-0000-0000-000000000001','teacher2@example.test','Directeur'
    );
    RAISE EXCEPTION 'Promoter unexpectedly appointed a director';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$$;

SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000014',false);
DO $$
DECLARE snapshot jsonb;
BEGIN
  snapshot := public.edukongo_staff_read('00000000-0000-0000-0000-000000000001');
  IF snapshot->>'role'<>'Proviseur'
     OR jsonb_array_length(snapshot#>'{data,students}')<>2 THEN
    RAISE EXCEPTION 'Ordinary Proviseur should retain school-wide academic scope';
  END IF;
  IF snapshot#>'{data,payments}' IS DISTINCT FROM '[]'::jsonb
     OR snapshot#>'{data,schoolProfile,timetable}' IS DISTINCT FROM '{"CP1":[]}'::jsonb
     OR snapshot#>'{data,schoolProfile,fees}' IS NOT NULL
     OR snapshot#>'{data,schoolProfile,managerTitle}' IS NOT NULL THEN
    RAISE EXCEPTION 'Ordinary Proviseur must receive timetable only, never finance or administrative settings';
  END IF;

  -- The academic leader can update the timetable without replacing hidden
  -- administrative settings stored beside it in schoolProfile.
  PERFORM public.edukongo_staff_write(
    '00000000-0000-0000-0000-000000000001',
    (SELECT version FROM public.edukongo_schools WHERE id='00000000-0000-0000-0000-000000000001'),
    '{"schoolProfile":{"timetable":{"CP1":[{"day":"Lundi","start":"08:00","end":"09:00","subject":"Français"}]}}}'::jsonb
  );
  IF (SELECT data#>>'{schoolProfile,managerTitle}' FROM public.edukongo_schools
      WHERE id='00000000-0000-0000-0000-000000000001') IS DISTINCT FROM 'Proviseur'
     OR (SELECT data#>>'{schoolProfile,fees,CP1}' FROM public.edukongo_schools
         WHERE id='00000000-0000-0000-0000-000000000001') IS DISTINCT FROM '125000'
     OR (SELECT jsonb_array_length(data#>'{schoolProfile,timetable,CP1}')
         FROM public.edukongo_schools WHERE id='00000000-0000-0000-0000-000000000001')<>1 THEN
    RAISE EXCEPTION 'Timetable update must preserve hidden school settings';
  END IF;

  BEGIN
    PERFORM public.edukongo_staff_write(
      '00000000-0000-0000-0000-000000000001',
      (SELECT version FROM public.edukongo_schools WHERE id='00000000-0000-0000-0000-000000000001'),
      '{"schoolProfile":{"managerTitle":"Directeur"}}'::jsonb
    );
    RAISE EXCEPTION 'Ordinary Proviseur unexpectedly changed administrative school settings';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM public.edukongo_staff_write(
      '00000000-0000-0000-0000-000000000001',
      (SELECT version FROM public.edukongo_schools WHERE id='00000000-0000-0000-0000-000000000001'),
      '{"schoolProfile":{"timetable":{},"fees":{"CP1":1}}}'::jsonb
    );
    RAISE EXCEPTION 'Ordinary Proviseur unexpectedly changed school fees';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  IF jsonb_array_length(public.edukongo_staff_list('00000000-0000-0000-0000-000000000001'))<2 THEN
    RAISE EXCEPTION 'Proviseur should be able to manage ordinary school staff';
  END IF;
  PERFORM public.edukongo_staff_manage(
    '00000000-0000-0000-0000-000000000001','teacher2@example.test','Surveillant'
  );
  BEGIN
    PERFORM public.edukongo_staff_manage(
      '00000000-0000-0000-0000-000000000001','teacher2@example.test','Directeur'
    );
    RAISE EXCEPTION 'Proviseur unexpectedly appointed a director';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    PERFORM public.edukongo_staff_write(
      '00000000-0000-0000-0000-000000000001',
      (SELECT version FROM public.edukongo_schools WHERE id='00000000-0000-0000-0000-000000000001'),
      '{"schoolProfile":{"managerTitle":"Directeur"}}'::jsonb
    );
    RAISE EXCEPTION 'Ordinary Proviseur unexpectedly changed administrative school settings';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$$;

-- Removing all assignments must revoke the teacher's complete academic view.
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000010',false);
SELECT public.edukongo_staff_assignments_set(
 '00000000-0000-0000-0000-000000000001','teacher@example.test','[]'::jsonb
);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000011',false);
DO $$
DECLARE snapshot jsonb;
BEGIN
  snapshot:=public.edukongo_staff_read('00000000-0000-0000-0000-000000000001');
  IF jsonb_array_length(snapshot#>'{data,students}')<>0
     OR jsonb_array_length(snapshot#>'{data,grades}')<>0 THEN
    RAISE EXCEPTION 'Revoked teacher assignments must immediately remove academic data';
  END IF;
END
$$;


-- Sector/cycle registration: a mixed school can offer the same cycle in two
-- separate tracks, and the legacy schoolType stays compatible with the UI.
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000015',false);
SELECT public.edukongo_request_school(
  'Complexe Mixte Démo','Directeur','mixed',
  ARRAY['college']::text[],ARRAY['college']::text[],
  '{"general":{"college":{"classes":"6e, 5e, 4e, 3e","subjects":"Français, Mathématiques"}},"technical":{"college":{"classes":"6e, 5e, 4e, 3e","streams":"Électricité, Mécanique","workshops":"Atelier électrique","practicals":"Stages en entreprise"}}}'::jsonb
);

DO $$
DECLARE
  request_id uuid;
  request_row record;
  my_requests jsonb;
  owner_requests jsonb;
  created_school_id uuid;
  school_data jsonb;
BEGIN
  SELECT * INTO request_row FROM public.edukongo_school_requests
  WHERE requester='00000000-0000-0000-0000-000000000015'
    AND name='Complexe Mixte Démo';
  IF request_row.education_sector<>'mixed'
     OR request_row.school_type<>'college'
     OR request_row.manager_title<>'Directeur'
     OR request_row.general_cycles<>ARRAY['college']::text[]
     OR request_row.technical_cycles<>ARRAY['college']::text[]
     OR request_row.academic_setup#>>'{general,college,subjects}'<>'Français, Mathématiques'
     OR request_row.academic_setup#>>'{technical,college,streams}'<>'Électricité, Mécanique' THEN
    RAISE EXCEPTION 'Mixed school request did not persist separate general and technical cycle details';
  END IF;

  my_requests:=public.edukongo_my_school_requests();
  IF NOT EXISTS (
    SELECT 1 FROM jsonb_array_elements(my_requests) r
    WHERE r->>'name'='Complexe Mixte Démo'
      AND r->>'education_sector'='mixed'
      AND r->>'school_type'='college'
  ) THEN
    RAISE EXCEPTION 'A requester cannot read their own complete sector/cycle request';
  END IF;

  PERFORM set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000010',false);
  owner_requests:=public.edukongo_school_requests_list();
  IF NOT EXISTS (
    SELECT 1 FROM jsonb_array_elements(owner_requests) r
    WHERE r->>'name'='Complexe Mixte Démo'
      AND r->>'education_sector'='mixed'
      AND r->'technical_cycles' ? 'college'
  ) THEN
    RAISE EXCEPTION 'Owner review list does not expose sector and cycles';
  END IF;

  request_id:=request_row.id;
  created_school_id:=public.edukongo_review_school(request_id,true);
  SELECT data INTO school_data FROM public.edukongo_schools WHERE id=created_school_id;
  IF school_data->>'education_sector'<>'mixed'
     OR school_data->>'schoolType'<>'college'
     OR school_data->'general_cycles'<>'["college"]'::jsonb
     OR school_data->'technical_cycles'<>'["college"]'::jsonb
     OR school_data#>>'{schoolProfile,managerTitle}'<>'Directeur'
     OR school_data#>>'{academic_setup,general,college,subjects}'<>'Français, Mathématiques'
     OR school_data#>>'{academic_setup,technical,college,streams}'<>'Électricité, Mécanique' THEN
    RAISE EXCEPTION 'Approved mixed school did not retain both separate tracks and legacy class compatibility';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.edukongo_school_admins a
    WHERE a.school_id=created_school_id
      AND a.user_id='00000000-0000-0000-0000-000000000015'
  ) THEN
    RAISE EXCEPTION 'Approved mixed school requester was not made its initial administrator';
  END IF;
END
$$;

-- A technical lycée alone is a valid establishment, with the old UI type
-- derived from the explicitly selected single cycle.
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000015',false);
SELECT public.edukongo_request_school(
  'Lycée Technique Démo','Proviseur','technical',
  ARRAY[]::text[],ARRAY['lycee']::text[],
  '{"technical":{"lycee":{"classes":"Seconde, Première, Terminale","streams":"Électrotechnique, Maintenance","workshops":"Laboratoire technique","practicals":"Stages"}}}'::jsonb
);
DO $$
DECLARE r record;
BEGIN
  SELECT * INTO r FROM public.edukongo_school_requests
  WHERE requester='00000000-0000-0000-0000-000000000015'
    AND name='Lycée Technique Démo';
  IF r.education_sector<>'technical'
     OR r.school_type<>'lycee'
     OR cardinality(r.general_cycles)<>0
     OR r.technical_cycles<>ARRAY['lycee']::text[] THEN
    RAISE EXCEPTION 'Technical lycée-only request is not supported';
  END IF;
END
$$;

-- Reject missing tracks, primary technical cycles, duplicates and incomplete
-- curriculum data at the server boundary.
DO $$
DECLARE rejected boolean;
BEGIN
  rejected:=false;
  BEGIN
    PERFORM public.edukongo_request_school(
      'Mixte Incomplet','Directeur','mixed',
      ARRAY['college']::text[],ARRAY[]::text[],
      '{"general":{"college":{"classes":"6e","subjects":"Français"}}}'::jsonb
    );
  EXCEPTION WHEN OTHERS THEN rejected:=true;
  END;
  IF NOT rejected THEN RAISE EXCEPTION 'Mixed request without technical cycle unexpectedly succeeded'; END IF;

  rejected:=false;
  BEGIN
    PERFORM public.edukongo_request_school(
      'Technique Primaire Invalide','Directeur','technical',
      ARRAY[]::text[],ARRAY['primaire']::text[],
      '{"technical":{"primaire":{"classes":"CP1","streams":"Technique"}}}'::jsonb
    );
  EXCEPTION WHEN OTHERS THEN rejected:=true;
  END;
  IF NOT rejected THEN RAISE EXCEPTION 'Primary technical cycle unexpectedly succeeded'; END IF;

  rejected:=false;
  BEGIN
    PERFORM public.edukongo_request_school(
      'Cycles Dupliqués','Directeur','general',
      ARRAY['college','college']::text[],ARRAY[]::text[],
      '{"general":{"college":{"classes":"6e","subjects":"Français"}}}'::jsonb
    );
  EXCEPTION WHEN OTHERS THEN rejected:=true;
  END;
  IF NOT rejected THEN RAISE EXCEPTION 'Duplicate cycles unexpectedly succeeded'; END IF;

  rejected:=false;
  BEGIN
    PERFORM public.edukongo_request_school(
      'Programme Incomplet','Directeur','general',
      ARRAY['college']::text[],ARRAY[]::text[],
      '{"general":{"college":{"classes":"6e","subjects":""}}}'::jsonb
    );
  EXCEPTION WHEN OTHERS THEN rejected:=true;
  END;
  IF NOT rejected THEN RAISE EXCEPTION 'Missing core subjects unexpectedly succeeded'; END IF;
END
$$;

DO $$
BEGIN
  IF has_function_privilege('anon','public.edukongo_request_school(text,text,text,text[],text[],jsonb)','EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous role must not execute the new registration RPC';
  END IF;
  IF NOT has_function_privilege('authenticated','public.edukongo_request_school(text,text,text,text[],text[],jsonb)','EXECUTE') THEN
    RAISE EXCEPTION 'Authenticated role must execute the new registration RPC';
  END IF;
  IF to_regprocedure('public.edukongo_request_school(text,text,text,text[],text[],jsonb)') IS NULL THEN
    RAISE EXCEPTION 'New sector/cycle registration RPC signature is missing';
  END IF;
END
$$;

SELECT 'School structure, teacher scope and leadership role checks passed' AS result;
