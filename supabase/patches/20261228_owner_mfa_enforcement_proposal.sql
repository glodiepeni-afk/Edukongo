-- EduKongo — proposition de renforcement MFA du compte propriétaire.
-- À appliquer uniquement après validation de l'écran TOTP et vérification en préproduction.
-- Aucun identifiant e-mail ni secret n'est codé en dur dans cette politique.

create or replace function public.edukongo_platform_owner_check()
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select
    coalesce((select auth.jwt()->>'aal'), 'aal1') = 'aal2'
    and exists (
      select 1
      from public.edukongo_platform_owners o
      join auth.users u on u.id = o.user_id
      where o.user_id = (select auth.uid())
        and u.email_confirmed_at is not null
    );
$function$;

-- Les événements du propriétaire restent journalisés en base,
-- mais son adresse personnelle n'est pas renvoyée dans sa propre console.
create or replace function public.edukongo_platform_owner_audit_list(p_limit integer default 50)
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  result jsonb;
begin
  if not public.edukongo_platform_owner_check() then
    raise exception 'Accès propriétaire refusé' using errcode='42501';
  end if;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc), '[]'::jsonb)
    into result
  from (
    select
      id,
      case
        when actor_id = (select auth.uid()) then 'Administrateur propriétaire'
        else actor_email
      end as actor_email,
      action,
      target_type,
      target_id,
      details,
      created_at
    from public.edukongo_platform_audit
    order by created_at desc
    limit greatest(1, least(coalesce(p_limit, 50), 200))
  ) x;

  return result;
end
$function$;

-- CREATE OR REPLACE conserve les ACL existantes des deux fonctions.
-- Les contrôles d'accès restent effectués côté serveur pour chaque RPC propriétaire.
