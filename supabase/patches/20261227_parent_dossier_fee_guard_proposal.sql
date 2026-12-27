-- EduKongo: fail-closed annual-fee guard for the parent dossier.
-- REVIEW ONLY: do not apply automatically to production.
-- Mirrors the legacy parent bulletin rule: missing or negative annual fees
-- must never unlock grades. A zero balance is accepted only for a valid fee.
CREATE OR REPLACE FUNCTION public.edukongo_parent_dossier(
  p_school_id uuid,
  p_student_id text,
  p_term text DEFAULT NULL::text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  d jsonb;
  p jsonb;
  fee numeric;
  paid numeric;
  due numeric;
  marks jsonb;
  avg numeric;
  msgs jsonb;
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.edukongo_parent_student_links l
    JOIN public.edukongo_parent_accounts a
      ON a.user_id = l.parent_user_id AND a.enabled
    WHERE l.school_id = p_school_id
      AND l.student_id = p_student_id
      AND l.parent_user_id = (SELECT auth.uid())
      AND l.enabled
  ) THEN
    RAISE EXCEPTION 'Accès refusé' USING errcode = '42501';
  END IF;

  IF NOT COALESCE(
    (public.edukongo_school_access_check(p_school_id)->>'allowed')::boolean,
    false
  ) THEN
    RAISE EXCEPTION 'Établissement bloqué : abonnement requis pour accéder au portail parent.'
      USING errcode = '42501';
  END IF;

  SELECT s.data INTO d
  FROM public.edukongo_schools s
  WHERE s.id = p_school_id
  FOR UPDATE;

  SELECT e INTO p
  FROM jsonb_array_elements(COALESCE(d->'students', '[]'::jsonb)) e
  WHERE e->>'id' = p_student_id
  LIMIT 1;

  IF p IS NULL THEN
    RAISE EXCEPTION 'Dossier élève introuvable';
  END IF;

  fee := NULLIF(d->'schoolProfile'->'fees'->>(p->>'cls'), '')::numeric;

  -- Count only non-negative tuition payments. A malformed numeric amount
  -- still fails closed rather than silently changing the student's balance.
  SELECT COALESCE(SUM(
    CASE
      WHEN LOWER(TRANSLATE(
        COALESCE(x->>'motif', ''),
        'éèêëàâäîïôöùûüçÉÈÊËÀÂÄÎÏÔÖÙÛÜÇ',
        'eeeeaaaiioouuucEEEEAAAIIOOUUUC'
      )) LIKE '%scolarite%'
      THEN GREATEST(COALESCE(NULLIF(x->>'amount', '')::numeric, 0), 0)
      ELSE 0
    END
  ), 0) INTO paid
  FROM jsonb_array_elements(COALESCE(d->'payments', '[]'::jsonb)) x
  WHERE x->>'sid' = p_student_id;

  due := CASE WHEN fee IS NULL THEN NULL ELSE GREATEST(fee - paid, 0) END;

  -- Fail closed: unknown or invalid fee data can never grant access to grades.
  -- For a valid fee (including a legitimate zero fee), require no balance due.
  IF fee IS NULL OR fee < 0 THEN
    marks := NULL;
    avg := NULL;
  ELSIF due = 0 THEN
    SELECT
      COALESCE(JSONB_AGG(g ORDER BY g->>'subject'), '[]'::jsonb),
      SUM(NULLIF(g->>'note', '')::numeric * COALESCE(NULLIF(g->>'coef', '')::numeric, 1))
        / NULLIF(SUM(COALESCE(NULLIF(g->>'coef', '')::numeric, 1))
          FILTER (WHERE NULLIF(g->>'note', '') IS NOT NULL), 0)
    INTO marks, avg
    FROM jsonb_array_elements(COALESCE(d->'grades', '[]'::jsonb)) g
    WHERE g->>'sid' = p_student_id
      AND (p_term IS NULL OR p_term = '' OR g->>'term' = p_term);
  ELSE
    marks := NULL;
    avg := NULL;
  END IF;

  SELECT COALESCE(JSONB_AGG(m ORDER BY COALESCE(m->>'createdAt', m->>'date') DESC), '[]'::jsonb)
  INTO msgs
  FROM jsonb_array_elements(COALESCE(d->'parentMessages', '[]'::jsonb)) m
  WHERE m->>'sid' = p_student_id;

  IF EXISTS (
    SELECT 1 FROM jsonb_array_elements(msgs) m
    WHERE NULLIF(m->>'readAt', '') IS NULL
  ) THEN
    UPDATE public.edukongo_schools
    SET version = version + 1,
        data = jsonb_set(data, '{parentMessages}',
          (SELECT jsonb_agg(
            CASE
              WHEN m->>'sid' = p_student_id AND NULLIF(m->>'readAt', '') IS NULL
              THEN m || jsonb_build_object('readAt', now()::text)
              ELSE m
            END
          )
          FROM jsonb_array_elements(data->'parentMessages') m))
    WHERE id = p_school_id;
  END IF;

  RETURN jsonb_build_object(
    'school', d->>'school',
    'school_year', EXTRACT(YEAR FROM now())::int,
    'student', p - 'potential',
    'grades', marks,
    'average', avg,
    'payment', jsonb_build_object('annual_fee', fee, 'paid', paid, 'remaining', due),
    'payments', (
      SELECT COALESCE(JSONB_AGG(JSONB_BUILD_OBJECT(
        'no', x->>'no', 'date', x->>'date', 'amount', x->>'amount', 'motif', x->>'motif'
      )), '[]'::jsonb)
      FROM jsonb_array_elements(COALESCE(d->'payments', '[]'::jsonb)) x
      WHERE x->>'sid' = p_student_id
    ),
    'absence_dates', (
      SELECT COALESCE(JSONB_AGG(x.key ORDER BY x.key DESC), '[]'::jsonb)
      FROM jsonb_each(COALESCE(d->'attendance', '{}'::jsonb)) x
      WHERE x.value->>p_student_id = 'false'
    ),
    'incidents', (
      SELECT COALESCE(JSONB_AGG(x - 'sid' - 'id'), '[]'::jsonb)
      FROM jsonb_array_elements(COALESCE(d->'incidents', '[]'::jsonb)) x
      WHERE x->>'sid' = p_student_id
    ),
    'timetable', COALESCE(d->'schoolProfile'->'timetable'->(p->>'cls'), '[]'::jsonb),
    'messages', msgs
  );
END
$function$;
