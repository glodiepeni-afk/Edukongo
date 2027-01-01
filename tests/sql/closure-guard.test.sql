\set ON_ERROR_STOP on
\i tests/sql/stubs.sql
\i EduKongo-Supabase.sql
\i EduKongo-Equipe.sql
\i EduKongo-Cloture-Periodes.sql
insert into auth.users(id,email) values ('00000000-0000-0000-0000-00000000000d','d@t'),('00000000-0000-0000-0000-00000000000e','e@t');
select extract(year from now())::int - (extract(month from now())<9)::int as y \gset
select (:y || '-' || (:y+1) || '|A|1') as k \gset
insert into public.edukongo_schools(id,name,data) select i::uuid,'Test','{"students":[],"attendance":{},"payments":[],"grades":[{"sid":"s","term":"1","composition":10}],"schoolProfile":{}}'
  from unnest(array['10000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000002']) i;
insert into public.edukongo_school_admins values ('10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-00000000000d');
insert into public.edukongo_staff(school_id,user_id,staff_role) values ('10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-00000000000e','Enseignant');
-- Chaque résultat est compté ; un refus doit avoir la cause attendue.
create sequence public.passed;
create sequence public.failed;
grant usage, select on sequence public.passed, public.failed to authenticated;
create function public.expect(label text, allowed boolean, q text, reason text default '') returns void language plpgsql as $$
declare n int := 0; msg text := ''; good boolean;
begin
  begin execute q; get diagnostics n = row_count; exception when others then msg := sqlerrm; end;
  good := case when allowed then n > 0 and msg = ''
               when reason = '' then n = 0 and msg = ''
               else position(reason in msg) > 0 end;
  perform nextval(case when good then 'public.passed' else 'public.failed' end::regclass);
  raise notice '% : % %', case when good then 'OK    ' else 'ECHEC ' end, label, msg;
end $$;
create function public.w(patch text) returns text language sql as $$
 select format('select public.edukongo_staff_write(%L,(select (public.edukongo_staff_read(%L)->>''version'')::bigint),%L::jsonb)',
   '10000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001',patch) $$;
select set_config('t.k', :'k', false);
set role authenticated;
set t.uid='00000000-0000-0000-0000-00000000000e';
select public.expect('enseignant : note avant clôture', true, public.w('{"grades":[{"sid":"s","term":"1","composition":11}]}'));
select public.expect('enseignant : clôturer', false, public.w('{"schoolProfile":{"closures":{}}}'), 'Champ interdit');
set t.uid='00000000-0000-0000-0000-00000000000d';
select public.expect('directeur : clôturer', true, format($q$update public.edukongo_schools set data=jsonb_set(data,'{schoolProfile,closures}',%L) where id='10000000-0000-0000-0000-000000000001'$q$, jsonb_build_object(current_setting('t.k'),'{"students":["s"]}'::jsonb)));
select public.expect('directeur : supprimer la clôture', false, $q$update public.edukongo_schools set data=data #- '{schoolProfile,closures}' where id='10000000-0000-0000-0000-000000000001'$q$, 'ni supprimée ni modifiée');
select public.expect('directeur : modifier la clôture', false, $q$update public.edukongo_schools set data=jsonb_set(data,'{schoolProfile,closures}','{}') where id='10000000-0000-0000-0000-000000000001'$q$, 'ni supprimée ni modifiée');
select public.expect('directeur : modifier une note clôturée', false, $q$update public.edukongo_schools set data=jsonb_set(data,'{grades,0,composition}','20') where id='10000000-0000-0000-0000-000000000001'$q$, 'Période clôturée');
select public.expect('directeur : autre établissement', false, $q$update public.edukongo_schools set data=data where id='20000000-0000-0000-0000-000000000002'$q$);
select public.expect('directeur : supprimer la ligne école', false, $q$delete from public.edukongo_schools$q$, 'permission denied');
set t.uid='00000000-0000-0000-0000-00000000000e';
select public.expect('enseignant : modifier une note clôturée', false, public.w('{"grades":[{"sid":"s","term":"1","composition":20}]}'), 'Période clôturée');
select public.expect('enseignant : effacer les notes', false, public.w('{"grades":[]}'), 'Période clôturée');
select public.expect('enseignant : présence après clôture', true, public.w('{"attendance":{"j":{"s":true}}}'));
select public.expect('enseignant : période ouverte', true, public.w('{"grades":[{"sid":"s","term":"1","composition":11},{"sid":"s","term":"2","composition":9}]}'));
reset role;
do $$
declare ok bigint := (select case when is_called then last_value else 0 end from public.passed);
        ko bigint := (select case when is_called then last_value else 0 end from public.failed);
begin
  if ko <> 0 or ok <> 12 then raise exception 'Tests SQL en échec : % réussis sur 12, % incorrects', ok, ko; end if;
  raise notice 'OK     : 12 scénarios validés sur 12';
end $$;
