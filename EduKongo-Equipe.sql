-- EduKongo : accès du personnel par école et par rôle.
-- Exécuter après EduKongo-Supabase.sql dans le SQL Editor.
begin;
create table if not exists public.edukongo_staff (
  school_id uuid not null references public.edukongo_schools(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  staff_role text not null check (staff_role in ('Enseignant','Surveillant','Secrétaire','Caissier')),
  primary key (school_id,user_id)
);
alter table public.edukongo_staff enable row level security;
revoke all on public.edukongo_staff from public, anon, authenticated;

create or replace function public.edukongo_my_staff()
returns jsonb language sql security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'name',s.name,'role',m.staff_role)), '[]'::jsonb)
  from public.edukongo_staff m join public.edukongo_schools s on s.id=m.school_id
  where m.user_id=(select auth.uid())
$$;

create or replace function public.edukongo_staff_read(p_school uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare r text; d jsonb; v bigint; n text; out_data jsonb;
begin
  select m.staff_role into r from public.edukongo_staff m
    where m.school_id=p_school and m.user_id=(select auth.uid());
  if r is null then raise exception 'Accès refusé' using errcode='42501'; end if;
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

create or replace function public.edukongo_staff_list(p_school uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare result jsonb;
begin
  if not exists(select 1 from public.edukongo_school_admins a where a.school_id=p_school and a.user_id=(select auth.uid())) then
    raise exception 'Accès refusé' using errcode='42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('email',u.email,'role',m.staff_role)), '[]'::jsonb)
    into result from public.edukongo_staff m join auth.users u on u.id=m.user_id where m.school_id=p_school;
  return result;
end $$;

create or replace function public.edukongo_staff_manage(p_school uuid,p_email text,p_role text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare target uuid;
begin
  if not exists(select 1 from public.edukongo_school_admins a where a.school_id=p_school and a.user_id=(select auth.uid())) then
    raise exception 'Accès refusé' using errcode='42501';
  end if;
  if p_role is not null and p_role not in ('Enseignant','Surveillant','Secrétaire','Caissier') then
    raise exception 'Rôle invalide';
  end if;
  select u.id into target from auth.users u where lower(u.email)=lower(trim(p_email)) and u.email_confirmed_at is not null;
  if target is null then raise exception 'Compte confirmé introuvable'; end if;
  if exists(select 1 from public.edukongo_school_admins a where a.school_id=p_school and a.user_id=target) then
    raise exception 'Ce compte est administrateur de l’école';
  end if;
  if p_role is null then
    delete from public.edukongo_staff where school_id=p_school and user_id=target;
  else
    insert into public.edukongo_staff(school_id,user_id,staff_role) values(p_school,target,p_role)
      on conflict (school_id,user_id) do update set staff_role=excluded.staff_role;
  end if;
  return true;
end $$;

revoke all on function public.edukongo_my_staff() from public, anon;
revoke all on function public.edukongo_staff_read(uuid) from public, anon;
revoke all on function public.edukongo_staff_write(uuid,bigint,jsonb) from public, anon;
revoke all on function public.edukongo_staff_list(uuid) from public, anon;
revoke all on function public.edukongo_staff_manage(uuid,text,text) from public, anon;
grant execute on function public.edukongo_my_staff() to authenticated;
grant execute on function public.edukongo_staff_read(uuid) to authenticated;
grant execute on function public.edukongo_staff_write(uuid,bigint,jsonb) to authenticated;
grant execute on function public.edukongo_staff_list(uuid) to authenticated;
grant execute on function public.edukongo_staff_manage(uuid,text,text) to authenticated;
commit;
-- Les comptes du personnel doivent exister et avoir une adresse confirmée dans Supabase Auth.
-- Le directeur autorise ensuite leur adresse depuis EduKongo > Restrictions > Personnel en ligne.
-- Chaque appel vérifie l’école et le rôle sur le serveur.
-- Les appareils hors ligne conservent leur dernière copie locale jusqu’à son effacement.
