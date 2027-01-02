-- EduKongo : portail sécurisé Élève / Parent.
-- À exécuter dans Supabase SQL Editor APRÈS EduKongo-Supabase.sql.
begin;

create table if not exists public.edukongo_student_accounts (
  school_id uuid not null references public.edukongo_schools(id) on delete cascade,
  student_id text not null,
  user_id uuid not null unique references auth.users(id) on delete cascade,
  enabled boolean not null default true,
  created_at timestamptz not null default now(),
  primary key (school_id, student_id)
);

alter table public.edukongo_student_accounts enable row level security;
revoke all on public.edukongo_student_accounts from public, anon, authenticated;

-- L'élève ne reçoit que son dossier et ses notes. Le serveur recalcule le paiement
-- depuis les reçus de scolarité et le tarif annuel de sa classe.
create or replace function public.edukongo_student_bulletin(p_term text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  link public.edukongo_student_accounts%rowtype;
  school_data jsonb;
  pupil jsonb;
  fee numeric;
  paid numeric;
  remaining numeric;
  selected_term text;
  marks jsonb;
  avg numeric;
  class_avg jsonb;
begin
  if uid is null then
    raise exception 'Connexion requise' using errcode='42501';
  end if;

  select * into link
  from public.edukongo_student_accounts a
  where a.user_id=uid and a.enabled=true;

  if not found then
    raise exception 'Compte élève désactivé ou introuvable' using errcode='42501';
  end if;

  -- L'accès au bulletin dépend aussi de l'abonnement de l'établissement.
  if not coalesce((public.edukongo_school_access_check(link.school_id)->>'allowed')::boolean,false) then
    raise exception 'Établissement bloqué : période gratuite terminée ou abonnement requis.'
      using errcode='42501';
  end if;

  select s.data into school_data
  from public.edukongo_schools s where s.id=link.school_id;

  if school_data is null then raise exception 'École introuvable'; end if;

  select value into pupil
  from jsonb_array_elements(coalesce(school_data->'students','[]'::jsonb))
  where value->>'id'=link.student_id
  limit 1;

  if pupil is null then raise exception 'Dossier élève introuvable'; end if;

  fee := nullif(school_data->'schoolProfile'->'fees'->>(pupil->>'cls'),'')::numeric;
  if fee is null or fee < 0 then
    raise exception 'Les frais annuels de cette classe ne sont pas configurés. Contactez l’administration.';
  end if;

  select coalesce(sum(
    case when lower(translate(coalesce(p->>'motif',''),
      'éèêëàâäîïôöùûüç','eeeeaaaiioouuuc')) like '%scolarite%'
      then greatest(coalesce(nullif(p->>'amount','')::numeric,0),0) else 0 end
  ),0)
  into paid
  from jsonb_array_elements(coalesce(school_data->'payments','[]'::jsonb)) p
  where p->>'sid'=link.student_id;

  remaining := greatest(fee-paid,0);
  if remaining > 0 then
    raise exception 'Accès aux résultats suspendu : solde de scolarité restant de % FCFA.', remaining
      using errcode='42501';
  end if;

  selected_term := case when p_term in ('1','2','3') then p_term else null end;

  select coalesce(jsonb_agg(jsonb_build_object(
    'subject',g->>'subject',
    'note',nullif(g->>'note','')::numeric,
    'coef',coalesce(nullif(g->>'coef','')::numeric,1)
  ) order by g->>'subject'),'[]'::jsonb)
  into marks
  from jsonb_array_elements(coalesce(school_data->'grades','[]'::jsonb)) g
  where g->>'sid'=link.student_id
    and (selected_term is null or g->>'term'=selected_term);

  select case when sum(coalesce(nullif(g->>'coef','')::numeric,1))>0
    then sum(nullif(g->>'note','')::numeric*coalesce(nullif(g->>'coef','')::numeric,1))
      /sum(coalesce(nullif(g->>'coef','')::numeric,1)) end
  into avg
  from jsonb_array_elements(coalesce(school_data->'grades','[]'::jsonb)) g
  where g->>'sid'=link.student_id
    and (selected_term is null or g->>'term'=selected_term);

  return jsonb_build_object(
    'school',school_data->>'school',
    'student',pupil,
    'term',selected_term,
    'grades',marks,
    'average',avg,
    'school_year',extract(year from now())::int,
    'payment',jsonb_build_object('annual_fee',fee,'paid',paid,'remaining',remaining,'eligible',true)
  );
end;
$$;

revoke all on function public.edukongo_student_bulletin(text) from public, anon;
grant execute on function public.edukongo_student_bulletin(text) to authenticated;

-- Désactivation immédiate d'un compte : le directeur de l'école uniquement.
create or replace function public.edukongo_student_account_toggle(p_student_id text,p_enabled boolean)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare sid uuid;
begin
  select a.school_id into sid
  from public.edukongo_school_admins a
  where a.user_id=(select auth.uid())
  limit 1;
  if sid is null then raise exception 'Réservé au directeur' using errcode='42501'; end if;
  update public.edukongo_student_accounts
  set enabled=p_enabled
  where school_id=sid and student_id=p_student_id;
  if not found then raise exception 'Compte élève introuvable'; end if;
  return true;
end;
$$;
revoke all on function public.edukongo_student_account_toggle(text,boolean) from public, anon;
grant execute on function public.edukongo_student_account_toggle(text,boolean) to authenticated;

commit;
