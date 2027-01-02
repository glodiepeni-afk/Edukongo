-- EduKongo : console propriétaire, gestion centralisée et sécurité.
-- À exécuter dans Supabase SQL Editor APRÈS :
-- EduKongo-Supabase.sql, EduKongo-Inscriptions.sql et EduKongo-Portail-Eleves.sql.
-- Le propriétaire est autorisé par son identifiant utilisateur confirmé, sans e-mail codé en dur.
begin;

create table if not exists public.edukongo_platform_owners (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.edukongo_platform_school_controls (
  school_id uuid primary key references public.edukongo_schools(id) on delete cascade,
  status text not null default 'active' check (status in ('active','suspended')),
  note text not null default '',
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id) on delete set null
);

create table if not exists public.edukongo_platform_announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 2 and 160),
  body text not null check (char_length(trim(body)) between 1 and 5000),
  audience text not null default 'all' check (audience in ('all','directors','students')),
  published boolean not null default false,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.edukongo_platform_plans (
  id text primary key check (id ~ '^[a-z0-9_-]{2,40}$'),
  name text not null check (char_length(trim(name)) between 2 and 100),
  price numeric(12,2) not null default 0 check (price >= 0),
  currency text not null default 'XAF' check (currency in ('XAF','EUR','USD')),
  billing_period text not null check (billing_period in ('monthly','quarterly','yearly','one_time')),
  max_students integer not null default 0 check (max_students >= 0),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.edukongo_platform_audit (
  id bigint generated always as identity primary key,
  actor_id uuid references auth.users(id) on delete set null,
  actor_email text,
  action text not null,
  target_type text,
  target_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists edukongo_platform_audit_created_idx
  on public.edukongo_platform_audit(created_at desc);

alter table public.edukongo_platform_owners enable row level security;
alter table public.edukongo_platform_school_controls enable row level security;
alter table public.edukongo_platform_announcements enable row level security;
alter table public.edukongo_platform_plans enable row level security;
alter table public.edukongo_platform_audit enable row level security;
revoke all on public.edukongo_platform_owners, public.edukongo_platform_school_controls,
  public.edukongo_platform_announcements, public.edukongo_platform_plans,
  public.edukongo_platform_audit from public, anon, authenticated;

-- Le propriétaire initial est enregistré manuellement par son identifiant utilisateur.
-- Aucun e-mail personnel n'est intégré à ce script ou utilisé comme secret d'autorisation.
-- Après exécution, suivez les instructions de bootstrap en fin de fichier.

-- Compatibilité avec les RPC de validation des demandes d'école déjà installées.
insert into public.edukongo_platform_admins(user_id)
select o.user_id from public.edukongo_platform_owners o
on conflict (user_id) do nothing;

create or replace function public.edukongo_platform_owner_check()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.edukongo_platform_owners o
    join auth.users u on u.id=o.user_id
    where o.user_id=(select auth.uid())
      and u.email_confirmed_at is not null
  )
$$;

create or replace function public.edukongo_platform_owner_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare result jsonb;
begin
  if not public.edukongo_platform_owner_check() then
    raise exception 'Accès propriétaire refusé' using errcode='42501';
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id',s.id,
      'name',s.name,
      'status',coalesce(c.status,'active'),
      'admins',coalesce(a.admin_count,0),
      'admin_emails',coalesce(a.admin_emails,'[]'::jsonb),
      'students',coalesce(jsonb_array_length(case
        when jsonb_typeof(s.data->'students')='array' then s.data->'students'
        else '[]'::jsonb end),0)
    ) order by s.name
  ),'[]'::jsonb)
  into result
  from public.edukongo_schools s
  left join public.edukongo_platform_school_controls c on c.school_id=s.id
  left join lateral (
    select count(*)::integer as admin_count,
      coalesce(jsonb_agg(u.email order by u.email),'[]'::jsonb) as admin_emails
    from public.edukongo_school_admins m
    join auth.users u on u.id=m.user_id
    where m.school_id=s.id
  ) a on true;

  return jsonb_build_object(
    'schools',result,
    'school_count',(select count(*) from public.edukongo_schools),
    'student_count',(select coalesce(sum(jsonb_array_length(case
      when jsonb_typeof(data->'students')='array' then data->'students'
      else '[]'::jsonb end)),0) from public.edukongo_schools),
    'director_count',(select count(distinct user_id) from public.edukongo_school_admins)
  );
end
$$;

create or replace function public.edukongo_platform_owner_audit_write(
  p_action text, p_target_type text default null,
  p_target_id text default null, p_details jsonb default '{}'::jsonb
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare new_id bigint; actor_email_value text;
begin
  if not public.edukongo_platform_owner_check() then
    raise exception 'Accès propriétaire refusé' using errcode='42501';
  end if;
  if p_action is null or char_length(trim(p_action)) not between 2 and 100 then
    raise exception 'Action de journal invalide';
  end if;
  select email into actor_email_value from auth.users where id=(select auth.uid());
  insert into public.edukongo_platform_audit(actor_id,actor_email,action,target_type,target_id,details)
  values((select auth.uid()),actor_email_value,trim(p_action),p_target_type,p_target_id,
    case when jsonb_typeof(p_details)='object' then p_details else '{}'::jsonb end)
  returning id into new_id;
  return new_id;
end
$$;

create or replace function public.edukongo_platform_owner_audit_list(p_limit integer default 50)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare result jsonb;
begin
  if not public.edukongo_platform_owner_check() then
    raise exception 'Accès propriétaire refusé' using errcode='42501';
  end if;
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb)
  into result
  from (
    select id,actor_email,action,target_type,target_id,details,created_at
    from public.edukongo_platform_audit
    order by created_at desc
    limit greatest(1,least(coalesce(p_limit,50),200))
  ) x;
  return result;
end
$$;

create or replace function public.edukongo_platform_owner_set_school_status(
  p_school uuid, p_status text, p_note text default ''
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.edukongo_platform_owner_check() then
    raise exception 'Accès propriétaire refusé' using errcode='42501';
  end if;
  if p_status not in ('active','suspended') then raise exception 'Statut invalide'; end if;
  if not exists(select 1 from public.edukongo_schools where id=p_school) then
    raise exception 'École introuvable';
  end if;
  insert into public.edukongo_platform_school_controls(school_id,status,note,updated_at,updated_by)
  values(p_school,p_status,left(coalesce(p_note,''),1000),now(),(select auth.uid()))
  on conflict(school_id) do update set status=excluded.status,note=excluded.note,
    updated_at=now(),updated_by=(select auth.uid());
  perform public.edukongo_platform_owner_audit_write(
    case when p_status='suspended' then 'school_suspended' else 'school_reactivated' end,
    'school',p_school::text,jsonb_build_object('note',left(coalesce(p_note,''),1000))
  );
  return true;
end
$$;

create or replace function public.edukongo_platform_owner_announcements_list()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare result jsonb;
begin
  if not public.edukongo_platform_owner_check() then
    raise exception 'Accès propriétaire refusé' using errcode='42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',id,'title',title,'body',body,'audience',audience,
    'published',published,'created_at',created_at
  ) order by created_at desc),'[]'::jsonb)
  into result from public.edukongo_platform_announcements;
  return result;
end
$$;

create or replace function public.edukongo_platform_owner_announcement_save(
  p_title text, p_body text, p_audience text default 'all', p_published boolean default false
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare new_id uuid;
begin
  if not public.edukongo_platform_owner_check() then
    raise exception 'Accès propriétaire refusé' using errcode='42501';
  end if;
  if char_length(trim(coalesce(p_title,''))) not between 2 and 160
     or char_length(trim(coalesce(p_body,''))) not between 1 and 5000
     or p_audience not in ('all','directors','students') then
    raise exception 'Titre, message ou destinataires invalides';
  end if;
  insert into public.edukongo_platform_announcements(title,body,audience,published,created_by)
  values(trim(p_title),trim(p_body),p_audience,coalesce(p_published,false),(select auth.uid()))
  returning id into new_id;
  perform public.edukongo_platform_owner_audit_write('announcement_saved','announcement',new_id::text,
    jsonb_build_object('audience',p_audience,'published',coalesce(p_published,false)));
  return new_id;
end
$$;

create or replace function public.edukongo_platform_owner_plans_list()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare result jsonb;
begin
  if not public.edukongo_platform_owner_check() then
    raise exception 'Accès propriétaire refusé' using errcode='42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',id,'name',name,'price',price,'currency',currency,
    'billing_period',billing_period,'max_students',max_students,'active',active
  ) order by name),'[]'::jsonb)
  into result from public.edukongo_platform_plans;
  return result;
end
$$;

create or replace function public.edukongo_platform_owner_plan_save(
  p_id text, p_name text, p_price numeric, p_period text,
  p_max_students integer, p_active boolean
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.edukongo_platform_owner_check() then
    raise exception 'Accès propriétaire refusé' using errcode='42501';
  end if;
  if p_id !~ '^[a-z0-9_-]{2,40}$'
     or char_length(trim(coalesce(p_name,''))) not between 2 and 100
     or p_price is null or p_price<0
     or p_period not in ('monthly','quarterly','yearly','one_time')
     or p_max_students is null or p_max_students<0 then
    raise exception 'Paramètres de formule invalides';
  end if;
  insert into public.edukongo_platform_plans(id,name,price,currency,billing_period,max_students,active)
  values(p_id,trim(p_name),p_price,'XAF',p_period,p_max_students,coalesce(p_active,false))
  on conflict(id) do update set name=excluded.name,price=excluded.price,
    billing_period=excluded.billing_period,max_students=excluded.max_students,
    active=excluded.active,updated_at=now();
  perform public.edukongo_platform_owner_audit_write('plan_saved','plan',p_id,
    jsonb_build_object('price',p_price,'period',p_period,'max_students',p_max_students,'active',p_active));
  return true;
end
$$;

create or replace function public.edukongo_platform_add_school_admin(p_school uuid,p_email text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare target uuid; mail text;
begin
  if not public.edukongo_platform_owner_check() then
    raise exception 'Accès propriétaire refusé' using errcode='42501';
  end if;
  mail:=lower(trim(coalesce(p_email,'')));
  if mail !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' then
    raise exception 'Adresse e-mail invalide';
  end if;
  if not exists(select 1 from public.edukongo_schools where id=p_school) then
    raise exception 'École introuvable';
  end if;
  select id into target from auth.users
  where lower(email)=mail and email_confirmed_at is not null;
  if target is null then raise exception 'Compte confirmé introuvable dans Supabase Auth'; end if;
  insert into public.edukongo_school_admins(school_id,user_id)
  values(p_school,target) on conflict do nothing;
  perform public.edukongo_platform_owner_audit_write('school_admin_assigned','school',p_school::text,
    jsonb_build_object('email',mail));
  return true;
end
$$;

create or replace function public.edukongo_platform_remove_school_admin(p_school uuid,p_email text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare target uuid; mail text;
begin
  if not public.edukongo_platform_owner_check() then
    raise exception 'Accès propriétaire refusé' using errcode='42501';
  end if;
  mail:=lower(trim(coalesce(p_email,'')));
  select id into target from auth.users where lower(email)=mail;
  if target is null then raise exception 'Compte introuvable'; end if;
  delete from public.edukongo_school_admins where school_id=p_school and user_id=target;
  if not found then raise exception 'Cet administrateur ne gère pas cette école'; end if;
  perform public.edukongo_platform_owner_audit_write('school_admin_removed','school',p_school::text,
    jsonb_build_object('email',mail));
  return true;
end
$$;

-- Toutes les fonctions propriétaires ne sont exécutables que par un utilisateur connecté,
-- puis vérifient elles-mêmes l'identité propriétaire côté serveur.
revoke all on function public.edukongo_platform_owner_check() from public,anon;
revoke all on function public.edukongo_platform_owner_overview() from public,anon;
revoke all on function public.edukongo_platform_owner_audit_write(text,text,text,jsonb) from public,anon;
revoke all on function public.edukongo_platform_owner_audit_list(integer) from public,anon;
revoke all on function public.edukongo_platform_owner_set_school_status(uuid,text,text) from public,anon;
revoke all on function public.edukongo_platform_owner_announcements_list() from public,anon;
revoke all on function public.edukongo_platform_owner_announcement_save(text,text,text,boolean) from public,anon;
revoke all on function public.edukongo_platform_owner_plans_list() from public,anon;
revoke all on function public.edukongo_platform_owner_plan_save(text,text,numeric,text,integer,boolean) from public,anon;
revoke all on function public.edukongo_platform_add_school_admin(uuid,text) from public,anon;
revoke all on function public.edukongo_platform_remove_school_admin(uuid,text) from public,anon;

grant execute on function public.edukongo_platform_owner_check() to authenticated;
grant execute on function public.edukongo_platform_owner_overview() to authenticated;
grant execute on function public.edukongo_platform_owner_audit_write(text,text,text,jsonb) to authenticated;
grant execute on function public.edukongo_platform_owner_audit_list(integer) to authenticated;
grant execute on function public.edukongo_platform_owner_set_school_status(uuid,text,text) to authenticated;
grant execute on function public.edukongo_platform_owner_announcements_list() to authenticated;
grant execute on function public.edukongo_platform_owner_announcement_save(text,text,text,boolean) to authenticated;
grant execute on function public.edukongo_platform_owner_plans_list() to authenticated;
grant execute on function public.edukongo_platform_owner_plan_save(text,text,numeric,text,integer,boolean) to authenticated;
grant execute on function public.edukongo_platform_add_school_admin(uuid,text) to authenticated;
grant execute on function public.edukongo_platform_remove_school_admin(uuid,text) to authenticated;

commit;

-- IMPORTANT — initialisation du propriétaire :
-- 1. Créez ou utilisez le compte propriétaire dans le service d'authentification
--    et confirmez son adresse.
-- 2. Récupérez son identifiant utilisateur (UUID) depuis la liste des comptes.
-- 3. Remplacez <UUID_DU_PROPRIETAIRE> ci-dessous par cet identifiant, puis
--    exécutez les deux instructions. Ne partagez pas cet identifiant publiquement.
-- insert into public.edukongo_platform_owners(user_id)
-- select id from auth.users
-- where id = '<UUID_DU_PROPRIETAIRE>'::uuid and email_confirmed_at is not null
-- on conflict (user_id) do nothing;
-- insert into public.edukongo_platform_admins(user_id)
-- select user_id from public.edukongo_platform_owners on conflict do nothing;
