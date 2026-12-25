-- EduKongo : essai gratuit de 30 jours et verrouillage des établissements.
-- À exécuter dans Supabase SQL Editor APRÈS EduKongo-Supabase.sql,
-- EduKongo-OpenPay.sql, EduKongo-Portail-Eleves.sql et EduKongo-Platform-Owner.sql.
begin;

alter table public.edukongo_schools
  add column if not exists trial_started_at timestamptz,
  add column if not exists trial_expires_at timestamptz;

-- Toute nouvelle école commence son essai à sa création.
create or replace function public.edukongo_school_trial_on_create()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.trial_started_at is null then new.trial_started_at := now(); end if;
  if new.trial_expires_at is null then new.trial_expires_at := new.trial_started_at + interval '30 days'; end if;
  return new;
end $$;

drop trigger if exists edukongo_school_trial_created on public.edukongo_schools;
create trigger edukongo_school_trial_created
before insert on public.edukongo_schools
for each row execute function public.edukongo_school_trial_on_create();

-- Initialise une seule fois l'essai des écoles déjà existantes, au premier accès
-- Internet authentifié du directeur. Les connexions suivantes ne repoussent jamais l'échéance.
create or replace function public.edukongo_school_trial_start(p_school_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_start timestamptz; v_exp timestamptz;
begin
  if auth.uid() is null or not exists (
    select 1 from public.edukongo_school_admins a
    where a.school_id=p_school_id and a.user_id=(select auth.uid())
  ) then
    raise exception 'Réservé au directeur de cet établissement' using errcode='42501';
  end if;

  update public.edukongo_schools
    set trial_started_at=coalesce(trial_started_at,now()),
        trial_expires_at=coalesce(trial_expires_at,coalesce(trial_started_at,now())+interval '30 days')
    where id=p_school_id
    returning trial_started_at,trial_expires_at into v_start,v_exp;

  if v_start is null then raise exception 'Établissement introuvable'; end if;
  return jsonb_build_object('trial_started_at',v_start,'trial_expires_at',v_exp);
end $$;

-- Vérification serveur de l'accès. Le propriétaire et l'administration globale
-- ne sont jamais bloqués par l'abonnement d'une école.
create or replace function public.edukongo_school_access_check(p_school_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_start timestamptz; v_exp timestamptz; v_paid timestamptz; v_admin boolean;
begin
  if auth.uid() is null then raise exception 'Connexion requise' using errcode='42501'; end if;

  if coalesce(public.edukongo_platform_owner_check(),false)
     or exists(select 1 from public.edukongo_platform_admins p where p.user_id=(select auth.uid())) then
    return jsonb_build_object('allowed',true,'bypass',true,'reason','platform_admin');
  end if;

  select trial_started_at,trial_expires_at into v_start,v_exp
    from public.edukongo_schools where id=p_school_id;
  if not found then raise exception 'Établissement introuvable'; end if;

  select exists(select 1 from public.edukongo_school_admins a
    where a.school_id=p_school_id and a.user_id=(select auth.uid())) into v_admin;

  if v_admin and v_start is null then
    raise exception 'L’essai doit être initialisé par le directeur connecté' using errcode='42501';
  end if;

  if not v_admin and not exists(select 1 from public.edukongo_student_accounts s
    where s.school_id=p_school_id and s.user_id=(select auth.uid()) and s.enabled=true) then
    raise exception 'Accès refusé à cet établissement' using errcode='42501';
  end if;

  select expires_at into v_paid from public.edukongo_school_subscriptions
    where school_id=p_school_id and status='active';

  if v_paid is not null and v_paid>now() then
    return jsonb_build_object('allowed',true,'bypass',false,'reason','subscription',
      'trial_started_at',v_start,'trial_expires_at',v_exp,'subscription_expires_at',v_paid);
  end if;
  if v_exp is not null and v_exp>now() then
    return jsonb_build_object('allowed',true,'bypass',false,'reason','trial',
      'trial_started_at',v_start,'trial_expires_at',v_exp);
  end if;
  return jsonb_build_object('allowed',false,'bypass',false,
    'reason',case when v_start is null then 'trial_not_started' else 'trial_expired' end,
    'trial_started_at',v_start,'trial_expires_at',v_exp,
    'message','La période gratuite est terminée. Réglez l’abonnement pour rétablir les accès.');
end $$;

-- Les données centrales de l'école ne sont plus lisibles/modifiables après échéance.
drop policy if exists school_admin_read on public.edukongo_schools;
create policy school_admin_read on public.edukongo_schools
for select to authenticated using (
  exists(select 1 from public.edukongo_school_admins a
    where a.school_id=edukongo_schools.id and a.user_id=(select auth.uid()))
  and coalesce((public.edukongo_school_access_check(id)->>'allowed')::boolean,false)
);
drop policy if exists school_admin_update on public.edukongo_schools;
create policy school_admin_update on public.edukongo_schools
for update to authenticated using (
  exists(select 1 from public.edukongo_school_admins a
    where a.school_id=edukongo_schools.id and a.user_id=(select auth.uid()))
  and coalesce((public.edukongo_school_access_check(id)->>'allowed')::boolean,false)
) with check (
  exists(select 1 from public.edukongo_school_admins a
    where a.school_id=edukongo_schools.id and a.user_id=(select auth.uid()))
  and coalesce((public.edukongo_school_access_check(id)->>'allowed')::boolean,false)
);

-- Le portail élève est également verrouillé côté serveur.
create or replace function public.edukongo_student_bulletin(p_term text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := (select auth.uid());
  link public.edukongo_student_accounts%rowtype;
  school_data jsonb; pupil jsonb; fee numeric; paid numeric; remaining numeric;
  selected_term text; marks jsonb; avg numeric;
begin
  if uid is null then raise exception 'Connexion requise' using errcode='42501'; end if;
  select * into link from public.edukongo_student_accounts a
    where a.user_id=uid and a.enabled=true;
  if not found then raise exception 'Compte élève désactivé ou introuvable' using errcode='42501'; end if;

  if not coalesce((public.edukongo_school_access_check(link.school_id)->>'allowed')::boolean,false) then
    raise exception 'Établissement bloqué : abonnement requis pour accéder au portail élève.' using errcode='42501';
  end if;

  select s.data into school_data from public.edukongo_schools s where s.id=link.school_id;
  if school_data is null then raise exception 'École introuvable'; end if;
  select value into pupil from jsonb_array_elements(coalesce(school_data->'students','[]'::jsonb))
    where value->>'id'=link.student_id limit 1;
  if pupil is null then raise exception 'Dossier élève introuvable'; end if;

  fee := nullif(school_data->'schoolProfile'->'fees'->>(pupil->>'cls'),'')::numeric;
  if fee is null or fee<0 then raise exception 'Les frais annuels de cette classe ne sont pas configurés. Contactez l’administration.'; end if;
  select coalesce(sum(case when lower(translate(coalesce(p->>'motif',''),
    'éèêëàâäîïôöùûüç','eeeeaaaiioouuuc')) like '%scolarite%'
    then greatest(coalesce(nullif(p->>'amount','')::numeric,0),0) else 0 end),0)
  into paid from jsonb_array_elements(coalesce(school_data->'payments','[]'::jsonb)) p
  where p->>'sid'=link.student_id;
  remaining := greatest(fee-paid,0);
  if remaining>0 then raise exception 'Accès aux résultats suspendu : solde de scolarité restant de % FCFA.',remaining using errcode='42501'; end if;

  selected_term := case when p_term in ('1','2','3') then p_term else null end;
  select coalesce(jsonb_agg(jsonb_build_object('subject',g->>'subject',
    'note',nullif(g->>'note','')::numeric,'coef',coalesce(nullif(g->>'coef','')::numeric,1))
    order by g->>'subject'),'[]'::jsonb) into marks
  from jsonb_array_elements(coalesce(school_data->'grades','[]'::jsonb)) g
  where g->>'sid'=link.student_id and (selected_term is null or g->>'term'=selected_term);
  select case when sum(coalesce(nullif(g->>'coef','')::numeric,1))>0
    then sum(nullif(g->>'note','')::numeric*coalesce(nullif(g->>'coef','')::numeric,1))
      /sum(coalesce(nullif(g->>'coef','')::numeric,1)) end into avg
  from jsonb_array_elements(coalesce(school_data->'grades','[]'::jsonb)) g
  where g->>'sid'=link.student_id and (selected_term is null or g->>'term'=selected_term);

  return jsonb_build_object('school',school_data->>'school','student',pupil,'term',selected_term,
    'grades',marks,'average',avg,'school_year',extract(year from now())::int,
    'payment',jsonb_build_object('annual_fee',fee,'paid',paid,'remaining',remaining,'eligible',true));
end $$;

revoke all on function public.edukongo_school_trial_on_create() from public, anon, authenticated;
revoke all on function public.edukongo_school_trial_start(uuid) from public, anon;
revoke all on function public.edukongo_school_access_check(uuid) from public, anon;
grant execute on function public.edukongo_school_trial_start(uuid) to authenticated;
grant execute on function public.edukongo_school_access_check(uuid) to authenticated;
grant execute on function public.edukongo_student_bulletin(text) to authenticated;
commit;
