-- EduKongo — Connexion centralisée des directeurs
-- La fonction utilise les politiques RLS existantes sur edukongo_school_admins
-- et edukongo_schools : elle ne retourne que les écoles de l'utilisateur connecté.

create or replace function public.edukongo_my_school_admin_schools()
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', s.id,
        'name', s.name,
        'data', s.data,
        'version', s.version
      ) order by s.name
    ),
    '[]'::jsonb
  )
  from public.edukongo_school_admins a
  join public.edukongo_schools s on s.id = a.school_id
  where a.user_id = (select auth.uid());
$$;

revoke all on function public.edukongo_my_school_admin_schools() from public, anon;
grant execute on function public.edukongo_my_school_admin_schools() to authenticated;
