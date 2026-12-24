-- EduKongo : inscription et validation des écoles en ligne.
-- Exécuter après EduKongo-Supabase.sql et EduKongo-Equipe.sql.
begin;
create table if not exists public.edukongo_platform_admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);
create table if not exists public.edukongo_school_requests (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(trim(name)) between 3 and 120),
  requester uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  school_id uuid references public.edukongo_schools(id),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz
);
create unique index if not exists edukongo_one_pending_request
  on public.edukongo_school_requests(requester,lower(trim(name))) where status='pending';
alter table public.edukongo_platform_admins enable row level security;
alter table public.edukongo_school_requests enable row level security;
revoke all on public.edukongo_platform_admins,public.edukongo_school_requests from public,anon,authenticated;

create or replace function public.edukongo_request_school(p_name text)
returns uuid language plpgsql security definer set search_path='' as $$
declare uid uuid := auth.uid(); rid uuid; n text := trim(p_name);
begin
  if uid is null or not exists(select 1 from auth.users u where u.id=uid and u.email_confirmed_at is not null) then
    raise exception 'Compte e-mail confirmé requis' using errcode='42501';
  end if;
  if n is null or char_length(n) not between 3 and 120 then raise exception 'Nom invalide'; end if;
  if exists(select 1 from public.edukongo_schools s where lower(trim(s.name))=lower(n)) then
    raise exception 'Une école porte déjà ce nom';
  end if;
  insert into public.edukongo_school_requests(name,requester) values(n,uid)
    on conflict do nothing returning id into rid;
  if rid is null then
    select r.id into rid from public.edukongo_school_requests r
      where r.requester=uid and lower(trim(r.name))=lower(n) and r.status='pending';
  end if;
  return rid;
end $$;

create or replace function public.edukongo_my_school_requests()
returns jsonb language sql security definer set search_path='' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'name',r.name,'status',r.status,'school_id',r.school_id)
    order by r.created_at desc),'[]'::jsonb)
  from public.edukongo_school_requests r where r.requester=(select auth.uid())
$$;

create or replace function public.edukongo_school_requests_list()
returns jsonb language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
  if not exists(select 1 from public.edukongo_platform_admins a where a.user_id=(select auth.uid())) then
    raise exception 'Accès refusé' using errcode='42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'name',r.name,'status',r.status,
    'email',u.email,'created_at',r.created_at) order by r.created_at desc),'[]'::jsonb)
    into result from public.edukongo_school_requests r join auth.users u on u.id=r.requester;
  return result;
end $$;

create or replace function public.edukongo_review_school(p_request uuid,p_approve boolean)
returns uuid language plpgsql security definer set search_path='' as $$
declare r public.edukongo_school_requests%rowtype; sid uuid;
begin
  if not exists(select 1 from public.edukongo_platform_admins a where a.user_id=(select auth.uid())) then
    raise exception 'Accès refusé' using errcode='42501';
  end if;
  if p_approve is null then raise exception 'Décision invalide'; end if;
  select * into r from public.edukongo_school_requests where id=p_request for update;
  if not found or r.status<>'pending' then raise exception 'Demande déjà traitée ou introuvable'; end if;
  if p_approve then
    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(lower(trim(r.name)),0));
    if exists(select 1 from public.edukongo_schools s where lower(trim(s.name))=lower(trim(r.name))) then
      raise exception 'Une école porte déjà ce nom';
    end if;
    insert into public.edukongo_schools(name,data)
      values(r.name,jsonb_build_object('school',r.name,'students','[]'::jsonb,'attendance','{}'::jsonb,
        'grades','[]'::jsonb,'payments','[]'::jsonb,'incidents','[]'::jsonb,'schoolProfile','{}'::jsonb)) returning id into sid;
    insert into public.edukongo_school_admins(school_id,user_id) values(sid,r.requester);
  end if;
  update public.edukongo_school_requests set status=case when p_approve then 'approved' else 'rejected' end,
    school_id=sid,reviewed_at=now() where id=r.id;
  return sid;
end $$;

revoke all on function public.edukongo_request_school(text) from public,anon;
revoke all on function public.edukongo_my_school_requests() from public,anon;
revoke all on function public.edukongo_school_requests_list() from public,anon;
revoke all on function public.edukongo_review_school(uuid,boolean) from public,anon;
grant execute on function public.edukongo_request_school(text) to authenticated;
grant execute on function public.edukongo_my_school_requests() to authenticated;
grant execute on function public.edukongo_school_requests_list() to authenticated;
grant execute on function public.edukongo_review_school(uuid,boolean) to authenticated;
commit;

-- Initialisation unique de l’administrateur EduKongo.
-- Créer et confirmer son compte dans Authentication > Users.
-- Dans SQL Editor, remplacer l’adresse ci-dessous puis exécuter :
-- insert into public.edukongo_platform_admins(user_id)
-- select id from auth.users where lower(email)=lower('ADMIN_EMAIL') and email_confirmed_at is not null
-- on conflict do nothing;
-- Vérifier qu’une ligne existe dans edukongo_platform_admins.
