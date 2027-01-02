-- EduKongo : séparation des droits du Directeur des études.
-- À exécuter après EduKongo-Equipe.sql et EduKongo-Affectations-Enseignants.sql.
-- Migration additive : aucun compte, élève, résultat ou paiement n'est supprimé.
begin;

alter table public.edukongo_staff
  drop constraint if exists edukongo_staff_staff_role_check;
alter table public.edukongo_staff
  add constraint edukongo_staff_staff_role_check
  check (staff_role in ('Enseignant','Surveillant','Secrétaire','Caissier','Directeur des études'));

create or replace function public.edukongo_staff_manage(p_school uuid,p_email text,p_role text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare target uuid;
begin
  if not exists(select 1 from public.edukongo_school_admins a
    where a.school_id=p_school and a.user_id=(select auth.uid())) then
    raise exception 'Accès refusé' using errcode='42501';
  end if;
  if p_role is not null and p_role not in ('Enseignant','Surveillant','Secrétaire','Caissier','Directeur des études') then
    raise exception 'Rôle invalide';
  end if;
  select u.id into target from auth.users u
    where lower(u.email)=lower(trim(p_email)) and u.email_confirmed_at is not null;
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

-- Le directeur des études reçoit une vue pédagogique restreinte, jamais les paiements.
create or replace function public.edukongo_director_studies_read(p_school uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare d jsonb; result jsonb;
begin
  if not exists(select 1 from public.edukongo_staff m
    where m.school_id=p_school and m.user_id=(select auth.uid())
      and m.staff_role='Directeur des études') then
    raise exception 'Accès refusé' using errcode='42501';
  end if;
  select s.data into d from public.edukongo_schools s where s.id=p_school;
  if not found then raise exception 'École introuvable'; end if;
  select jsonb_build_object(
    'students',coalesce((select jsonb_agg(jsonb_build_object(
      'id',st->'id','name',st->'name','cls',st->'cls',
      'potential',st->'potential','remark',st->'remark'
    )) from jsonb_array_elements(coalesce(d->'students','[]'::jsonb)) st),'[]'::jsonb),
    'grades',coalesce(d->'grades','[]'::jsonb),
    'subjects',coalesce(d->'subjects','{}'::jsonb),
    'teachers',coalesce(d->'teachers','{}'::jsonb),
    'events',coalesce(d->'events','[]'::jsonb),
    'schoolProfile',jsonb_build_object(
      'closures',coalesce(d#>'{schoolProfile,closures}','{}'::jsonb),
      'timetable',coalesce(d#>'{schoolProfile,timetable}','{}'::jsonb)
    )
  ) into result;
  return result;
end $$;

revoke all on function public.edukongo_director_studies_read(uuid) from public, anon;
grant execute on function public.edukongo_director_studies_read(uuid) to authenticated;
commit;
