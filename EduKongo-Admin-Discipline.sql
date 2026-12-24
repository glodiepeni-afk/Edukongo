-- EduKongo : dossiers d’incident et administration des droits d’école.
-- Exécuter après EduKongo-Equipe.sql et EduKongo-Inscriptions.sql.

begin;

create or replace function public.edukongo_platform_overview()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare result jsonb;
begin
  if not exists(
    select 1 from public.edukongo_platform_admins a
    where a.user_id=(select auth.uid())
  ) then
    raise exception 'Accès refusé' using errcode='42501';
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id',s.id,
      'name',s.name,
      'students',case when jsonb_typeof(s.data->'students')='array'
        then jsonb_array_length(s.data->'students') else 0 end,
      'admins',coalesce((
        select jsonb_agg(u.email order by lower(u.email))
        from public.edukongo_school_admins a
        join auth.users u on u.id=a.user_id
        where a.school_id=s.id
      ),'[]'::jsonb)
    ) order by lower(s.name)
  ),'[]'::jsonb)
  into result
  from public.edukongo_schools s;
  return jsonb_build_object('schools',result);
end $$;

create or replace function public.edukongo_platform_add_school_admin(p_school uuid,p_email text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare target uuid;
begin
  if not exists(
    select 1 from public.edukongo_platform_admins a
    where a.user_id=(select auth.uid())
  ) then
    raise exception 'Accès refusé' using errcode='42501';
  end if;
  if p_school is null or not exists(select 1 from public.edukongo_schools s where s.id=p_school) then
    raise exception 'École introuvable';
  end if;
  select u.id into target
    from auth.users u
    where lower(u.email)=lower(trim(p_email))
      and u.email_confirmed_at is not null;
  if target is null then raise exception 'Compte confirmé introuvable'; end if;
  insert into public.edukongo_school_admins(school_id,user_id)
    values(p_school,target) on conflict (school_id,user_id) do nothing;
  return true;
end $$;

create or replace function public.edukongo_platform_remove_school_admin(p_school uuid,p_email text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare target uuid; owners integer;
begin
  if not exists(
    select 1 from public.edukongo_platform_admins a
    where a.user_id=(select auth.uid())
  ) then
    raise exception 'Accès refusé' using errcode='42501';
  end if;
  if p_school is null or not exists(select 1 from public.edukongo_schools s where s.id=p_school) then
    raise exception 'École introuvable';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_school::text,1));
  select a.user_id into target
    from public.edukongo_school_admins a join auth.users u on u.id=a.user_id
    where a.school_id=p_school and lower(u.email)=lower(trim(p_email));
  if target is null then raise exception 'Administrateur introuvable'; end if;
  select count(*) into owners from public.edukongo_school_admins a where a.school_id=p_school;
  if owners<=1 then raise exception 'Ajoutez un autre administrateur avant de retirer le dernier accès'; end if;
  delete from public.edukongo_school_admins where school_id=p_school and user_id=target;
  return true;
end $$;

create or replace function public.edukongo_staff_read(p_school uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare r text; d jsonb; v bigint; n text; out_data jsonb;
begin
  select m.staff_role into r from public.edukongo_staff m
    where m.school_id=p_school and m.user_id=(select auth.uid());
  if r is null then raise exception 'Accès refusé' using errcode='42501'; end if;
  select s.data,s.version,s.name into d,v,n from public.edukongo_schools s where s.id=p_school;
  if not found then raise exception 'École introuvable'; end if;
  out_data := jsonb_build_object('school',n,
    'schoolProfile',coalesce(d->'schoolProfile','{}'::jsonb),
    'students',coalesce(d->'students','[]'::jsonb),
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
  if r='Surveillant' then
    out_data := out_data || jsonb_build_object('incidents',coalesce(d->'incidents','[]'::jsonb));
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
  allowed := case r
    when 'Enseignant' then array['grades','attendance','subjectAttendance','subjects']
    when 'Surveillant' then array['attendance','subjectAttendance','incidents']
    when 'Secrétaire' then array['students']
    when 'Caissier' then array['payments']
    else array[]::text[] end;
  if p_patch is null or jsonb_typeof(p_patch)<>'object' then raise exception 'Données invalides'; end if;
  for k,val in select key,value from jsonb_each(p_patch) loop
    if not (k=any(allowed)) then raise exception 'Champ interdit' using errcode='42501'; end if;
    expected := case when k in ('grades','students','payments','incidents') then 'array' else 'object' end;
    if jsonb_typeof(val)<>expected then raise exception 'Format de champ invalide'; end if;
  end loop;
  update public.edukongo_schools s set data=s.data || p_patch,version=s.version+1
    where s.id=p_school and s.version=p_version;
  get diagnostics affected = row_count;
  if affected<>1 then raise exception 'Conflit de version. Relancez la synchronisation.' using errcode='40001'; end if;
  return public.edukongo_staff_read(p_school);
end $$;

revoke all on function public.edukongo_platform_overview() from public,anon;
revoke all on function public.edukongo_platform_add_school_admin(uuid,text) from public,anon;
revoke all on function public.edukongo_platform_remove_school_admin(uuid,text) from public,anon;
grant execute on function public.edukongo_platform_overview() to authenticated;
grant execute on function public.edukongo_platform_add_school_admin(uuid,text) to authenticated;
grant execute on function public.edukongo_platform_remove_school_admin(uuid,text) to authenticated;
revoke all on function public.edukongo_staff_read(uuid) from public,anon;
revoke all on function public.edukongo_staff_write(uuid,bigint,jsonb) from public,anon;
grant execute on function public.edukongo_staff_read(uuid) to authenticated;
grant execute on function public.edukongo_staff_write(uuid,bigint,jsonb) to authenticated;

commit;
