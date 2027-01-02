\set ON_ERROR_STOP on
\i tests/sql/stubs.sql
\i EduKongo-Supabase.sql
\i EduKongo-Equipe.sql
\i EduKongo-Affectations-Enseignants.sql
\i EduKongo-Directeur-Etudes.sql
\i EduKongo-Caisse-Securisee.sql

insert into auth.users(id,email) values
 ('00000000-0000-0000-0000-0000000000c1','cashier-a@test.invalid'),
 ('00000000-0000-0000-0000-0000000000c2','cashier-b@test.invalid');
insert into public.edukongo_schools(id,name,data) values
 ('10000000-0000-0000-0000-0000000000c1','École concurrence',
  '{"students":[{"id":"student-a","name":"Élève A","cls":"A"},{"id":"student-b","name":"Élève B","cls":"A"}],"payments":[]}');
insert into public.edukongo_staff(school_id,user_id,staff_role) values
 ('10000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-0000000000c1','Caissier'),
 ('10000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-0000000000c2','Caissier');

create function public.test_pause_payment_update()
returns trigger language plpgsql as $pause$
begin
  if coalesce(old.data->'payments','[]'::jsonb) is distinct from coalesce(new.data->'payments','[]'::jsonb) then
    perform pg_sleep(0.8);
  end if;
  return new;
end $pause$;
create trigger test_pause_payment_update
before update on public.edukongo_schools
for each row execute function public.test_pause_payment_update();
