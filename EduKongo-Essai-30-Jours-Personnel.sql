-- EduKongo : compléter le contrôle d'abonnement pour le personnel.
-- À exécuter dans Supabase SQL Editor après EduKongo-Essai-30-Jours.sql.
begin;

create or replace function public.edukongo_school_access_check(p_school_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_start timestamptz; v_exp timestamptz; v_paid timestamptz;
  v_director boolean; v_staff boolean; v_student boolean;
begin
  if auth.uid() is null then raise exception 'Connexion requise' using errcode='42501'; end if;

  if coalesce(public.edukongo_platform_owner_check(),false)
     or exists(select 1 from public.edukongo_platform_admins p where p.user_id=(select auth.uid())) then
    return jsonb_build_object('allowed',true,'bypass',true,'reason','platform_admin');
  end if;

  select trial_started_at,trial_expires_at into v_start,v_exp
    from public.edukongo_schools where id=p_school_id;
  if not found then raise exception 'Établissement introuvable'; end if;

  select exists(select 1 from public.edukongo_school_admins a
    where a.school_id=p_school_id and a.user_id=(select auth.uid())) into v_director;
  select exists(select 1 from public.edukongo_staff m
    where m.school_id=p_school_id and m.user_id=(select auth.uid())) into v_staff;
  select exists(select 1 from public.edukongo_student_accounts s
    where s.school_id=p_school_id and s.user_id=(select auth.uid()) and s.enabled=true) into v_student;

  if not (v_director or v_staff or v_student) then
    raise exception 'Accès refusé à cet établissement' using errcode='42501';
  end if;
  if v_director and v_start is null then
    raise exception 'L’essai doit être initialisé par le directeur connecté' using errcode='42501';
  end if;

  select expires_at into v_paid from public.edukongo_school_subscriptions
    where school_id=p_school_id and status='active';

  if v_paid is not null and v_paid>now() then
    return jsonb_build_object('allowed',true,'bypass',false,'reason','subscription',
      'trial_started_at',v_start,'trial_expires_at',v_exp,'subscription_expires_at',v_paid);
  end if;
  if v_exp is not null and v_exp>now() then
    return jsonb_build_object('allowed',true,'bypass',false,'reason','trial',
      'trial_started_at',v_start,'trial_expires_at',v_exp);
  end if;
  return jsonb_build_object('allowed',false,'bypass',false,
    'reason',case when v_start is null then 'trial_not_started' else 'trial_expired' end,
    'trial_started_at',v_start,'trial_expires_at',v_exp,
    'message','La période gratuite est terminée. Réglez l’abonnement pour rétablir les accès.');
end $$;

create or replace function public.edukongo_staff_read(p_school uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare r text; d jsonb; v bigint; n text; out_data jsonb;
begin
  select m.staff_role into r from public.edukongo_staff m
    where m.school_id=p_school and m.user_id=(select auth.uid());
  if r is null then raise exception 'Accès refusé' using errcode='42501'; end if;

  if not coalesce((public.edukongo_school_access_check(p_school)->>'allowed')::boolean,false) then
    raise exception 'Établissement bloqué : abonnement requis pour accéder à EduKongo.' using errcode='42501';
  end if;

  select s.data,s.version,s.name into d,v,n from public.edukongo_schools s where s.id=p_school;
  if not found then raise exception 'École introuvable'; end if;
  out_data := jsonb_build_object('school',n,'students',coalesce(d->'students','[]'::jsonb),
    'attendance','{}'::jsonb,'grades','[]'::jsonb,'payments','[]'::jsonb);
  if r in ('Enseignant','Surveillant','Secrétaire') then
    out_data := out_data || jsonb_build_object('attendance',coalesce(d->'attendance','{}'::jsonb),
      'subjectAttendance',coalesce(d->'subjectAttendance','{}'::jsonb));
  end if;
  if r in ('Enseignant','Secrétaire') then
    out_data := out_data || jsonb_build_object('grades',coalesce(d->'grades','[]'::jsonb),
      'subjects',coalesce(d->'subjects','{}'::jsonb),'teachers',coalesce(d->'teachers','{}'::jsonb));
  end if;
  if r='Caissier' then
    out_data := out_data || jsonb_build_object('payments',coalesce(d->'payments','[]'::jsonb));
  end if;
  return jsonb_build_object('role',r,'data',out_data,'version',v);
end $$;

create or replace function public.edukongo_staff_write(p_school uuid,p_version bigint,p_patch jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare r text; allowed text[]; k text; val jsonb; expected text; affected integer;
begin
  select m.staff_role into r from public.edukongo_staff m
    where m.school_id=p_school and m.user_id=(select auth.uid());
  if r is null then raise exception 'Accès refusé' using errcode='42501'; end if;

  if not coalesce((public.edukongo_school_access_check(p_school)->>'allowed')::boolean,false) then
    raise exception 'Établissement bloqué : abonnement requis pour enregistrer les données.' using errcode='42501';
  end if;

  allowed := case r
    when 'Enseignant' then array['grades','attendance','subjectAttendance','subjects']
    when 'Surveillant' then array['attendance','subjectAttendance']
    when 'Secrétaire' then array['students']
    when 'Caissier' then array['payments']
    else array[]::text[] end;
  if p_patch is null or jsonb_typeof(p_patch)<>'object' then raise exception 'Données invalides'; end if;
  for k,val in select key,value from jsonb_each(p_patch) loop
    if not (k=any(allowed)) then raise exception 'Champ interdit' using errcode='42501'; end if;
    expected := case when k in ('grades','students','payments') then 'array' else 'object' end;
    if jsonb_typeof(val)<>expected then raise exception 'Format de champ invalide'; end if;
  end loop;
  update public.edukongo_schools s set data=s.data || p_patch,version=s.version+1
    where s.id=p_school and s.version=p_version;
  get diagnostics affected = row_count;
  if affected<>1 then raise exception 'Conflit de version. Relancez la synchronisation.' using errcode='40001'; end if;
  return public.edukongo_staff_read(p_school);
end $$;

grant execute on function public.edukongo_school_access_check(uuid) to authenticated;
grant execute on function public.edukongo_staff_read(uuid) to authenticated;
grant execute on function public.edukongo_staff_write(uuid,bigint,jsonb) to authenticated;
commit;
