-- EduKongo — console propriétaire de la plateforme
-- À exécuter dans Supabase > SQL Editor APRÈS création du compte Auth glodiepeni@gmail.com.
begin;

create table if not exists public.edukongo_platform_owners (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text not null unique,
  created_at timestamptz not null default now()
);

insert into public.edukongo_platform_owners(user_id,email)
select id, lower(email) from auth.users where lower(email)='glodiepeni@gmail.com'
on conflict (user_id) do update set email=excluded.email;

create table if not exists public.edukongo_platform_school_controls (
  school_id uuid primary key references public.edukongo_schools(id) on delete cascade,
  status text not null default 'active' check (status in ('active','suspended')),
  note text not null default '',
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);

create table if not exists public.edukongo_platform_announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text not null,
  audience text not null default 'all' check (audience in ('all','directors','students')),
  published boolean not null default false,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.edukongo_platform_plans (
  id text primary key,
  name text not null,
  price numeric(12,2) not null default 0 check (price >= 0),
  currency text not null default 'XAF',
  billing_period text not null default 'monthly' check (billing_period in ('monthly','yearly','one_time')),
  max_students integer not null default 0 check (max_students >= 0),
  active boolean not null default true,
  updated_at timestamptz not null default now()
);

create table if not exists public.edukongo_platform_audit (
  id bigint generated always as identity primary key,
  actor uuid references auth.users(id),
  action text not null,
  target_type text not null,
  target_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

alter table public.edukongo_platform_owners enable row level security;
alter table public.edukongo_platform_school_controls enable row level security;
alter table public.edukongo_platform_announcements enable row level security;
alter table public.edukongo_platform_plans enable row level security;
alter table public.edukongo_platform_audit enable row level security;

revoke all on public.edukongo_platform_owners, public.edukongo_platform_school_controls,
 public.edukongo_platform_announcements, public.edukongo_platform_plans,
 public.edukongo_platform_audit from anon, authenticated;

create or replace function public.edukongo_platform_owner_check()
returns boolean language sql stable security definer set search_path=public,auth
as $$
  select exists(select 1 from public.edukongo_platform_owners o where o.user_id=auth.uid());
$$;

create or replace function public.edukongo_platform_owner_overview()
returns jsonb language plpgsql stable security definer set search_path=public,auth
as $$
declare result jsonb;
begin
  if not public.edukongo_platform_owner_check() then raise exception 'Accès réservé au propriétaire de la plateforme.'; end if;
  select jsonb_build_object(
    'schools', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id',s.id,'name',s.name,
        'students',case when jsonb_typeof(s.data->'students')='array' then jsonb_array_length(s.data->'students') else 0 end,
        'admins',(select count(*) from public.edukongo_school_admins a where a.school_id=s.id),
        'admin_emails',coalesce((select jsonb_agg(u.email order by u.email) from public.edukongo_school_admins a join auth.users u on u.id=a.user_id where a.school_id=s.id),'[]'::jsonb),
        'status',coalesce(c.status,'active'),
        'updated_at',c.updated_at
      ) order by s.name) from public.edukongo_schools s
      left join public.edukongo_platform_school_controls c on c.school_id=s.id
    ),'[]'::jsonb),
    'school_count',(select count(*) from public.edukongo_schools),
    'student_count',(select coalesce(sum(case when jsonb_typeof(data->'students')='array' then jsonb_array_length(data->'students') else 0 end),0) from public.edukongo_schools),
    'director_count',(select count(distinct user_id) from public.edukongo_school_admins)
  ) into result;
  return result;
end;
$$;

create or replace function public.edukongo_platform_owner_set_school_status(p_school uuid,p_status text,p_note text default '')
returns boolean language plpgsql security definer set search_path=public,auth
as $$
begin
  if not public.edukongo_platform_owner_check() then raise exception 'Accès réservé au propriétaire de la plateforme.'; end if;
  if p_status not in ('active','suspended') then raise exception 'Statut invalide.'; end if;
  insert into public.edukongo_platform_school_controls(school_id,status,note,updated_at,updated_by)
  values(p_school,p_status,left(coalesce(p_note,''),1000),now(),auth.uid())
  on conflict(school_id) do update set status=excluded.status,note=excluded.note,updated_at=now(),updated_by=auth.uid();
  insert into public.edukongo_platform_audit(actor,action,target_type,target_id,details)
  values(auth.uid(),case when p_status='suspended' then 'school_suspended' else 'school_reactivated' end,'school',p_school::text,jsonb_build_object('note',left(coalesce(p_note,''),1000)));
  return true;
end;
$$;

create or replace function public.edukongo_platform_owner_announcements_list()
returns jsonb language plpgsql stable security definer set search_path=public,auth
as $$
begin
  if not public.edukongo_platform_owner_check() then raise exception 'Accès réservé au propriétaire de la plateforme.'; end if;
  return coalesce((select jsonb_agg(to_jsonb(a) order by a.created_at desc) from public.edukongo_platform_announcements a),'[]'::jsonb);
end;
$$;

create or replace function public.edukongo_platform_owner_announcement_save(p_title text,p_body text,p_audience text default 'all',p_published boolean default false)
returns uuid language plpgsql security definer set search_path=public,auth
as $$
declare new_id uuid;
begin
  if not public.edukongo_platform_owner_check() then raise exception 'Accès réservé au propriétaire de la plateforme.'; end if;
  if length(trim(coalesce(p_title,'')))<3 or length(trim(coalesce(p_body,'')))<3 then raise exception 'Le titre et le message doivent contenir au moins 3 caractères.'; end if;
  if p_audience not in ('all','directors','students') then raise exception 'Public cible invalide.'; end if;
  insert into public.edukongo_platform_announcements(title,body,audience,published,created_by)
  values(left(trim(p_title),160),left(trim(p_body),5000),p_audience,p_published,auth.uid()) returning id into new_id;
  insert into public.edukongo_platform_audit(actor,action,target_type,target_id,details)
  values(auth.uid(),'announcement_created','announcement',new_id::text,jsonb_build_object('title',left(trim(p_title),160),'audience',p_audience,'published',p_published));
  return new_id;
end;
$$;

create or replace function public.edukongo_platform_owner_plans_list()
returns jsonb language plpgsql stable security definer set search_path=public,auth
as $$
begin
  if not public.edukongo_platform_owner_check() then raise exception 'Accès réservé au propriétaire de la plateforme.'; end if;
  return coalesce((select jsonb_agg(to_jsonb(p) order by p.name) from public.edukongo_platform_plans p),'[]'::jsonb);
end;
$$;

create or replace function public.edukongo_platform_owner_plan_save(p_id text,p_name text,p_price numeric,p_period text,p_max_students integer,p_active boolean)
returns boolean language plpgsql security definer set search_path=public,auth
as $$
begin
  if not public.edukongo_platform_owner_check() then raise exception 'Accès réservé au propriétaire de la plateforme.'; end if;
  if trim(coalesce(p_id,''))='' or trim(coalesce(p_name,''))='' or p_price<0 or p_max_students<0 or p_period not in ('monthly','yearly','one_time') then raise exception 'Informations de formule invalides.'; end if;
  insert into public.edukongo_platform_plans(id,name,price,billing_period,max_students,active,updated_at)
  values(left(trim(p_id),40),left(trim(p_name),100),p_price,p_period,p_max_students,p_active,now())
  on conflict(id) do update set name=excluded.name,price=excluded.price,billing_period=excluded.billing_period,max_students=excluded.max_students,active=excluded.active,updated_at=now();
  insert into public.edukongo_platform_audit(actor,action,target_type,target_id,details)
  values(auth.uid(),'plan_saved','plan',left(trim(p_id),40),jsonb_build_object('name',left(trim(p_name),100),'price',p_price,'period',p_period,'max_students',p_max_students,'active',p_active));
  return true;
end;
$$;

create or replace function public.edukongo_platform_owner_audit_write(p_action text,p_target_type text,p_target_id text default null,p_details jsonb default '{}'::jsonb)
returns boolean language plpgsql security definer set search_path=public,auth
as $
begin
  if not public.edukongo_platform_owner_check() then raise exception 'Accès réservé au propriétaire de la plateforme.'; end if;
  insert into public.edukongo_platform_audit(actor,action,target_type,target_id,details)
  values(auth.uid(),left(coalesce(p_action,'action'),100),left(coalesce(p_target_type,'platform'),80),left(p_target_id,200),coalesce(p_details,'{}'::jsonb));
  return true;
end;
$;

create or replace function public.edukongo_platform_owner_audit_list(p_limit integer default 50)
returns jsonb language plpgsql stable security definer set search_path=public,auth
as $$
begin
  if not public.edukongo_platform_owner_check() then raise exception 'Accès réservé au propriétaire de la plateforme.'; end if;
  return coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc) from
    (select a.action,a.target_type,a.target_id,a.details,a.created_at,u.email as actor_email
     from public.edukongo_platform_audit a left join auth.users u on u.id=a.actor
     order by a.created_at desc limit greatest(1,least(coalesce(p_limit,50),200))) x),'[]'::jsonb);
end;
$$;

revoke all on function public.edukongo_platform_school_is_active(uuid) from public,anon;
grant execute on function public.edukongo_platform_school_is_active(uuid) to authenticated;
revoke all on function public.edukongo_platform_owner_check() from public,anon;
revoke all on function public.edukongo_platform_owner_overview() from public,anon;
revoke all on function public.edukongo_platform_owner_set_school_status(uuid,text,text) from public,anon;
revoke all on function public.edukongo_platform_owner_announcements_list() from public,anon;
revoke all on function public.edukongo_platform_owner_announcement_save(text,text,text,boolean) from public,anon;
revoke all on function public.edukongo_platform_owner_plans_list() from public,anon;
revoke all on function public.edukongo_platform_owner_plan_save(text,text,numeric,text,integer,boolean) from public,anon;
revoke all on function public.edukongo_platform_owner_audit_write(text,text,text,jsonb) from public,anon;
grant execute on function public.edukongo_platform_owner_audit_write(text,text,text,jsonb) to authenticated;
revoke all on function public.edukongo_platform_owner_audit_list(integer) from public,anon;

grant execute on function public.edukongo_platform_owner_check() to authenticated;
grant execute on function public.edukongo_platform_owner_overview() to authenticated;
grant execute on function public.edukongo_platform_owner_set_school_status(uuid,text,text) to authenticated;
grant execute on function public.edukongo_platform_owner_announcements_list() to authenticated;
grant execute on function public.edukongo_platform_owner_announcement_save(text,text,text,boolean) to authenticated;
grant execute on function public.edukongo_platform_owner_plans_list() to authenticated;
grant execute on function public.edukongo_platform_owner_plan_save(text,text,numeric,text,integer,boolean) to authenticated;
grant execute on function public.edukongo_platform_owner_audit_list(integer) to authenticated;


-- Fonction sécurisée utilisée par les politiques RLS pour vérifier l'état d'une école.
create or replace function public.edukongo_platform_school_is_active(p_school uuid)
returns boolean language sql stable security definer set search_path=public
as $
  select not exists(select 1 from public.edukongo_platform_school_controls c
    where c.school_id=p_school and c.status='suspended');
$;
revoke all on function public.edukongo_platform_school_is_active(uuid) from public,anon;
grant execute on function public.edukongo_platform_school_is_active(uuid) to authenticated;

-- Une école suspendue perd aussi ses accès serveur (lecture et synchronisation).
drop policy if exists school_admin_read on public.edukongo_schools;
create policy school_admin_read on public.edukongo_schools
  for select to authenticated using (
    exists (select 1 from public.edukongo_school_admins a
      where a.school_id = edukongo_schools.id and a.user_id = (select auth.uid()))
    and public.edukongo_platform_school_is_active(edukongo_schools.id)
  );

drop policy if exists school_admin_update on public.edukongo_schools;
create policy school_admin_update on public.edukongo_schools
  for update to authenticated using (
    exists (select 1 from public.edukongo_school_admins a
      where a.school_id = edukongo_schools.id and a.user_id = (select auth.uid()))
    and not exists (select 1 from public.edukongo_platform_school_controls c
      where c.school_id = edukongo_schools.id and c.status = 'suspended')
  ) with check (
    exists (select 1 from public.edukongo_school_admins a
      where a.school_id = edukongo_schools.id and a.user_id = (select auth.uid()))
    and not exists (select 1 from public.edukongo_platform_school_controls c
      where c.school_id = edukongo_schools.id and c.status = 'suspended')
  );

commit;
