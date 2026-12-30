-- EduKongo : autoriser l'envoi d'une demande d'établissement sans confirmation e-mail.
-- Pré-requis indispensable :
-- Dans Supabase Dashboard > Authentication > Sign In / Providers > Email,
-- désactiver "Confirm email". Cette option n'est pas modifiable depuis le SQL.
-- La création du compte renverra alors une session immédiatement après inscription.
--
-- La validation du propriétaire reste obligatoire : cette fonction ne crée PAS
-- l'établissement et ne donne aucun accès scolaire. Seule la RPC propriétaire
-- edukongo_review_school(..., true) crée l'établissement et attribue son directeur.
-- À exécuter après vérification du compte propriétaire EduKongo.

begin;

create or replace function public.edukongo_request_school(p_name text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  rid uuid;
  n text := trim(coalesce(p_name, ''));
begin
  if uid is null then
    raise exception 'Connexion requise pour envoyer une demande.'
      using errcode = '42501';
  end if;

  if char_length(n) not between 3 and 120 then
    raise exception 'Le nom de l’établissement doit contenir entre 3 et 120 caractères.';
  end if;

  if exists (
    select 1
    from public.edukongo_schools s
    where lower(trim(s.name)) = lower(n)
  ) then
    raise exception 'Un établissement porte déjà ce nom.';
  end if;

  insert into public.edukongo_school_requests(name, requester)
  values (n, uid)
  on conflict do nothing
  returning id into rid;

  if rid is null then
    select r.id
      into rid
    from public.edukongo_school_requests r
    where r.requester = uid
      and lower(trim(r.name)) = lower(n)
      and r.status = 'pending';
  end if;

  if rid is null then
    raise exception 'Impossible d’enregistrer la demande. Veuillez réessayer.';
  end if;

  return rid;
end;
$$;

revoke all on function public.edukongo_request_school(text) from public, anon;
grant execute on function public.edukongo_request_school(text) to authenticated;

commit;
