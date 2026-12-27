-- EduKongo: fail-closed guard for the legacy student-account toggle RPC.
-- REVIEW ONLY: do not apply automatically to production.
-- The current signature has no school_id parameter. If a director belongs to
-- multiple schools, selecting an arbitrary membership with LIMIT 1 can target
-- the wrong school when student identifiers overlap. Until callers migrate to
-- an explicit p_school_id signature, refuse ambiguous multi-school requests.
-- CREATE OR REPLACE preserves the existing function signature and ACL.
CREATE OR REPLACE FUNCTION public.edukongo_student_account_toggle(
  p_student_id text,
  p_enabled boolean
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  sid uuid;
  membership_count integer;
BEGIN
  SELECT count(*)
    INTO membership_count
  FROM public.edukongo_school_admins a
  WHERE a.user_id = (SELECT auth.uid());

  IF membership_count = 0 THEN
    RAISE EXCEPTION 'Réservé au directeur' USING errcode = '42501';
  END IF;

  IF membership_count > 1 THEN
    RAISE EXCEPTION 'Sélection explicite de l’établissement requise pour ce compte'
      USING errcode = '22023';
  END IF;

  SELECT a.school_id INTO sid
  FROM public.edukongo_school_admins a
  WHERE a.user_id = (SELECT auth.uid());

  UPDATE public.edukongo_student_accounts
  SET enabled = p_enabled
  WHERE school_id = sid
    AND student_id = p_student_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Compte élève introuvable';
  END IF;

  RETURN true;
END;
$function$;
