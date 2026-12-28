-- EduKongo — proposition additive : secteur, cycles et parcours détaillés.
-- À valider sur une base PostgreSQL isolée avant toute application en production.
-- Les demandes historiques restent sans classification (education_sector NULL).

alter table public.edukongo_school_requests
  add column if not exists school_type text not null default 'complexe',
  add column if not exists manager_title text not null default 'Directeur',
  add column if not exists education_sector text,
  add column if not exists general_cycles text[] not null default '{}'::text[],
  add column if not exists technical_cycles text[] not null default '{}'::text[],
  add column if not exists academic_setup jsonb not null default '{}'::jsonb;

do $constraints$
begin
  if not exists (select 1 from pg_constraint where conrelid='public.edukongo_school_requests'::regclass and conname='edukongo_school_requests_school_type_check') then
    alter table public.edukongo_school_requests
      add constraint edukongo_school_requests_school_type_check
      check (school_type in ('primaire','secondaire','college','lycee','complexe')) not valid;
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.edukongo_school_requests'::regclass and conname='edukongo_school_requests_manager_title_check') then
    alter table public.edukongo_school_requests
      add constraint edukongo_school_requests_manager_title_check
      check (manager_title in ('Promoteur','Directeur','Proviseur')) not valid;
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.edukongo_school_requests'::regclass and conname='edukongo_school_requests_sector_check') then
    alter table public.edukongo_school_requests
      add constraint edukongo_school_requests_sector_check
      check (education_sector is null or education_sector in ('general','technical','mixed')) not valid;
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.edukongo_school_requests'::regclass and conname='edukongo_school_requests_general_cycles_check') then
    alter table public.edukongo_school_requests
      add constraint edukongo_school_requests_general_cycles_check
      check (general_cycles <@ array['primaire','college','lycee']::text[]) not valid;
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.edukongo_school_requests'::regclass and conname='edukongo_school_requests_technical_cycles_check') then
    alter table public.edukongo_school_requests
      add constraint edukongo_school_requests_technical_cycles_check
      check (technical_cycles <@ array['college','lycee']::text[]) not valid;
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.edukongo_school_requests'::regclass and conname='edukongo_school_requests_track_consistency_check') then
    alter table public.edukongo_school_requests
      add constraint edukongo_school_requests_track_consistency_check
      check (
        education_sector is null
        or (education_sector='general' and cardinality(general_cycles)>0 and cardinality(technical_cycles)=0)
        or (education_sector='technical' and cardinality(general_cycles)=0 and cardinality(technical_cycles)>0)
        or (education_sector='mixed' and cardinality(general_cycles)>0 and cardinality(technical_cycles)>0)
      ) not valid;
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.edukongo_school_requests'::regclass and conname='edukongo_school_requests_academic_setup_check') then
    alter table public.edukongo_school_requests
      add constraint edukongo_school_requests_academic_setup_check
      check (jsonb_typeof(academic_setup)='object') not valid;
  end if;
end
$constraints$;

-- Nouveau contrat. L'ancien RPC (p_name text) reste disponible pour les anciens clients.
create or replace function public.edukongo_request_school(
  p_name text,
  p_manager_title text,
  p_education_sector text,
  p_general_cycles text[],
  p_technical_cycles text[],
  p_academic_setup jsonb
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  uid uuid := (select auth.uid());
  n text := pg_catalog.btrim(p_name);
  v_general text[] := coalesce(p_general_cycles, array[]::text[]);
  v_technical text[] := coalesce(p_technical_cycles, array[]::text[]);
  rid uuid;
  c text;
  legacy_school_type text;
  distinct_cycle_count integer;
begin
  if uid is null or not exists (
    select 1 from auth.users u
    where u.id=uid and u.email_confirmed_at is not null
  ) then
    raise exception 'Compte e-mail confirmé requis' using errcode='42501';
  end if;

  if n is null or pg_catalog.char_length(n) not between 3 and 120 then
    raise exception 'Nom invalide';
  end if;
  if p_manager_title is null or p_manager_title not in ('Promoteur','Directeur','Proviseur') then
    raise exception 'Fonction du responsable invalide';
  end if;
  if p_education_sector is null or p_education_sector not in ('general','technical','mixed') then
    raise exception 'Secteur d’enseignement invalide';
  end if;
  if pg_catalog.cardinality(v_general) <> (
    select pg_catalog.count(distinct x) from pg_catalog.unnest(v_general) as t(x)
  ) or pg_catalog.array_position(v_general, null) is not null then
    raise exception 'La sélection des cycles généraux contient un doublon ou une valeur vide';
  end if;
  if pg_catalog.cardinality(v_technical) <> (
    select pg_catalog.count(distinct x) from pg_catalog.unnest(v_technical) as t(x)
  ) or pg_catalog.array_position(v_technical, null) is not null then
    raise exception 'La sélection des cycles techniques contient un doublon ou une valeur vide';
  end if;
  if not (v_general <@ array['primaire','college','lycee']::text[]) then
    raise exception 'Cycle général non reconnu';
  end if;
  if not (v_technical <@ array['college','lycee']::text[]) then
    raise exception 'Cycle technique non reconnu';
  end if;
  if not (
    (p_education_sector='general' and pg_catalog.cardinality(v_general)>0 and pg_catalog.cardinality(v_technical)=0)
    or (p_education_sector='technical' and pg_catalog.cardinality(v_general)=0 and pg_catalog.cardinality(v_technical)>0)
    or (p_education_sector='mixed' and pg_catalog.cardinality(v_general)>0 and pg_catalog.cardinality(v_technical)>0)
  ) then
    raise exception 'Les cycles ne correspondent pas au secteur sélectionné';
  end if;
  select pg_catalog.count(distinct cycle_name)::integer
    into distinct_cycle_count
  from pg_catalog.unnest(v_general||v_technical) as cycles(cycle_name);
  if distinct_cycle_count=1 then
    if 'primaire'=any(v_general) then legacy_school_type:='primaire';
    elsif 'college'=any(v_general||v_technical) then legacy_school_type:='college';
    else legacy_school_type:='lycee';
    end if;
  elsif 'primaire'=any(v_general) then
    legacy_school_type:='complexe';
  else
    legacy_school_type:='secondaire';
  end if;

  if p_academic_setup is null or pg_catalog.jsonb_typeof(p_academic_setup)<>'object' then
    raise exception 'Configuration des parcours invalide';
  end if;
  if pg_catalog.cardinality(v_general)>0 and pg_catalog.jsonb_typeof(p_academic_setup->'general') is distinct from 'object' then
    raise exception 'Configuration du parcours général manquante';
  end if;
  if pg_catalog.cardinality(v_technical)>0 and pg_catalog.jsonb_typeof(p_academic_setup->'technical') is distinct from 'object' then
    raise exception 'Configuration du parcours technique manquante';
  end if;
  foreach c in array v_general loop
    if pg_catalog.jsonb_typeof(p_academic_setup->'general'->c) is distinct from 'object' then
      raise exception 'Configuration manquante pour le cycle général %', c;
    end if;
    if pg_catalog.btrim(coalesce(p_academic_setup->'general'->c->>'classes',''))=''
       or pg_catalog.btrim(coalesce(p_academic_setup->'general'->c->>'subjects',''))='' then
      raise exception 'Classes et matières principales requises pour le cycle général %', c;
    end if;
  end loop;
  foreach c in array v_technical loop
    if pg_catalog.jsonb_typeof(p_academic_setup->'technical'->c) is distinct from 'object' then
      raise exception 'Configuration manquante pour le cycle technique %', c;
    end if;
    if pg_catalog.btrim(coalesce(p_academic_setup->'technical'->c->>'classes',''))=''
       or pg_catalog.btrim(coalesce(p_academic_setup->'technical'->c->>'streams',''))='' then
      raise exception 'Classes et filières principales requises pour le cycle technique %', c;
    end if;
  end loop;

  if exists (
    select 1 from public.edukongo_schools s
    where pg_catalog.lower(pg_catalog.btrim(s.name))=pg_catalog.lower(n)
  ) then
    raise exception 'Une école porte déjà ce nom';
  end if;

  -- Une demande en attente du même responsable et du même nom est actualisée,
  -- au lieu de créer un doublon ou de perdre le nouveau parcours sélectionné.
  update public.edukongo_school_requests
  set school_type=legacy_school_type,
      manager_title=p_manager_title,
      education_sector=p_education_sector,
      general_cycles=v_general,
      technical_cycles=v_technical,
      academic_setup=p_academic_setup
  where requester=uid
    and pg_catalog.lower(pg_catalog.btrim(name))=pg_catalog.lower(n)
    and status='pending'
  returning id into rid;

  if rid is null then
    insert into public.edukongo_school_requests(
      name,requester,school_type,manager_title,education_sector,general_cycles,technical_cycles,academic_setup
    )
    values(n,uid,legacy_school_type,p_manager_title,p_education_sector,v_general,v_technical,p_academic_setup)
    on conflict do nothing
    returning id into rid;
  end if;

  if rid is null then
    select r.id into rid
    from public.edukongo_school_requests r
    where r.requester=uid
      and pg_catalog.lower(pg_catalog.btrim(r.name))=pg_catalog.lower(n)
      and r.status='pending';
  end if;
  return rid;
end
$function$;

create or replace function public.edukongo_my_school_requests()
returns jsonb
language sql
security definer
set search_path to ''
as $function$
  select coalesce(
    jsonb_agg(jsonb_build_object(
      'id',r.id,'name',r.name,'status',r.status,'school_id',r.school_id,
      'school_type',r.school_type,'manager_title',r.manager_title,'education_sector',r.education_sector,
      'general_cycles',r.general_cycles,'technical_cycles',r.technical_cycles,
      'academic_setup',r.academic_setup
    ) order by r.created_at desc),
    '[]'::jsonb
  )
  from public.edukongo_school_requests r
  where r.requester=(select auth.uid())
$function$;

create or replace function public.edukongo_school_requests_list()
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  result jsonb;
begin
  if not exists (
    select 1 from public.edukongo_platform_admins a
    where a.user_id=(select auth.uid())
  ) then
    raise exception 'Accès refusé' using errcode='42501';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id',r.id,'name',r.name,'status',r.status,'email',u.email,
    'created_at',r.created_at,'school_type',r.school_type,'manager_title',r.manager_title,
    'education_sector',r.education_sector,'general_cycles',r.general_cycles,
    'technical_cycles',r.technical_cycles,'academic_setup',r.academic_setup
  ) order by r.created_at desc),'[]'::jsonb)
  into result
  from public.edukongo_school_requests r
  join auth.users u on u.id=r.requester;
  return result;
end
$function$;

create or replace function public.edukongo_review_school(p_request uuid, p_approve boolean)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  r public.edukongo_school_requests%rowtype;
  sid uuid;
  initial_data jsonb;
  legacy_school_type text;
  distinct_cycle_count integer;
begin
  if not public.edukongo_platform_owner_check() then
    raise exception 'Accès propriétaire refusé' using errcode='42501';
  end if;
  if p_approve is null then raise exception 'Décision invalide'; end if;

  select * into r
  from public.edukongo_school_requests
  where id=p_request
  for update;

  if not found or r.status<>'pending' then
    raise exception 'Demande déjà traitée ou introuvable';
  end if;

  if p_approve then
    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(pg_catalog.lower(pg_catalog.btrim(r.name)),0));
    if exists (
      select 1 from public.edukongo_schools s
      where pg_catalog.lower(pg_catalog.btrim(s.name))=pg_catalog.lower(pg_catalog.btrim(r.name))
    ) then
      raise exception 'Une école porte déjà ce nom';
    end if;

    initial_data:=pg_catalog.jsonb_build_object(
      'school',r.name,'schoolType',r.school_type,
      'schoolProfile',pg_catalog.jsonb_build_object('managerTitle',r.manager_title),
      'students','[]'::jsonb,'attendance','{}'::jsonb,
      'grades','[]'::jsonb,'payments','[]'::jsonb
    );
    if r.education_sector is not null then
      select pg_catalog.count(distinct cycle_name)::integer
        into distinct_cycle_count
      from pg_catalog.unnest(r.general_cycles||r.technical_cycles) as cycles(cycle_name);

      if distinct_cycle_count=1 then
        if 'primaire'=any(r.general_cycles) then legacy_school_type:='primaire';
        elsif 'college'=any(r.general_cycles||r.technical_cycles) then legacy_school_type:='college';
        else legacy_school_type:='lycee';
        end if;
      elsif 'primaire'=any(r.general_cycles) then
        legacy_school_type:='complexe';
      else
        legacy_school_type:='secondaire';
      end if;

      initial_data:=initial_data||pg_catalog.jsonb_build_object(
        'schoolType',legacy_school_type,
        'schoolProfile',pg_catalog.jsonb_build_object('managerTitle',r.manager_title),
        'education_sector',r.education_sector,
        'general_cycles',r.general_cycles,
        'technical_cycles',r.technical_cycles,
        'academic_setup',r.academic_setup,
        'manager_title',r.manager_title
      );
    end if;

    insert into public.edukongo_schools(name,data)
    values(r.name,initial_data)
    returning id into sid;

    insert into public.edukongo_school_admins(school_id,user_id)
    values(sid,r.requester);
  end if;

  update public.edukongo_school_requests
  set status=case when p_approve then 'approved' else 'rejected' end,
      school_id=sid,reviewed_at=now()
  where id=r.id;

  perform public.edukongo_platform_owner_audit_write(
    case when p_approve then 'school_request_approved' else 'school_request_rejected' end,
    'school_request',r.id::text,
    pg_catalog.jsonb_build_object(
      'school',r.name,'school_id',sid,
      'education_sector',r.education_sector,
      'general_cycles',r.general_cycles,
      'technical_cycles',r.technical_cycles
    )
  );
  return sid;
end
$function$;

-- L'ancien RPC à un seul argument reste utilisable par les versions précédentes.
-- Le nouveau contrat est réservé aux utilisateurs authentifiés.
revoke all on function public.edukongo_request_school(text,text,text,text[],text[],jsonb) from public, anon;
grant execute on function public.edukongo_request_school(text,text,text,text[],text[],jsonb) to authenticated;

-- Rafraîchir le cache PostgREST après application contrôlée de cette proposition.
notify pgrst, 'reload schema';
