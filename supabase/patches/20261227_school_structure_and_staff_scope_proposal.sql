-- EduKongo structure and teacher assignment proposal.
-- PROPOSAL ONLY: do not apply to production until read/write RPC filtering and UI
-- are implemented and the complete isolated PostgreSQL suite passes.

ALTER TABLE public.edukongo_school_requests
  ADD COLUMN IF NOT EXISTS school_type text NOT NULL DEFAULT 'complexe';
ALTER TABLE public.edukongo_school_requests
  ADD COLUMN IF NOT EXISTS manager_title text NOT NULL DEFAULT 'Directeur';

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.edukongo_school_requests'::regclass
      AND conname='edukongo_school_requests_school_type_check'
  ) THEN
    ALTER TABLE public.edukongo_school_requests
      ADD CONSTRAINT edukongo_school_requests_school_type_check
      CHECK (school_type IN ('primaire','secondaire','college','lycee','complexe'));
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.edukongo_school_requests'::regclass
      AND conname='edukongo_school_requests_manager_title_check'
  ) THEN
    ALTER TABLE public.edukongo_school_requests
      ADD CONSTRAINT edukongo_school_requests_manager_title_check
      CHECK (manager_title IN ('Promoteur','Directeur','Proviseur'));
  END IF;
END
$$;

-- Existing schools remain "complexe" for compatibility; their real cycle can
-- be classified by an administrator later, without hiding existing classes.
UPDATE public.edukongo_schools
SET data = jsonb_set(
  coalesce(data,'{}'::jsonb),
  '{schoolType}',
  to_jsonb(coalesce(data->>'schoolType','complexe')),
  true
)
WHERE data->>'schoolType' IS NULL;

CREATE TABLE IF NOT EXISTS public.edukongo_staff_subjects (
  school_id uuid NOT NULL,
  user_id uuid NOT NULL,
  cls text NOT NULL CHECK (char_length(trim(cls)) BETWEEN 1 AND 80),
  subject text NOT NULL CHECK (char_length(trim(subject)) BETWEEN 1 AND 120),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (school_id,user_id,cls,subject),
  FOREIGN KEY (school_id,user_id)
    REFERENCES public.edukongo_staff(school_id,user_id) ON DELETE CASCADE
);

ALTER TABLE public.edukongo_staff_classes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.edukongo_staff_subjects ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.edukongo_staff_subjects FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.edukongo_staff_classes FROM PUBLIC, anon, authenticated;

-- New overload; the old one-argument function remains available to existing
-- clients and is replaced below with a backward-compatible default.
CREATE OR REPLACE FUNCTION public.edukongo_request_school(
  p_name text,
  p_school_type text,
  p_manager_title text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  uid uuid := auth.uid();
  rid uuid;
  n text := trim(p_name);
  kind text := lower(trim(coalesce(p_school_type,'')));
  title text := trim(coalesce(p_manager_title,''));
BEGIN
  IF uid IS NULL OR NOT EXISTS (
    SELECT 1 FROM auth.users u
    WHERE u.id=uid AND u.email_confirmed_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Compte e-mail confirmé requis' USING errcode='42501';
  END IF;
  IF n IS NULL OR char_length(n) NOT BETWEEN 3 AND 120 THEN
    RAISE EXCEPTION 'Nom invalide';
  END IF;
  IF kind NOT IN ('primaire','secondaire','college','lycee','complexe') THEN
    RAISE EXCEPTION 'Type d’établissement invalide';
  END IF;
  IF title NOT IN ('Promoteur','Directeur','Proviseur') THEN
    RAISE EXCEPTION 'Fonction principale invalide';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.edukongo_schools s
    WHERE lower(trim(s.name))=lower(n)
  ) THEN
    RAISE EXCEPTION 'Une école porte déjà ce nom';
  END IF;

  INSERT INTO public.edukongo_school_requests(name,requester,school_type,manager_title)
  VALUES(n,uid,kind,title)
  ON CONFLICT DO NOTHING
  RETURNING id INTO rid;

  IF rid IS NULL THEN
    SELECT r.id INTO rid
    FROM public.edukongo_school_requests r
    WHERE r.requester=uid
      AND lower(trim(r.name))=lower(n)
      AND r.status='pending'
      AND r.school_type=kind
      AND r.manager_title=title;
  END IF;
  RETURN rid;
END
$function$;

CREATE OR REPLACE FUNCTION public.edukongo_request_school(p_name text,p_school_type text)
RETURNS uuid
LANGUAGE sql
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT public.edukongo_request_school(p_name,p_school_type,'Directeur')
$function$;

CREATE OR REPLACE FUNCTION public.edukongo_request_school(p_name text)
RETURNS uuid
LANGUAGE sql
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT public.edukongo_request_school(p_name,'complexe','Directeur')
$function$;

REVOKE ALL ON FUNCTION public.edukongo_request_school(text,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.edukongo_request_school(text,text,text) TO authenticated;
REVOKE ALL ON FUNCTION public.edukongo_request_school(text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.edukongo_request_school(text,text) TO authenticated;
REVOKE ALL ON FUNCTION public.edukongo_request_school(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.edukongo_request_school(text) TO authenticated;

CREATE OR REPLACE FUNCTION public.edukongo_my_school_requests()
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'id',r.id,
    'name',r.name,
    'status',r.status,
    'school_id',r.school_id,
    'school_type',coalesce(r.school_type,'complexe'),
    'manager_title',coalesce(r.manager_title,'Directeur')
  ) ORDER BY r.created_at DESC),'[]'::jsonb)
  FROM public.edukongo_school_requests r
  WHERE r.requester=(SELECT auth.uid())
$function$;

CREATE OR REPLACE FUNCTION public.edukongo_review_school(
  p_request uuid,
  p_approve boolean
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  r public.edukongo_school_requests%rowtype;
  sid uuid;
BEGIN
  IF NOT public.edukongo_platform_owner_check() THEN
    RAISE EXCEPTION 'Accès propriétaire refusé' USING errcode='42501';
  END IF;
  IF p_approve IS NULL THEN RAISE EXCEPTION 'Décision invalide'; END IF;

  SELECT * INTO r
  FROM public.edukongo_school_requests
  WHERE id=p_request
  FOR UPDATE;
  IF NOT FOUND OR r.status<>'pending' THEN
    RAISE EXCEPTION 'Demande déjà traitée ou introuvable';
  END IF;

  IF p_approve THEN
    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(lower(trim(r.name)),0)
    );
    IF EXISTS (
      SELECT 1 FROM public.edukongo_schools s
      WHERE lower(trim(s.name))=lower(trim(r.name))
    ) THEN
      RAISE EXCEPTION 'Une école porte déjà ce nom';
    END IF;

    INSERT INTO public.edukongo_schools(name,data)
    VALUES(
      r.name,
      jsonb_build_object(
        'school',r.name,
        'schoolType',coalesce(r.school_type,'complexe'),
        'schoolProfile',jsonb_build_object('managerTitle',coalesce(r.manager_title,'Directeur')),
        'students','[]'::jsonb,
        'attendance','{}'::jsonb,
        'grades','[]'::jsonb,
        'payments','[]'::jsonb
      )
    )
    RETURNING id INTO sid;

    INSERT INTO public.edukongo_school_admins(school_id,user_id)
    VALUES(sid,r.requester);
  END IF;

  UPDATE public.edukongo_school_requests
  SET status=CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
      school_id=sid,
      reviewed_at=now()
  WHERE id=r.id;

  PERFORM public.edukongo_platform_owner_audit_write(
    CASE WHEN p_approve THEN 'school_request_approved' ELSE 'school_request_rejected' END,
    'school_request',
    r.id::text,
    jsonb_build_object(
      'school',r.name,
      'school_id',sid,
      'school_type',coalesce(r.school_type,'complexe')
    )
  );
  RETURN sid;
END
$function$;

-- One atomic operation replaces all class/subject assignments for one teacher.
-- No direct table grants are given; the RPC checks school-admin membership.
CREATE OR REPLACE FUNCTION public.edukongo_staff_assignments_set(
  p_school uuid,
  p_email text,
  p_assignments jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  target uuid;
  mail text := lower(trim(coalesce(p_email,'')));
  item jsonb;
  cls text;
  subj text;
  classes text[] := ARRAY[]::text[];
  result jsonb;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.edukongo_school_admins a
    WHERE a.school_id=p_school AND a.user_id=(SELECT auth.uid())
  ) THEN
    RAISE EXCEPTION 'Accès refusé' USING errcode='42501';
  END IF;
  IF p_assignments IS NULL OR jsonb_typeof(p_assignments)<>'array' THEN
    RAISE EXCEPTION 'Les affectations doivent être une liste';
  END IF;

  SELECT u.id INTO target
  FROM auth.users u
  JOIN public.edukongo_staff s ON s.user_id=u.id AND s.school_id=p_school
  WHERE lower(u.email)=mail
    AND u.email_confirmed_at IS NOT NULL
    AND s.staff_role='Enseignant';
  IF target IS NULL THEN
    RAISE EXCEPTION 'Compte enseignant confirmé introuvable';
  END IF;

  FOR item IN SELECT value FROM jsonb_array_elements(p_assignments) LOOP
    IF jsonb_typeof(item)<>'object'
       OR jsonb_typeof(item->'cls')<>'string'
       OR jsonb_typeof(item->'subject')<>'string' THEN
      RAISE EXCEPTION 'Affectation invalide';
    END IF;
    cls := trim(item->>'cls');
    subj := trim(item->>'subject');
    IF char_length(cls) NOT BETWEEN 1 AND 80
       OR char_length(subj) NOT BETWEEN 1 AND 120 THEN
      RAISE EXCEPTION 'Classe ou matière invalide';
    END IF;
    classes := array_append(classes,cls);
  END LOOP;

  DELETE FROM public.edukongo_staff_classes
  WHERE school_id=p_school AND user_id=target;
  DELETE FROM public.edukongo_staff_subjects
  WHERE school_id=p_school AND user_id=target;

  INSERT INTO public.edukongo_staff_classes(school_id,user_id,cls)
  SELECT p_school,target,x
  FROM (SELECT DISTINCT unnest(classes) AS x) q
  ON CONFLICT DO NOTHING;

  INSERT INTO public.edukongo_staff_subjects(school_id,user_id,cls,subject)
  SELECT p_school,target,trim(value->>'cls'),trim(value->>'subject')
  FROM jsonb_array_elements(p_assignments) AS entries(value)
  ON CONFLICT DO NOTHING;

  SELECT coalesce(jsonb_agg(jsonb_build_object('class',c.cls,'subject',s.subject)
    ORDER BY c.cls,s.subject),'[]'::jsonb)
  INTO result
  FROM public.edukongo_staff_subjects s
  JOIN public.edukongo_staff_classes c
    ON c.school_id=s.school_id AND c.user_id=s.user_id AND c.cls=s.cls
  WHERE s.school_id=p_school AND s.user_id=target;

  RETURN result;
END
$function$;

CREATE OR REPLACE FUNCTION public.edukongo_staff_assignments_list(p_school uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE result jsonb;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.edukongo_school_admins a
    WHERE a.school_id=p_school AND a.user_id=(SELECT auth.uid())
  ) THEN
    RAISE EXCEPTION 'Accès refusé' USING errcode='42501';
  END IF;
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'email',u.email,
    'class',s.cls,
    'subject',s.subject
  ) ORDER BY u.email,s.cls,s.subject),'[]'::jsonb)
  INTO result
  FROM public.edukongo_staff_subjects s
  JOIN auth.users u ON u.id=s.user_id
  WHERE s.school_id=p_school;
  RETURN result;
END
$function$;

REVOKE ALL ON FUNCTION public.edukongo_staff_assignments_set(uuid,text,jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.edukongo_staff_assignments_set(uuid,text,jsonb) TO authenticated;
REVOKE ALL ON FUNCTION public.edukongo_staff_assignments_list(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.edukongo_staff_assignments_list(uuid) TO authenticated;

-- Server-side teacher scope. All three dimensions (school, class, subject)
-- are checked against auth.uid(); a UI filter is never treated as security.
CREATE OR REPLACE FUNCTION public.edukongo_staff_has_assignment(
  p_school uuid, p_cls text, p_subject text
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.edukongo_staff_subjects a
    WHERE a.school_id=p_school
      AND a.user_id=(SELECT auth.uid())
      AND a.cls=p_cls
      AND a.subject=p_subject
  )
$function$;

CREATE OR REPLACE FUNCTION public.edukongo_staff_read(p_school uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  r text;
  d jsonb;
  v bigint;
  n text;
  out_data jsonb;
  teacher_classes text[];
  teacher_students jsonb;
  teacher_attendance jsonb;
  teacher_subject_attendance jsonb;
  teacher_grades jsonb;
  teacher_subjects jsonb;
BEGIN
  SELECT CASE
    WHEN a.user_id IS NOT NULL THEN 'Directeur'
    ELSE m.staff_role
  END INTO r
  FROM public.edukongo_schools s
  LEFT JOIN public.edukongo_staff m
    ON m.school_id=s.id AND m.user_id=(SELECT auth.uid())
  LEFT JOIN public.edukongo_school_admins a
    ON a.school_id=s.id AND a.user_id=(SELECT auth.uid())
  WHERE s.id=p_school AND (m.user_id IS NOT NULL OR a.user_id IS NOT NULL);
  IF r IS NULL THEN
    RAISE EXCEPTION 'Accès refusé' USING errcode='42501';
  END IF;
  IF NOT coalesce((public.edukongo_school_access_check(p_school)->>'allowed')::boolean,false) THEN
    RAISE EXCEPTION 'Établissement bloqué : abonnement requis pour accéder à EduKongo.' USING errcode='42501';
  END IF;
  SELECT s.data,s.version,s.name INTO d,v,n
  FROM public.edukongo_schools s WHERE s.id=p_school;
  IF NOT FOUND THEN RAISE EXCEPTION 'École introuvable'; END IF;

  out_data := jsonb_build_object(
    'school',n,'schoolType',coalesce(d->'schoolType','"complexe"'::jsonb),'students','[]'::jsonb,'attendance','{}'::jsonb,
    'subjectAttendance','{}'::jsonb,'grades','[]'::jsonb,'payments','[]'::jsonb
  );

  IF r IN ('Promoteur','Directeur') THEN
    RETURN jsonb_build_object('role',r,'data',d,'version',v);
  ELSIF r IN ('Proviseur','Directeur des études') THEN
    out_data := out_data || jsonb_build_object(
      'students',coalesce(d->'students','[]'::jsonb),
      'attendance',coalesce(d->'attendance','{}'::jsonb),
      'subjectAttendance',coalesce(d->'subjectAttendance','{}'::jsonb),
      'grades',coalesce(d->'grades','[]'::jsonb),
      'subjects',coalesce(d->'subjects','{}'::jsonb),
      'teachers',coalesce(d->'teachers','{}'::jsonb),
      'events',coalesce(d->'events','[]'::jsonb),
      'incidents',coalesce(d->'incidents','[]'::jsonb),
      -- Timetable is the only schoolProfile field exposed to academic leaders.
      'schoolProfile',jsonb_build_object(
        'timetable',coalesce(d#>'{schoolProfile,timetable}','{}'::jsonb)
      )
    );
  ELSIF r='Censeur' THEN
    out_data := out_data || jsonb_build_object(
      'students',coalesce(d->'students','[]'::jsonb),
      'attendance',coalesce(d->'attendance','{}'::jsonb),
      'subjectAttendance',coalesce(d->'subjectAttendance','{}'::jsonb),
      'incidents',coalesce(d->'incidents','[]'::jsonb)
    );
  ELSIF r='Enseignant' THEN
    SELECT coalesce(array_agg(DISTINCT a.cls),'{}'::text[])
    INTO teacher_classes
    FROM public.edukongo_staff_subjects a
    WHERE a.school_id=p_school AND a.user_id=(SELECT auth.uid());

    SELECT coalesce(jsonb_agg(st),'[]'::jsonb)
    INTO teacher_students
    FROM jsonb_array_elements(coalesce(d->'students','[]'::jsonb)) st
    WHERE st->>'cls'=ANY(teacher_classes);

    SELECT coalesce(jsonb_object_agg(day_key,day_data),'{}'::jsonb)
    INTO teacher_attendance
    FROM (
      SELECT a.key AS day_key,
        coalesce((
          SELECT jsonb_object_agg(entry.key,entry.value)
          FROM jsonb_each(a.value) entry
          WHERE EXISTS (
            SELECT 1 FROM jsonb_array_elements(coalesce(d->'students','[]'::jsonb)) st
            WHERE st->>'id'=entry.key AND st->>'cls'=ANY(teacher_classes)
          )
        ),'{}'::jsonb) AS day_data
      FROM jsonb_each(coalesce(d->'attendance','{}'::jsonb)) a
    ) scoped_attendance;

    SELECT coalesce(jsonb_object_agg(scoped.key,scoped.value),'{}'::jsonb)
    INTO teacher_subject_attendance
    FROM (
      SELECT sa.key,
        coalesce((
          SELECT jsonb_object_agg(entry.key,entry.value)
          FROM jsonb_each(sa.value) entry
          WHERE EXISTS (
            SELECT 1 FROM jsonb_array_elements(coalesce(d->'students','[]'::jsonb)) st
            WHERE st->>'id'=entry.key
              AND st->>'cls'=split_part(sa.key,'|',2)
          )
        ),'{}'::jsonb) AS value
      FROM jsonb_each(coalesce(d->'subjectAttendance','{}'::jsonb)) sa
      WHERE public.edukongo_staff_has_assignment(
        p_school,split_part(sa.key,'|',2),split_part(sa.key,'|',3)
      )
    ) scoped;

    SELECT coalesce(jsonb_agg(g),'[]'::jsonb)
    INTO teacher_grades
    FROM jsonb_array_elements(coalesce(d->'grades','[]'::jsonb)) g
    JOIN jsonb_array_elements(coalesce(d->'students','[]'::jsonb)) st
      ON st->>'id'=g->>'sid'
    WHERE public.edukongo_staff_has_assignment(p_school,st->>'cls',g->>'subject');

    SELECT coalesce(jsonb_object_agg(cls,subjects),'{}'::jsonb)
    INTO teacher_subjects
    FROM (
      SELECT a.cls AS cls,
        to_jsonb(array_agg(DISTINCT a.subject ORDER BY a.subject)) AS subjects
      FROM public.edukongo_staff_subjects a
      WHERE a.school_id=p_school AND a.user_id=(SELECT auth.uid())
      GROUP BY a.cls
    ) assigned;

    out_data := out_data || jsonb_build_object(
      'students',teacher_students,
      'attendance',teacher_attendance,
      'subjectAttendance',teacher_subject_attendance,
      'grades',teacher_grades,
      'subjects',teacher_subjects,
      'events',coalesce((
        SELECT jsonb_agg(ev)
        FROM jsonb_array_elements(coalesce(d->'events','[]'::jsonb)) ev
        WHERE public.edukongo_staff_has_assignment(p_school,ev->>'cls',ev->>'subject')
      ),'[]'::jsonb)
    );
  ELSIF r IN ('Surveillant','Secrétaire') THEN
    out_data := out_data || jsonb_build_object(
      'students',coalesce(d->'students','[]'::jsonb),
      'attendance',coalesce(d->'attendance','{}'::jsonb),
      'subjectAttendance',coalesce(d->'subjectAttendance','{}'::jsonb),
      'incidents',CASE WHEN r='Surveillant' THEN coalesce(d->'incidents','[]'::jsonb) ELSE '[]'::jsonb END
    );
    IF r='Secrétaire' THEN
      out_data := out_data || jsonb_build_object(
        'grades',coalesce(d->'grades','[]'::jsonb),
        'subjects',coalesce(d->'subjects','{}'::jsonb),
        'teachers',coalesce(d->'teachers','{}'::jsonb)
      );
    END IF;
  ELSIF r='Caissier' THEN
    out_data := out_data || jsonb_build_object(
      'students',coalesce(d->'students','[]'::jsonb),
      'payments',coalesce(d->'payments','[]'::jsonb)
    );
  END IF;
  RETURN jsonb_build_object('role',r,'data',out_data,'version',v);
END
$function$;

CREATE OR REPLACE FUNCTION public.edukongo_staff_write(
  p_school uuid, p_version bigint, p_patch jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  r text;
  allowed text[];
  k text;
  val jsonb;
  affected integer;
  row_item jsonb;
  student_class text;
  assignment_class text;
  assignment_subject text;
  student_id text;
  current_data jsonb;
  write_patch jsonb;
  preserved_rows jsonb;
  new_rows jsonb;
  day_key text;
  day_value jsonb;
  preserved_day jsonb;
  merged_attendance jsonb;
  merged_subject_attendance jsonb;
BEGIN
  SELECT CASE
    WHEN a.user_id IS NOT NULL THEN 'Directeur'
    ELSE m.staff_role
  END INTO r
  FROM public.edukongo_schools s
  LEFT JOIN public.edukongo_staff m
    ON m.school_id=s.id AND m.user_id=(SELECT auth.uid())
  LEFT JOIN public.edukongo_school_admins a
    ON a.school_id=s.id AND a.user_id=(SELECT auth.uid())
  WHERE s.id=p_school AND (m.user_id IS NOT NULL OR a.user_id IS NOT NULL);
  IF r IS NULL THEN RAISE EXCEPTION 'Accès refusé' USING errcode='42501'; END IF;
  IF NOT coalesce((public.edukongo_school_access_check(p_school)->>'allowed')::boolean,false) THEN
    RAISE EXCEPTION 'Établissement bloqué : abonnement requis pour enregistrer les données.' USING errcode='42501';
  END IF;
  SELECT s.data INTO current_data
  FROM public.edukongo_schools s
  WHERE s.id=p_school AND s.version=p_version;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Conflit de version. Relancez la synchronisation.' USING errcode='40001';
  END IF;
  write_patch := p_patch;
  allowed := CASE r
    WHEN 'Promoteur' THEN ARRAY['school','schoolProfile','students','attendance','subjectAttendance','grades','payments','subjects','teachers','incidents','events','parentMessages']
    WHEN 'Directeur' THEN ARRAY['school','schoolProfile','students','attendance','subjectAttendance','grades','payments','subjects','teachers','incidents','events','parentMessages']
    WHEN 'Proviseur' THEN ARRAY['students','attendance','subjectAttendance','grades','subjects','teachers','incidents','events','schoolProfile']
    WHEN 'Directeur des études' THEN ARRAY['students','attendance','subjectAttendance','grades','subjects','teachers','incidents','events','schoolProfile']
    WHEN 'Censeur' THEN ARRAY['attendance','subjectAttendance','incidents']
    WHEN 'Enseignant' THEN ARRAY['grades','attendance','subjectAttendance','events']
    WHEN 'Surveillant' THEN ARRAY['attendance','subjectAttendance','incidents']
    WHEN 'Secrétaire' THEN ARRAY['students']
    WHEN 'Caissier' THEN ARRAY['payments']
    ELSE ARRAY[]::text[] END;
  IF p_patch IS NULL OR jsonb_typeof(p_patch)<>'object' THEN
    RAISE EXCEPTION 'Données invalides';
  END IF;

  FOR k,val IN SELECT key,value FROM jsonb_each(p_patch) LOOP
    IF NOT (k=ANY(allowed)) THEN
      RAISE EXCEPTION 'Champ interdit' USING errcode='42501';
    END IF;
    IF jsonb_typeof(val)<>(CASE WHEN k='school' THEN 'string' WHEN k IN ('grades','students','payments','events','incidents','parentMessages') THEN 'array' ELSE 'object' END) THEN
      RAISE EXCEPTION 'Format de champ invalide';
    END IF;

    IF k='schoolProfile' AND r IN ('Proviseur','Directeur des études') THEN
      -- These roles may edit only the timetable. Never replace the complete
      -- schoolProfile JSON object or expose fees, identity, calendar, or policy.
      IF (SELECT count(*) FROM jsonb_object_keys(val))<>1
         OR NOT (val ? 'timetable')
         OR jsonb_typeof(val->'timetable')<>'object' THEN
        RAISE EXCEPTION 'Seul l’emploi du temps peut être modifié' USING errcode='42501';
      END IF;
      IF EXISTS (
        SELECT 1
        FROM jsonb_each(val->'timetable') item
        WHERE char_length(trim(item.key)) NOT BETWEEN 1 AND 80
           OR jsonb_typeof(item.value)<>'array'
           OR EXISTS (
             SELECT 1 FROM jsonb_array_elements(item.value) entry
             WHERE jsonb_typeof(entry)<>'object'
           )
      ) THEN
        RAISE EXCEPTION 'Emploi du temps invalide';
      END IF;
      write_patch := jsonb_set(
        write_patch,'{schoolProfile}',
        coalesce(current_data->'schoolProfile','{}'::jsonb)
          || jsonb_build_object('timetable',val->'timetable'),
        true
      );
    END IF;

    IF r='Enseignant' AND k='grades' THEN
      FOR row_item IN SELECT value FROM jsonb_array_elements(val) LOOP
        student_id := row_item->>'sid';
        SELECT st->>'cls' INTO student_class
        FROM public.edukongo_schools s,
             jsonb_array_elements(coalesce(s.data->'students','[]'::jsonb)) st
        WHERE s.id=p_school AND st->>'id'=student_id;
        IF student_class IS NULL OR NOT public.edukongo_staff_has_assignment(
          p_school,student_class,row_item->>'subject'
        ) THEN
          RAISE EXCEPTION 'Note hors classe ou matière attribuée' USING errcode='42501';
        END IF;
      END LOOP;
    ELSIF r='Enseignant' AND k='attendance' THEN
      FOR row_item IN SELECT value FROM jsonb_each(val) LOOP
        FOR student_id IN SELECT key FROM jsonb_each(row_item) LOOP
          SELECT st->>'cls' INTO student_class
          FROM public.edukongo_schools s,
               jsonb_array_elements(coalesce(s.data->'students','[]'::jsonb)) st
          WHERE s.id=p_school AND st->>'id'=student_id;
          IF student_class IS NULL OR NOT EXISTS (
            SELECT 1 FROM public.edukongo_staff_classes c
            WHERE c.school_id=p_school AND c.user_id=(SELECT auth.uid()) AND c.cls=student_class
          ) THEN
            RAISE EXCEPTION 'Présence hors classe attribuée' USING errcode='42501';
          END IF;
        END LOOP;
      END LOOP;
    ELSIF r='Enseignant' AND k='events' THEN
      FOR row_item IN SELECT value FROM jsonb_array_elements(val) LOOP
        IF NOT public.edukongo_staff_has_assignment(
          p_school,row_item->>'cls',row_item->>'subject'
        ) THEN
          RAISE EXCEPTION 'Événement hors classe ou matière attribuée' USING errcode='42501';
        END IF;
      END LOOP;
    ELSIF r='Enseignant' AND k='subjectAttendance' THEN
      FOR assignment_class IN SELECT key FROM jsonb_each(val) LOOP
        IF NOT public.edukongo_staff_has_assignment(
          p_school,split_part(assignment_class,'|',2),split_part(assignment_class,'|',3)
        ) THEN
          RAISE EXCEPTION 'Présence de matière non attribuée' USING errcode='42501';
        END IF;
        FOR student_id IN SELECT key FROM jsonb_each(val->assignment_class) LOOP
          SELECT st->>'cls' INTO student_class
          FROM public.edukongo_schools s,
               jsonb_array_elements(coalesce(s.data->'students','[]'::jsonb)) st
          WHERE s.id=p_school AND st->>'id'=student_id;
          IF student_class IS DISTINCT FROM split_part(assignment_class,'|',2) THEN
            RAISE EXCEPTION 'Élève hors classe de présence' USING errcode='42501';
          END IF;
        END LOOP;
      END LOOP;
    END IF;
  END LOOP;

  -- A teacher receives only a partial view of these collections. Merge that
  -- view into the existing JSON instead of replacing school-wide data with the
  -- teacher's filtered subset (which would erase other classes' records).
  IF r='Enseignant' THEN
    IF p_patch ? 'grades' THEN
      SELECT coalesce(jsonb_agg(g),'[]'::jsonb) INTO preserved_rows
      FROM jsonb_array_elements(coalesce(current_data->'grades','[]'::jsonb)) g
      WHERE NOT EXISTS (
        SELECT 1
        FROM jsonb_array_elements(coalesce(current_data->'students','[]'::jsonb)) st
        WHERE st->>'id'=g->>'sid'
          AND public.edukongo_staff_has_assignment(p_school,st->>'cls',g->>'subject')
      );
      write_patch := jsonb_set(write_patch,'{grades}',preserved_rows || (p_patch->'grades'),true);
    END IF;

    IF p_patch ? 'attendance' THEN
      merged_attendance := coalesce(current_data->'attendance','{}'::jsonb);
      FOR day_key,day_value IN SELECT key,value FROM jsonb_each(p_patch->'attendance') LOOP
        SELECT coalesce(jsonb_object_agg(old_entry.key,old_entry.value),'{}'::jsonb)
        INTO preserved_day
        FROM jsonb_each(coalesce(current_data->'attendance'->day_key,'{}'::jsonb)) old_entry
        WHERE NOT EXISTS (
          SELECT 1
          FROM jsonb_array_elements(coalesce(current_data->'students','[]'::jsonb)) st
          JOIN public.edukongo_staff_classes c
            ON c.school_id=p_school AND c.user_id=(SELECT auth.uid())
           AND c.cls=st->>'cls'
          WHERE st->>'id'=old_entry.key
        );
        merged_attendance := jsonb_set(
          merged_attendance,ARRAY[day_key],preserved_day || day_value,true
        );
      END LOOP;
      write_patch := jsonb_set(write_patch,'{attendance}',merged_attendance,true);
    END IF;

    IF p_patch ? 'subjectAttendance' THEN
      merged_subject_attendance := coalesce(current_data->'subjectAttendance','{}'::jsonb);
      FOR day_key,day_value IN SELECT key,value FROM jsonb_each(p_patch->'subjectAttendance') LOOP
        SELECT coalesce(jsonb_object_agg(old_entry.key,old_entry.value),'{}'::jsonb)
        INTO preserved_day
        FROM jsonb_each(coalesce(current_data->'subjectAttendance'->day_key,'{}'::jsonb)) old_entry
        WHERE NOT EXISTS (
          SELECT 1
          FROM jsonb_array_elements(coalesce(current_data->'students','[]'::jsonb)) st
          WHERE st->>'id'=old_entry.key
            AND st->>'cls'=split_part(day_key,'|',2)
        );
        merged_subject_attendance := jsonb_set(
          merged_subject_attendance,ARRAY[day_key],preserved_day || day_value,true
        );
      END LOOP;
      write_patch := jsonb_set(
        write_patch,'{subjectAttendance}',merged_subject_attendance,true
      );
    END IF;

    IF p_patch ? 'events' THEN
      -- The client sends only newly created events for teachers, not a full
      -- event snapshot. Keep every existing event and append only unseen IDs.
      SELECT coalesce(jsonb_agg(ev),'[]'::jsonb) INTO preserved_rows
      FROM jsonb_array_elements(coalesce(current_data->'events','[]'::jsonb)) ev;
      SELECT coalesce(jsonb_agg(new_event),'[]'::jsonb) INTO new_rows
      FROM jsonb_array_elements(p_patch->'events') new_event
      WHERE NOT EXISTS (
        SELECT 1
        FROM jsonb_array_elements(coalesce(current_data->'events','[]'::jsonb)) existing
        WHERE existing->>'id'=new_event->>'id'
      );
      write_patch := jsonb_set(write_patch,'{events}',preserved_rows || new_rows,true);
    END IF;
  END IF;

  UPDATE public.edukongo_schools s
  SET data=s.data || write_patch, version=s.version+1
  WHERE s.id=p_school AND s.version=p_version;
  GET DIAGNOSTICS affected = ROW_COUNT;
  IF affected<>1 THEN
    RAISE EXCEPTION 'Conflit de version. Relancez la synchronisation.' USING errcode='40001';
  END IF;
  RETURN public.edukongo_staff_read(p_school);
END
$function$;

REVOKE ALL ON FUNCTION public.edukongo_staff_has_assignment(uuid,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.edukongo_staff_has_assignment(uuid,text,text) TO authenticated;
REVOKE ALL ON FUNCTION public.edukongo_staff_read(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.edukongo_staff_read(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.edukongo_staff_write(uuid,bigint,jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.edukongo_staff_write(uuid,bigint,jsonb) TO authenticated;

COMMENT ON TABLE public.edukongo_staff_subjects IS
  'Affectations de matières par enseignant et classe. Proposition: la lecture/écriture des données pédagogiques doit être filtrée par ces affectations avant activation.';

-- Delegated school leadership. Platform owner remains the only authority
-- that approves the initial school request; school leadership is scoped to
-- one school and cannot grant platform-owner privileges.
ALTER TABLE public.edukongo_staff
  DROP CONSTRAINT IF EXISTS edukongo_staff_staff_role_check;
ALTER TABLE public.edukongo_staff
  ADD CONSTRAINT edukongo_staff_staff_role_check CHECK (
    staff_role IN (
      'Enseignant','Surveillant','Secrétaire','Caissier',
      'Promoteur','Directeur','Proviseur','Directeur des études','Censeur'
    )
  );

CREATE OR REPLACE FUNCTION public.edukongo_school_can_manage_staff(p_school uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.edukongo_school_admins a
    WHERE a.school_id=p_school AND a.user_id=(SELECT auth.uid())
  ) OR EXISTS (
    SELECT 1 FROM public.edukongo_staff m
    WHERE m.school_id=p_school AND m.user_id=(SELECT auth.uid())
      AND m.staff_role IN ('Promoteur','Directeur','Proviseur')
  )
$function$;

CREATE OR REPLACE FUNCTION public.edukongo_staff_list(p_school uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE result jsonb;
BEGIN
  IF NOT public.edukongo_school_can_manage_staff(p_school) THEN
    RAISE EXCEPTION 'Accès refusé' USING errcode='42501';
  END IF;
  SELECT coalesce(jsonb_agg(jsonb_build_object('email',u.email,'role',m.staff_role)
    ORDER BY m.staff_role,u.email),'[]'::jsonb)
  INTO result
  FROM public.edukongo_staff m
  JOIN auth.users u ON u.id=m.user_id
  WHERE m.school_id=p_school;
  RETURN result;
END
$function$;

CREATE OR REPLACE FUNCTION public.edukongo_staff_manage(
  p_school uuid,p_email text,p_role text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE target uuid; actor_role text; actor_is_admin boolean;
BEGIN
  SELECT m.staff_role INTO actor_role
  FROM public.edukongo_staff m
  WHERE m.school_id=p_school AND m.user_id=(SELECT auth.uid());
  SELECT EXISTS (
    SELECT 1 FROM public.edukongo_school_admins a
    WHERE a.school_id=p_school AND a.user_id=(SELECT auth.uid())
  ) INTO actor_is_admin;

  IF NOT actor_is_admin AND coalesce(actor_role,'') NOT IN ('Promoteur','Directeur','Proviseur') THEN
    RAISE EXCEPTION 'Accès refusé' USING errcode='42501';
  END IF;
  IF p_role IS NOT NULL AND p_role NOT IN (
    'Enseignant','Surveillant','Secrétaire','Caissier',
    'Promoteur','Directeur','Proviseur','Directeur des études','Censeur'
  ) THEN RAISE EXCEPTION 'Rôle invalide'; END IF;
  IF NOT actor_is_admin AND p_role IN ('Promoteur','Directeur') THEN
    RAISE EXCEPTION 'Seul l’administrateur initial peut attribuer ces fonctions' USING errcode='42501';
  END IF;

  SELECT u.id INTO target FROM auth.users u
  WHERE lower(u.email)=lower(trim(p_email)) AND u.email_confirmed_at IS NOT NULL;
  IF target IS NULL THEN RAISE EXCEPTION 'Compte confirmé introuvable'; END IF;
  IF target=(SELECT auth.uid()) THEN
    RAISE EXCEPTION 'Vous ne pouvez pas modifier ou supprimer votre propre rôle' USING errcode='42501';
  END IF;
  IF NOT actor_is_admin AND EXISTS (
    SELECT 1 FROM public.edukongo_staff current_target
    WHERE current_target.school_id=p_school AND current_target.user_id=target
      AND current_target.staff_role IN ('Promoteur','Directeur')
  ) THEN
    RAISE EXCEPTION 'Seul l’administrateur initial peut modifier un promoteur ou un directeur' USING errcode='42501';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.edukongo_school_admins a
    WHERE a.school_id=p_school AND a.user_id=target
  ) THEN RAISE EXCEPTION 'Ce compte est administrateur initial de l’école'; END IF;

  IF p_role IS NULL THEN
    DELETE FROM public.edukongo_staff WHERE school_id=p_school AND user_id=target;
    DELETE FROM public.edukongo_staff_subjects WHERE school_id=p_school AND user_id=target;
    DELETE FROM public.edukongo_staff_classes WHERE school_id=p_school AND user_id=target;
    DELETE FROM public.edukongo_platform_devices WHERE school_id=p_school AND user_id=target;
  ELSE
    INSERT INTO public.edukongo_staff(school_id,user_id,staff_role)
    VALUES(p_school,target,p_role)
    ON CONFLICT (school_id,user_id) DO UPDATE SET staff_role=excluded.staff_role;
    IF p_role<>'Enseignant' THEN
      DELETE FROM public.edukongo_staff_subjects WHERE school_id=p_school AND user_id=target;
      DELETE FROM public.edukongo_staff_classes WHERE school_id=p_school AND user_id=target;
    END IF;
  END IF;
  RETURN true;
END
$function$;

CREATE OR REPLACE FUNCTION public.edukongo_staff_assignments_set(
  p_school uuid,p_email text,p_assignments jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  target uuid;
  mail text := lower(trim(coalesce(p_email,'')));
  item jsonb;
  cls text;
  subj text;
  classes text[] := ARRAY[]::text[];
  result jsonb;
  school_data jsonb;
  school_type text;
  class_is_valid boolean;
  subject_is_valid boolean;
BEGIN
  IF NOT public.edukongo_school_can_manage_staff(p_school) THEN
    RAISE EXCEPTION 'Accès refusé' USING errcode='42501';
  END IF;
  IF p_assignments IS NULL OR jsonb_typeof(p_assignments)<>'array' THEN
    RAISE EXCEPTION 'Les affectations doivent être une liste';
  END IF;
  SELECT data,coalesce(data->>'schoolType','complexe')
  INTO school_data,school_type
  FROM public.edukongo_schools WHERE id=p_school;
  IF NOT FOUND THEN RAISE EXCEPTION 'École introuvable'; END IF;
  SELECT u.id INTO target
  FROM auth.users u
  JOIN public.edukongo_staff s ON s.user_id=u.id AND s.school_id=p_school
  WHERE lower(u.email)=mail AND u.email_confirmed_at IS NOT NULL
    AND s.staff_role='Enseignant';
  IF target IS NULL THEN RAISE EXCEPTION 'Compte enseignant confirmé introuvable'; END IF;

  FOR item IN SELECT value FROM jsonb_array_elements(p_assignments) LOOP
    IF jsonb_typeof(item)<>'object'
       OR jsonb_typeof(item->'cls')<>'string'
       OR jsonb_typeof(item->'subject')<>'string' THEN
      RAISE EXCEPTION 'Affectation invalide';
    END IF;
    cls:=trim(item->>'cls'); subj:=trim(item->>'subject');
    IF char_length(cls) NOT BETWEEN 1 AND 80 OR char_length(subj) NOT BETWEEN 1 AND 120 THEN
      RAISE EXCEPTION 'Classe ou matière invalide';
    END IF;

    class_is_valid :=
      coalesce((school_data->'subjects' ? cls),false)
      OR EXISTS (
        SELECT 1 FROM jsonb_array_elements(coalesce(school_data->'students','[]'::jsonb)) st
        WHERE st->>'cls'=cls
      )
      OR CASE school_type
        WHEN 'primaire' THEN cls=ANY(ARRAY['CP1','CP2','CE1','CE2','CM1','CM2']::text[])
        WHEN 'college' THEN cls=ANY(ARRAY['6e','5e','4e','3e']::text[])
        WHEN 'lycee' THEN cls=ANY(ARRAY['2nde','1re','Terminale']::text[])
        WHEN 'secondaire' THEN cls=ANY(ARRAY['6e','5e','4e','3e','2nde','1re','Terminale']::text[])
        ELSE cls=ANY(ARRAY['CP1','CP2','CE1','CE2','CM1','CM2','6e','5e','4e','3e','2nde','1re','Terminale']::text[])
      END;
    IF NOT class_is_valid THEN RAISE EXCEPTION 'Classe inconnue pour cet établissement'; END IF;

    IF jsonb_typeof(school_data->'subjects'->cls)='array' THEN
      subject_is_valid := (school_data->'subjects'->cls) ? subj;
    ELSIF cls=ANY(ARRAY['CP1','CP2','CE1','CE2','CM1','CM2']::text[]) THEN
      subject_is_valid := subj=ANY(ARRAY['Français','Mathématiques','Éveil scientifique','Histoire-Géographie','Éducation civique et morale','EPS','Éducation artistique']::text[]);
    ELSIF cls=ANY(ARRAY['6e','5e','4e','3e']::text[]) THEN
      subject_is_valid := subj=ANY(ARRAY['Français','Mathématiques','Anglais','Histoire-Géographie','SVT','Sciences physiques','Éducation civique','EPS']::text[]);
    ELSE
      subject_is_valid := subj=ANY(ARRAY['Français','Mathématiques','Anglais','Histoire-Géographie','SVT','Sciences physiques','EPS','Philosophie']::text[]);
    END IF;
    IF NOT subject_is_valid THEN RAISE EXCEPTION 'Matière non autorisée dans cette classe'; END IF;

    classes:=array_append(classes,cls);
  END LOOP;

  DELETE FROM public.edukongo_staff_classes WHERE school_id=p_school AND user_id=target;
  DELETE FROM public.edukongo_staff_subjects WHERE school_id=p_school AND user_id=target;

  INSERT INTO public.edukongo_staff_classes(school_id,user_id,cls)
  SELECT p_school,target,x FROM (SELECT DISTINCT unnest(classes) x) q
  ON CONFLICT DO NOTHING;
  INSERT INTO public.edukongo_staff_subjects(school_id,user_id,cls,subject)
  SELECT p_school,target,trim(value->>'cls'),trim(value->>'subject')
  FROM jsonb_array_elements(p_assignments) AS entries(value)
  ON CONFLICT DO NOTHING;

  SELECT coalesce(jsonb_agg(jsonb_build_object('class',a.cls,'subject',a.subject)
    ORDER BY a.cls,a.subject),'[]'::jsonb)
  INTO result
  FROM public.edukongo_staff_subjects a
  WHERE a.school_id=p_school AND a.user_id=target;
  RETURN result;
END
$function$;

CREATE OR REPLACE FUNCTION public.edukongo_staff_assignments_list(p_school uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE result jsonb;
BEGIN
  IF NOT public.edukongo_school_can_manage_staff(p_school) THEN
    RAISE EXCEPTION 'Accès refusé' USING errcode='42501';
  END IF;
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'email',u.email,'class',a.cls,'subject',a.subject
  ) ORDER BY u.email,a.cls,a.subject),'[]'::jsonb)
  INTO result
  FROM public.edukongo_staff_subjects a
  JOIN auth.users u ON u.id=a.user_id
  WHERE a.school_id=p_school;
  RETURN result;
END
$function$;

REVOKE ALL ON FUNCTION public.edukongo_school_can_manage_staff(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.edukongo_school_can_manage_staff(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.edukongo_staff_list(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.edukongo_staff_list(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.edukongo_staff_manage(uuid,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.edukongo_staff_manage(uuid,text,text) TO authenticated;
REVOKE ALL ON FUNCTION public.edukongo_staff_assignments_set(uuid,text,jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.edukongo_staff_assignments_set(uuid,text,jsonb) TO authenticated;
REVOKE ALL ON FUNCTION public.edukongo_staff_assignments_list(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.edukongo_staff_assignments_list(uuid) TO authenticated;



CREATE OR REPLACE FUNCTION public.edukongo_staff_pending(p_school uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE result jsonb;
BEGIN
  IF NOT public.edukongo_school_can_manage_staff(p_school) THEN
    RAISE EXCEPTION 'Accès refusé' USING errcode='42501';
  END IF;
  SELECT coalesce(jsonb_agg(jsonb_build_object('email',u.email)),'[]'::jsonb)
  INTO result
  FROM auth.users u
  JOIN public.edukongo_schools s ON s.id=p_school
    AND lower(trim(u.raw_user_meta_data->>'join_school'))=lower(trim(s.name))
  WHERE u.email_confirmed_at IS NOT NULL
    AND NOT EXISTS(SELECT 1 FROM public.edukongo_staff m WHERE m.school_id=p_school AND m.user_id=u.id)
    AND NOT EXISTS(SELECT 1 FROM public.edukongo_school_admins a WHERE a.school_id=p_school AND a.user_id=u.id)
    AND NOT EXISTS(SELECT 1 FROM public.edukongo_staff_rejections r WHERE r.school_id=p_school AND r.user_id=u.id);
  RETURN result;
END
$function$;

CREATE OR REPLACE FUNCTION public.edukongo_staff_reject(p_school uuid,p_email text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NOT public.edukongo_school_can_manage_staff(p_school) THEN
    RAISE EXCEPTION 'Accès refusé' USING errcode='42501';
  END IF;
  INSERT INTO public.edukongo_staff_rejections(school_id,user_id)
  SELECT p_school,u.id FROM auth.users u
  WHERE lower(u.email)=lower(trim(p_email))
  ON CONFLICT DO NOTHING;
  RETURN true;
END
$function$;

CREATE OR REPLACE FUNCTION public.edukongo_school_devices_list(p_school uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE result jsonb;
BEGIN
  IF NOT public.edukongo_school_can_manage_staff(p_school) THEN
    RAISE EXCEPTION 'Accès refusé' USING errcode='42501';
  END IF;
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'email',u.email,
    'device_label',d.device_label,
    'user_role',d.user_role,
    'network_state',d.network_state,
    'last_seen',d.last_seen,
    'last_sync',d.last_sync
  ) ORDER BY d.last_seen DESC),'[]'::jsonb)
  INTO result
  FROM public.edukongo_platform_devices d
  JOIN auth.users u ON u.id=d.user_id
  WHERE d.school_id=p_school
    AND d.user_role='Personnel'
    AND EXISTS(SELECT 1 FROM public.edukongo_staff m WHERE m.school_id=p_school AND m.user_id=d.user_id);
  RETURN result;
END
$function$;

REVOKE ALL ON FUNCTION public.edukongo_staff_pending(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.edukongo_staff_pending(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.edukongo_staff_reject(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.edukongo_staff_reject(uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.edukongo_school_devices_list(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.edukongo_school_devices_list(uuid) TO authenticated;


CREATE OR REPLACE FUNCTION public.edukongo_my_staff()
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'id',s.id,
    'name',s.name,
    'role',CASE WHEN a.user_id IS NOT NULL THEN 'Directeur' ELSE m.staff_role END,
    'title',CASE WHEN a.user_id IS NOT NULL THEN coalesce(s.data#>>'{schoolProfile,managerTitle}','Directeur') ELSE m.staff_role END
  ) ORDER BY s.name),'[]'::jsonb)
  FROM public.edukongo_schools s
  LEFT JOIN public.edukongo_staff m
    ON m.school_id=s.id AND m.user_id=(SELECT auth.uid())
  LEFT JOIN public.edukongo_school_admins a
    ON a.school_id=s.id AND a.user_id=(SELECT auth.uid())
  WHERE m.user_id IS NOT NULL OR a.user_id IS NOT NULL
$function$;

REVOKE ALL ON FUNCTION public.edukongo_my_staff() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.edukongo_my_staff() TO authenticated;

