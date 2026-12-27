-- EduKongo : suivi des appareils du personnel et révocation centralisée par le directeur.
-- À exécuter sur les installations qui n'ont pas encore reçu cette migration.
create or replace function public.edukongo_school_devices_list(p_school uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $function$
declare result jsonb;
begin
  if auth.uid() is null or not exists(
    select 1 from public.edukongo_school_admins a
    where a.school_id=p_school and a.user_id=auth.uid()
  ) then
    raise exception 'Accès directeur refusé' using errcode='42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'email',u.email,'device_label',d.device_label,'user_role',d.user_role,
    'network_state',d.network_state,'last_seen',d.last_seen,'last_sync',d.last_sync
  ) order by d.last_seen desc),'[]'::jsonb)
  into result
  from public.edukongo_platform_devices d
  join auth.users u on u.id=d.user_id
  where d.school_id=p_school and d.user_role='Personnel'
    and exists(select 1 from public.edukongo_staff m where m.school_id=p_school and m.user_id=d.user_id);
  return result;
end $function$;

create or replace function public.edukongo_staff_manage(p_school uuid,p_email text,p_role text)
returns boolean language plpgsql security definer set search_path = '' as $function$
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
    delete from public.edukongo_platform_devices where school_id=p_school and user_id=target;
  else
    insert into public.edukongo_staff(school_id,user_id,staff_role) values(p_school,target,p_role)
    on conflict (school_id,user_id) do update set staff_role=excluded.staff_role;
  end if;
  return true;
end $function$;

revoke all on function public.edukongo_school_devices_list(uuid) from public,anon;
grant execute on function public.edukongo_school_devices_list(uuid) to authenticated;
