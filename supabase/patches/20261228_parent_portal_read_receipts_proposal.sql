-- EduKongo — proposition additive : accès parent/élève et accusés de lecture individuels.
-- À valider en PostgreSQL isolé puis en préproduction. Ne pas appliquer directement en production.

create table if not exists public.edukongo_message_read_receipts (
  school_id uuid not null references public.edukongo_schools(id) on delete cascade,
  student_id text not null,
  message_id text not null,
  recipient_user_id uuid not null references auth.users(id) on delete cascade,
  recipient_type text not null check (recipient_type in ('parent','student')),
  read_at timestamptz not null default now(),
  primary key (school_id,student_id,message_id,recipient_user_id,recipient_type)
);

create index if not exists edukongo_message_read_receipts_recipient_idx
  on public.edukongo_message_read_receipts(recipient_user_id,recipient_type,school_id,student_id);

alter table public.edukongo_message_read_receipts enable row level security;
revoke all on table public.edukongo_message_read_receipts from public, anon, authenticated;

-- La liste parent renvoie une ligne neutre lorsque le compte existe mais qu'aucun
-- dossier n'est consultable : le client ne confond plus un parent avec un élève.
-- Les détails de l'enfant ne sont renvoyés que si le lien est actif et l'école autorisée.
create or replace function public.edukongo_parent_portal_children()
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  uid uuid := (select auth.uid());
  parent_enabled boolean;
  link_count integer;
  result jsonb;
begin
  if uid is null then
    raise exception 'Connexion requise' using errcode='42501';
  end if;

  select a.enabled into parent_enabled
  from public.edukongo_parent_accounts a
  where a.user_id=uid;

  if not found then
    return '[]'::jsonb;
  end if;
  if parent_enabled is not true then
    return jsonb_build_array(jsonb_build_object(
      'access_allowed',false,
      'access_message','Votre compte parent est désactivé. Contactez l’établissement.'
    ));
  end if;

  select count(*)::integer into link_count
  from public.edukongo_parent_student_links l
  where l.parent_user_id=uid and l.enabled=true;

  if link_count=0 then
    return jsonb_build_array(jsonb_build_object(
      'no_link',true,
      'access_allowed',false,
      'access_message','Aucun enfant actif n’est encore associé à ce compte parent.'
    ));
  end if;

  select coalesce(jsonb_agg(
    case
      when coalesce((public.edukongo_school_access_check(l.school_id)->>'allowed')::boolean,false)
        and pupil.value is not null
      then jsonb_build_object(
        'school_id',l.school_id,
        'school',s.data->>'school',
        'student_id',l.student_id,
        'student',jsonb_build_object(
          'name',coalesce(pupil.value->>'name',pupil.value->>'nom'),
          'cls',pupil.value->>'cls'
        ),
        'access_allowed',true
      )
      else jsonb_build_object(
        'school_id',l.school_id,
        'access_allowed',false,
        'access_message',case
          when pupil.value is null then 'Le dossier de cet élève est momentanément indisponible.'
          else 'L’accès à cet établissement est suspendu. Contactez son administration.'
        end
      )
    end
    order by s.data->>'school',coalesce(pupil.value->>'name',pupil.value->>'nom')
  ),'[]'::jsonb)
  into result
  from public.edukongo_parent_student_links l
  join public.edukongo_schools s on s.id=l.school_id
  left join lateral (
    select e.value
    from jsonb_array_elements(coalesce(s.data->'students','[]'::jsonb)) e(value)
    where e.value->>'id'=l.student_id
    limit 1
  ) pupil on true
  where l.parent_user_id=uid and l.enabled=true;

  return result;
end
$function$;

-- Le dossier parent continue de vérifier le lien actif et l'abonnement.
-- Les lectures sont enregistrées par utilisateur, sans réécrire le JSON de l'école
-- ni incrémenter sa version pour une simple consultation.
create or replace function public.edukongo_parent_dossier(
  p_school_id uuid,
  p_student_id text,
  p_term text default null
)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  uid uuid := (select auth.uid());
  d jsonb;
  p jsonb;
  fee numeric;
  paid numeric;
  due numeric;
  marks jsonb;
  avg numeric;
  msgs jsonb;
begin
  if uid is null then
    raise exception 'Connexion requise' using errcode='42501';
  end if;

  if not exists (
    select 1
    from public.edukongo_parent_student_links l
    join public.edukongo_parent_accounts a
      on a.user_id=l.parent_user_id and a.enabled=true
    where l.school_id=p_school_id
      and l.student_id=p_student_id
      and l.parent_user_id=uid
      and l.enabled=true
  ) then
    raise exception 'Accès refusé' using errcode='42501';
  end if;

  if not coalesce(
    (public.edukongo_school_access_check(p_school_id)->>'allowed')::boolean,
    false
  ) then
    raise exception 'Établissement bloqué : abonnement requis pour accéder au portail parent.'
      using errcode='42501';
  end if;

  select s.data into d
  from public.edukongo_schools s
  where s.id=p_school_id;

  if d is null then raise exception 'École introuvable'; end if;

  select e.value into p
  from jsonb_array_elements(coalesce(d->'students','[]'::jsonb)) e(value)
  where e.value->>'id'=p_student_id
  limit 1;

  if p is null then raise exception 'Dossier élève introuvable'; end if;

  fee:=nullif(d->'schoolProfile'->'fees'->>(p->>'cls'),'')::numeric;

  select coalesce(sum(
    case
      when lower(translate(
        coalesce(x->>'motif',''),
        'éèêëàâäîïôöùûüçÉÈÊËÀÂÄÎÏÔÖÙÛÜÇ',
        'eeeeaaaiioouuucEEEEAAAIIOOUUUC'
      )) like '%scolarite%'
      then greatest(coalesce(nullif(x->>'amount','')::numeric,0),0)
      else 0
    end
  ),0) into paid
  from jsonb_array_elements(coalesce(d->'payments','[]'::jsonb)) x
  where x->>'sid'=p_student_id;

  due:=case when fee is null then null else greatest(fee-paid,0) end;

  if fee is null or fee<0 then
    marks:=null;
    avg:=null;
  elsif due=0 then
    select
      coalesce(jsonb_agg(g order by g->>'subject'),'[]'::jsonb),
      sum(nullif(g->>'note','')::numeric*coalesce(nullif(g->>'coef','')::numeric,1))
        / nullif(sum(coalesce(nullif(g->>'coef','')::numeric,1))
          filter (where nullif(g->>'note','') is not null),0)
    into marks,avg
    from jsonb_array_elements(coalesce(d->'grades','[]'::jsonb)) g
    where g->>'sid'=p_student_id
      and (p_term is null or p_term='' or g->>'term'=p_term);
  else
    marks:=null;
    avg:=null;
  end if;

  insert into public.edukongo_message_read_receipts(
    school_id,student_id,message_id,recipient_user_id,recipient_type
  )
  select p_school_id,p_student_id,
    coalesce(nullif(m->>'id',''),'legacy:'||pg_catalog.md5(m::text)),
    uid,'parent'
  from jsonb_array_elements(coalesce(d->'parentMessages','[]'::jsonb)) m
  where m->>'sid'=p_student_id
  on conflict do nothing;

  select coalesce(jsonb_agg(
    m||jsonb_build_object('readAt',r.read_at)
    order by coalesce(m->>'createdAt',m->>'date') desc
  ),'[]'::jsonb)
  into msgs
  from jsonb_array_elements(coalesce(d->'parentMessages','[]'::jsonb)) m
  left join public.edukongo_message_read_receipts r
    on r.school_id=p_school_id
   and r.student_id=p_student_id
   and r.message_id=coalesce(nullif(m->>'id',''),'legacy:'||pg_catalog.md5(m::text))
   and r.recipient_user_id=uid
   and r.recipient_type='parent'
  where m->>'sid'=p_student_id;

  return jsonb_build_object(
    'school',d->>'school',
    'school_year',extract(year from now())::int,
    'student',p-'potential',
    'grades',marks,
    'average',avg,
    'payment',jsonb_build_object('annual_fee',fee,'paid',paid,'remaining',due),
    'payments',(
      select coalesce(jsonb_agg(jsonb_build_object(
        'no',x->>'no','date',x->>'date','amount',x->>'amount','motif',x->>'motif'
      )),'[]'::jsonb)
      from jsonb_array_elements(coalesce(d->'payments','[]'::jsonb)) x
      where x->>'sid'=p_student_id
    ),
    'absence_dates',(
      select coalesce(jsonb_agg(x.key order by x.key desc),'[]'::jsonb)
      from jsonb_each(coalesce(d->'attendance','{}'::jsonb)) x
      where x.value->>p_student_id='false'
    ),
    'incidents',(
      select coalesce(jsonb_agg(x-'sid'-'id'),'[]'::jsonb)
      from jsonb_array_elements(coalesce(d->'incidents','[]'::jsonb)) x
      where x->>'sid'=p_student_id
    ),
    'timetable',coalesce(d->'schoolProfile'->'timetable'->(p->>'cls'),'[]'::jsonb),
    'messages',msgs
  );
end
$function$;

-- La consultation des messages côté élève suit les mêmes règles d'abonnement
-- et possède ses propres accusés de lecture.
create or replace function public.edukongo_student_messages()
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  uid uuid := (select auth.uid());
  link public.edukongo_student_accounts%rowtype;
  school_data jsonb;
  messages jsonb;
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

  if not coalesce(
    (public.edukongo_school_access_check(link.school_id)->>'allowed')::boolean,
    false
  ) then
    raise exception 'Établissement bloqué : abonnement requis pour accéder aux messages élève.'
      using errcode='42501';
  end if;

  select s.data into school_data
  from public.edukongo_schools s
  where s.id=link.school_id;

  if school_data is null then raise exception 'École introuvable'; end if;

  insert into public.edukongo_message_read_receipts(
    school_id,student_id,message_id,recipient_user_id,recipient_type
  )
  select link.school_id,link.student_id,
    coalesce(nullif(m->>'id',''),'legacy:'||pg_catalog.md5(m::text)),
    uid,'student'
  from jsonb_array_elements(coalesce(school_data->'studentMessages','[]'::jsonb)) m
  where m->>'sid'=link.student_id
  on conflict do nothing;

  select coalesce(jsonb_agg(
    m||jsonb_build_object('readAt',r.read_at)
    order by coalesce(m->>'createdAt',m->>'date') desc
  ),'[]'::jsonb)
  into messages
  from jsonb_array_elements(coalesce(school_data->'studentMessages','[]'::jsonb)) m
  left join public.edukongo_message_read_receipts r
    on r.school_id=link.school_id
   and r.student_id=link.student_id
   and r.message_id=coalesce(nullif(m->>'id',''),'legacy:'||pg_catalog.md5(m::text))
   and r.recipient_user_id=uid
   and r.recipient_type='student'
  where m->>'sid'=link.student_id;

  return messages;
end
$function$;

revoke all on function public.edukongo_parent_portal_children() from public, anon;
grant execute on function public.edukongo_parent_portal_children() to authenticated;

revoke all on function public.edukongo_parent_dossier(uuid,text,text) from public, anon;
grant execute on function public.edukongo_parent_dossier(uuid,text,text) to authenticated;

-- This RPC remains server-only until a separate student-message authoring and
-- publication flow exists. Parent-only remarks are never exposed to students.
revoke all on function public.edukongo_student_messages() from public, anon, authenticated;

notify pgrst, 'reload schema';
