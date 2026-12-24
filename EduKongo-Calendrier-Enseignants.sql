-- EduKongo : calendrier partagé et soumission des sujets par les enseignants.
-- À exécuter après EduKongo-Admin-Discipline.sql dans Supabase SQL Editor.
-- Les enseignants ne peuvent qu’ajouter leurs propres sujets en attente.
-- Seul le directeur, via son espace d’administration, peut les valider.

begin;

create or replace function public.edukongo_staff_read(p_school uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare r text; d jsonb; v bigint; n text; out_data jsonb; visible_events jsonb;
begin
  select m.staff_role into r from public.edukongo_staff m
    where m.school_id=p_school and m.user_id=(select auth.uid());
  if r is null then raise exception 'Accès refusé' using errcode='42501'; end if;

  select s.data,s.version,s.name into d,v,n
    from public.edukongo_schools s where s.id=p_school;
  if not found then raise exception 'École introuvable'; end if;

  select coalesce(jsonb_agg(e.value order by e.value->>'date',e.value->>'id'),'[]'::jsonb)
    into visible_events
    from jsonb_array_elements(
      case when jsonb_typeof(d->'events')='array' then d->'events' else '[]'::jsonb end
    ) as e(value)
    where e.value->>'status'='Validé'
      or (r='Enseignant'
        and lower(coalesce(e.value->>'submittedBy',''))=
            lower(coalesce((select auth.jwt()->>'email'),'')));

  out_data := jsonb_build_object('school',n,
    'schoolProfile',coalesce(d->'schoolProfile','{}'::jsonb),
    'students',coalesce(d->'students','[]'::jsonb),
    'attendance','{}'::jsonb,'grades','[]'::jsonb,'payments','[]'::jsonb,
    'events',visible_events);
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
  if r='Surveillant' then
    out_data := out_data || jsonb_build_object('incidents',coalesce(d->'incidents','[]'::jsonb));
  end if;
  return jsonb_build_object('role',r,'data',out_data,'version',v);
end $$;

create or replace function public.edukongo_staff_write(p_school uuid,p_version bigint,p_patch jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  r text; allowed text[]; k text; item jsonb; expected text; affected integer;
  patch jsonb := p_patch; school_data jsonb; old_events jsonb;
begin
  select m.staff_role into r from public.edukongo_staff m
    where m.school_id=p_school and m.user_id=(select auth.uid());
  if r is null then raise exception 'Accès refusé' using errcode='42501'; end if;

  allowed := case r
    when 'Enseignant' then array['grades','attendance','subjectAttendance','subjects','events']
    when 'Surveillant' then array['attendance','subjectAttendance','incidents']
    when 'Secrétaire' then array['students']
    when 'Caissier' then array['payments']
    else array[]::text[] end;
  if patch is null or jsonb_typeof(patch)<>'object' then raise exception 'Données invalides'; end if;
  for k,item in select key,value from jsonb_each(patch) loop
    if not (k=any(allowed)) then raise exception 'Champ interdit' using errcode='42501'; end if;
    expected := case when k in ('grades','students','payments','incidents','events') then 'array' else 'object' end;
    if jsonb_typeof(item)<>expected then raise exception 'Format de champ invalide'; end if;
  end loop;

  if r='Enseignant' and patch ? 'events' then
    select s.data into school_data from public.edukongo_schools s
      where s.id=p_school and s.version=p_version for update;
    if not found then raise exception 'Conflit de version. Relancez la synchronisation.' using errcode='40001'; end if;
    old_events := case when jsonb_typeof(school_data->'events')='array'
      then school_data->'events' else '[]'::jsonb end;
    for item in select value from jsonb_array_elements(patch->'events') loop
      if jsonb_typeof(item) is distinct from 'object'
        or coalesce(length(item->>'id'),0)<5
        or coalesce(item->>'id','') !~ '^[a-z0-9]+$'
        or coalesce(length(trim(item->>'title')),0)=0
        or length(item->>'title')>120
        or coalesce(length(trim(item->>'subject')),0)=0
        or length(item->>'subject')>80
        or coalesce(length(trim(item->>'cls')),0)=0
        or coalesce(item->>'type','') not in ('Devoir','Composition','Examen','Autre')
        or coalesce(item->>'date','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
        or coalesce(item->>'status','')<>'À valider'
        or lower(coalesce(item->>'submittedBy',''))<>
           lower(coalesce((select auth.jwt()->>'email'),''))
        or coalesce(length(item->>'description'),0)>1800
        or item - array['id','title','cls','subject','type','date','description','submittedBy','status','createdAt'] <> '{}'::jsonb then
        raise exception 'Sujet invalide ou non autorisé' using errcode='42501';
      end if;
      if exists(select 1 from jsonb_array_elements(old_events) as e(value)
          where e.value->>'id'=item->>'id') then
        raise exception 'Ce sujet existe déjà' using errcode='23505';
      end if;
      old_events := old_events || jsonb_build_array(item);
    end loop;
    patch := jsonb_set(patch,'{events}',old_events,true);
  end if;

  update public.edukongo_schools s set data=s.data || patch,version=s.version+1
    where s.id=p_school and s.version=p_version;
  get diagnostics affected = row_count;
  if affected<>1 then raise exception 'Conflit de version. Relancez la synchronisation.' using errcode='40001'; end if;
  return public.edukongo_staff_read(p_school);
end $$;

revoke all on function public.edukongo_staff_read(uuid) from public,anon;
revoke all on function public.edukongo_staff_write(uuid,bigint,jsonb) from public,anon;
grant execute on function public.edukongo_staff_read(uuid) to authenticated;
grant execute on function public.edukongo_staff_write(uuid,bigint,jsonb) to authenticated;

commit;
