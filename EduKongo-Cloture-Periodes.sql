-- Verrou serveur des périodes clôturées. Relançable. À appliquer après accord.
create or replace function public.edukongo_guard_closures() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  old_c jsonb := coalesce(old.data #> '{schoolProfile,closures}', '{}');
  new_c jsonb := coalesce(new.data #> '{schoolProfile,closures}', '{}');
  annee int := extract(year from now())::int - (extract(month from now()) < 9)::int;
  k text; c jsonb; avant jsonb; apres jsonb;
begin
  for k, c in select * from jsonb_each(old_c) loop
    if new_c -> k is distinct from c then
      raise exception 'Une clôture ne peut être ni supprimée ni modifiée.';
    end if;
    continue when split_part(k, '|', 1) <> (annee::text || '-' || (annee + 1)::text);
    select coalesce(jsonb_agg(g order by g), '[]') into avant from jsonb_array_elements(coalesce(old.data->'grades','[]')) g
      where g->>'term' = split_part(k,'|',3) and (c->'students') ? (g->>'sid');
    select coalesce(jsonb_agg(g order by g), '[]') into apres from jsonb_array_elements(coalesce(new.data->'grades','[]')) g
      where g->>'term' = split_part(k,'|',3) and (c->'students') ? (g->>'sid');
    if avant <> apres then
      raise exception 'Période clôturée : les notes ne peuvent plus être modifiées.';
    end if;
  end loop;
  if new_c <> old_c and not exists (select 1 from public.edukongo_school_admins a where a.school_id = new.id and a.user_id = auth.uid()) then
    raise exception 'Seul le Directeur peut clôturer une période.';
  end if;
  return new;
end $$;
drop trigger if exists edukongo_guard_closures on public.edukongo_schools;
create trigger edukongo_guard_closures before update of data on public.edukongo_schools
  for each row execute function public.edukongo_guard_closures();
