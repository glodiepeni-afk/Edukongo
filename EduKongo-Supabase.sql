-- EduKongo : séparation des écoles dans Supabase.
-- À exécuter dans le SQL Editor d’un projet Supabase administré par votre organisation.
-- Les écoles et leurs administrateurs sont créés par un administrateur du projet.
begin;
create table if not exists public.edukongo_schools (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  data jsonb not null default '{"students":[],"attendance":{},"grades":[],"payments":[]}'::jsonb,
  version bigint not null default 0 check (version >= 0)
);
create table if not exists public.edukongo_school_admins (
  school_id uuid not null references public.edukongo_schools(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  primary key (school_id, user_id)
);
alter table public.edukongo_schools enable row level security;
alter table public.edukongo_school_admins enable row level security;
revoke all on public.edukongo_schools from anon, authenticated;
revoke all on public.edukongo_school_admins from anon, authenticated;
grant select on public.edukongo_school_admins to authenticated;
grant select on public.edukongo_schools to authenticated;
grant update (data, version) on public.edukongo_schools to authenticated;
drop policy if exists own_school_memberships on public.edukongo_school_admins;
create policy own_school_memberships on public.edukongo_school_admins
  for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists school_admin_read on public.edukongo_schools;
create policy school_admin_read on public.edukongo_schools
  for select to authenticated using (
    exists (select 1 from public.edukongo_school_admins a
      where a.school_id = edukongo_schools.id and a.user_id = (select auth.uid()))
  );
drop policy if exists school_admin_update on public.edukongo_schools;
create policy school_admin_update on public.edukongo_schools
  for update to authenticated using (
    exists (select 1 from public.edukongo_school_admins a
      where a.school_id = edukongo_schools.id and a.user_id = (select auth.uid()))
  ) with check (
    exists (select 1 from public.edukongo_school_admins a
      where a.school_id = edukongo_schools.id and a.user_id = (select auth.uid()))
  );
commit;

-- Mise en service
-- 1. Créer un utilisateur dans Authentication > Users et relever son UUID.
-- 2. Créer l’école dans le SQL Editor et relever son UUID :
-- insert into public.edukongo_schools(name) values ('Nom de l’école') returning id;
-- 3. Remplacer les deux UUID ci-dessous par les valeurs relevées :
-- insert into public.edukongo_school_admins(school_id, user_id)
-- values ('UUID_ECOLE', 'UUID_UTILISATEUR');
-- 4. Dans EduKongo, ouvrir Synchronisation et renseigner le projet, sa clé publique,
--    l’UUID de l’école et les identifiants de cet administrateur.
-- Répéter pour chaque école. Ne jamais mettre une clé service_role dans l’application.
-- Les comptes locaux du personnel ne donnent aucun accès direct au serveur.
-- Le JSON contient les données de toute l’école. Pour des droits fins par métier,
-- prévoir des tables séparées et des politiques spécifiques avant un déploiement large.
