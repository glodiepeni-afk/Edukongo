-- EduKongo : boîte de réception sécurisée des messages destinés à l'élève / parent.
-- À exécuter dans Supabase SQL Editor après EduKongo-Portail-Eleves.sql.
begin;

create or replace function public.edukongo_student_messages()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  link public.edukongo_student_accounts%rowtype;
  school_data jsonb;
  messages jsonb;
  marked jsonb;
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

  select s.data into school_data
  from public.edukongo_schools s where s.id=link.school_id;

  if school_data is null then raise exception 'École introuvable'; end if;

  select coalesce(jsonb_agg(m order by coalesce(m->>'createdAt',m->>'date') desc),'[]'::jsonb)
  into messages
  from jsonb_array_elements(coalesce(school_data->'parentMessages','[]'::jsonb)) m
  where m->>'sid'=link.student_id;

  -- La lecture est enregistrée uniquement pour les messages du compte authentifié.
  select coalesce(jsonb_agg(
    case when m->>'sid'=link.student_id and nullif(m->>'readAt','') is null
      then jsonb_set(m,'{readAt}',to_jsonb(now()::text),true)
      else m end
    order by coalesce(m->>'createdAt',m->>'date') desc
  ),'[]'::jsonb)
  into marked
  from jsonb_array_elements(coalesce(school_data->'parentMessages','[]'::jsonb)) m;

  update public.edukongo_schools
  set data=jsonb_set(data,'{parentMessages}',marked,true),
      version=version+1
  where id=link.school_id;

  return messages;
end;
$$;

revoke all on function public.edukongo_student_messages() from public, anon;
grant execute on function public.edukongo_student_messages() to authenticated;

commit;
