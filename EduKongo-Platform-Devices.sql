-- EduKongo : suivi des appareils et des synchronisations (migration propriétaire).
-- À exécuter après EduKongo-Platform-Owner.sql.
begin;
create table if not exists public.edukongo_platform_devices (
  id bigint generated always as identity primary key,
  school_id uuid not null references public.edukongo_schools(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  device_id text not null check (char_length(device_id) between 12 and 80),
  device_label text not null default 'Appareil',
  user_role text not null check (user_role in ('Directeur','Personnel')),
  network_state text not null default 'online' check (network_state in ('online','offline')),
  last_seen timestamptz not null default now(),
  last_sync timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique(school_id,user_id,device_id)
);
create index if not exists edukongo_platform_devices_seen_idx
  on public.edukongo_platform_devices(last_seen desc);
alter table public.edukongo_platform_devices enable row level security;
revoke all on public.edukongo_platform_devices from public,anon,authenticated;

create or replace function public.edukongo_platform_device_ping(
  p_school uuid,p_device_id text,p_device_label text,p_network text default 'online'
)
returns boolean language plpgsql security definer set search_path='' as $$
declare uid uuid := (select auth.uid()); r text;
begin
  if uid is null then raise exception 'Connexion requise' using errcode='42501'; end if;
  if exists(select 1 from public.edukongo_school_admins a where a.school_id=p_school and a.user_id=uid) then
    r:='Directeur';
  elsif exists(select 1 from public.edukongo_staff m where m.school_id=p_school and m.user_id=uid) then
    r:='Personnel';
  else
    raise exception 'Accès à cette école refusé' using errcode='42501';
  end if;
  if p_device_id is null or char_length(p_device_id) not between 12 and 80 then raise exception 'Identifiant appareil invalide'; end if;
  insert into public.edukongo_platform_devices(
    school_id,user_id,device_id,device_label,user_role,network_state,last_seen,last_sync
  ) values (
    p_school,uid,p_device_id,left(coalesce(nullif(trim(p_device_label),''),'Appareil'),120),
    r,case when p_network='offline' then 'offline' else 'online' end,now(),now()
  )
  on conflict(school_id,user_id,device_id) do update set
    device_label=excluded.device_label,user_role=excluded.user_role,
    network_state=excluded.network_state,last_seen=now(),last_sync=now();
  return true;
end $$;

create or replace function public.edukongo_platform_owner_devices_list()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
  if not public.edukongo_platform_owner_check() then
    raise exception 'Accès propriétaire refusé' using errcode='42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'school_id',d.school_id,'school_name',s.name,'email',u.email,
    'device_id',d.device_id,'device_label',d.device_label,'role',d.user_role,
    'network_state',d.network_state,'last_seen',d.last_seen,'last_sync',d.last_sync
  ) order by d.last_seen desc),'[]'::jsonb)
  into result
  from public.edukongo_platform_devices d
  join public.edukongo_schools s on s.id=d.school_id
  join auth.users u on u.id=d.user_id;
  return result;
end $$;

revoke all on function public.edukongo_platform_device_ping(uuid,text,text,text) from public,anon;
revoke all on function public.edukongo_platform_owner_devices_list() from public,anon;
grant execute on function public.edukongo_platform_device_ping(uuid,text,text,text) to authenticated;
grant execute on function public.edukongo_platform_owner_devices_list() to authenticated;
commit;
