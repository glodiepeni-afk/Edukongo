-- Verrou serveur des périodes clôturées.
-- Protège toutes les clôtures conservées, pas uniquement l'année courante.
-- Les notes sans année (format historique) restent protégées de façon conservatrice.
-- Les nouvelles notes explicitement datées sont protégées dans leur année de clôture.
create or replace function public.edukongo_guard_closures() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  old_c jsonb := coalesce(old.data #> '{schoolProfile,closures}', '{}'::jsonb);
  new_c jsonb := coalesce(new.data #> '{schoolProfile,closures}', '{}'::jsonb);
  k text;
  c jsonb;
  sid text;
  old_student jsonb;
  new_student jsonb;
  avant jsonb;
  apres jsonb;
begin
  if jsonb_typeof(old_c) <> 'object' or jsonb_typeof(new_c) <> 'object' then
    raise exception 'Configuration des clôtures invalide.';
  end if;

  -- Une clôture existante est immuable.
  for k, c in select key, value from jsonb_each(old_c) loop
    if new_c -> k is distinct from c then
      raise exception 'Une clôture ne peut être ni supprimée ni modifiée.';
    end if;

    -- Les élèves inscrits dans une clôture ne peuvent pas être supprimés
    -- ni déplacés dans une autre classe. Les autres champs personnels restent modifiables.
    if jsonb_typeof(c -> 'students') = 'array' then
      for sid in select jsonb_array_elements_text(c -> 'students') loop
        select elem.student into old_student
          from jsonb_array_elements(coalesce(old.data -> 'students', '[]'::jsonb)) as elem(student)
          where elem.student ->> 'id' = sid limit 1;
        select elem.student into new_student
          from jsonb_array_elements(coalesce(new.data -> 'students', '[]'::jsonb)) as elem(student)
          where elem.student ->> 'id' = sid limit 1;
        if old_student is null or new_student is null then
          raise exception 'Élève d’une période clôturée : suppression interdite.';
        end if;
        if old_student ->> 'cls' is distinct from new_student ->> 'cls' then
          raise exception 'Élève d’une période clôturée : changement de classe interdit.';
        end if;
      end loop;
    end if;

    -- Le format historique des notes ne contient pas d'année scolaire.
    -- Protéger toutes les lignes de cet élève pour ce trimestre évite
    -- qu'une clôture ancienne perde sa protection par simple changement d'année.
    select coalesce(jsonb_agg(g order by g), '[]'::jsonb) into avant
      from jsonb_array_elements(coalesce(old.data -> 'grades', '[]'::jsonb)) g
      where g ->> 'term' = split_part(k, '|', 3)
        and (g ->> 'schoolYear' is null or g ->> 'schoolYear' = split_part(k, '|', 1))
        and (c -> 'students') ? (g ->> 'sid');
    select coalesce(jsonb_agg(g order by g), '[]'::jsonb) into apres
      from jsonb_array_elements(coalesce(new.data -> 'grades', '[]'::jsonb)) g
      where g ->> 'term' = split_part(k, '|', 3)
        and (g ->> 'schoolYear' is null or g ->> 'schoolYear' = split_part(k, '|', 1))
        and (c -> 'students') ? (g ->> 'sid');
    raise notice 'OK DEBUG clôture=% année=% avant=% après=%', k, split_part(k, '|', 1), avant, apres;
    if avant is distinct from apres then
      raise exception 'Période clôturée : les notes ne peuvent plus être modifiées.';
    end if;
  end loop;

  -- Seul un administrateur de l'école peut ajouter une nouvelle clôture.
  if new_c <> old_c and not exists (
    select 1 from public.edukongo_school_admins a
    where a.school_id = new.id and a.user_id = auth.uid()
  ) then
    raise exception 'Seul le Directeur peut clôturer une période.';
  end if;

  return new;
end $$;

drop trigger if exists edukongo_guard_closures on public.edukongo_schools;
create trigger edukongo_guard_closures
before update of data on public.edukongo_schools
for each row execute function public.edukongo_guard_closures();
