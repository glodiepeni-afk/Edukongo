\set ON_ERROR_STOP on
\i tests/sql/stubs.sql
\i EduKongo-Supabase.sql
\i EduKongo-Equipe.sql
\i EduKongo-Cloture-Periodes.sql
\i EduKongo-Affectations-Enseignants.sql
\i EduKongo-Directeur-Etudes.sql
\i EduKongo-Caisse-Securisee.sql

insert into auth.users(id,email) values
 ('00000000-0000-0000-0000-0000000000d1','direction@test.invalid'),
 ('00000000-0000-0000-0000-0000000000e1','prof@test.invalid'),
 ('00000000-0000-0000-0000-0000000000e2','autre-prof@test.invalid'),
 ('00000000-0000-0000-0000-0000000000e3','etudes@test.invalid'),
 ('00000000-0000-0000-0000-0000000000e4','surveillant@test.invalid'),
 ('00000000-0000-0000-0000-0000000000e5','caissier@test.invalid'),
 ('00000000-0000-0000-0000-0000000000e6','secretaire@test.invalid');

insert into public.edukongo_schools(id,name,data) values
 ('10000000-0000-0000-0000-0000000000a1','École test',
  '{"students":[
     {"id":"a1","name":"Élève A1","cls":"A","birthDate":"2008-04-12","guardianPhone":"donnée-privée-test"},
     {"id":"a2","name":"Élève A2","cls":"A"},
     {"id":"b1","name":"Élève B1","cls":"B"}],
    "subjects":{"A":["Mathématiques","Français"],"B":["Mathématiques"]},
    "teachers":{"A|Mathématiques":"Prof A","A|Français":"Prof B"},
    "grades":[
      {"sid":"a1","subject":"Mathématiques","term":"1","note":10},
      {"sid":"a1","subject":"Français","term":"1","note":11},
      {"sid":"a2","subject":"Mathématiques","term":"1","note":12},
      {"sid":"b1","subject":"Mathématiques","term":"1","note":13}],
    "attendance":{"2026-01-01":{"a1":true,"a2":false,"b1":true}},
    "subjectAttendance":{
      "2026-01-01|A|Mathématiques":{"a1":true,"a2":false},
      "2026-01-01|A|Français":{"a1":false},
      "2026-01-01|B|Mathématiques":{"b1":true}},
    "payments":[{"id":"payment-existing","sid":"a2","amount":100,"date":"2026-01-01","no":1}],"schoolProfile":{}}');

insert into public.edukongo_school_admins(school_id,user_id) values
 ('10000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000d1');
insert into public.edukongo_staff(school_id,user_id,staff_role) values
 ('10000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000e1','Enseignant'),
 ('10000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000e2','Enseignant'),
 ('10000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000e3','Directeur des études'),
 ('10000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000e4','Surveillant'),
 ('10000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000e5','Caissier'),
 ('10000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000e6','Secrétaire');

create function public.test_school_data() returns jsonb
language sql security definer set search_path='' as $test$
  select s.data from public.edukongo_schools s
  where s.id='10000000-0000-0000-0000-0000000000a1'
$test$;
grant execute on function public.test_school_data() to authenticated;

set role authenticated;
select set_config('t.uid','00000000-0000-0000-0000-0000000000d1',false);
select public.edukongo_teacher_assignment_manage(
 '10000000-0000-0000-0000-0000000000a1','prof@test.invalid','A','Mathématiques',true);

do $$
declare failed boolean:=false;
begin
  begin
    perform public.edukongo_teacher_assignment_manage(
      '10000000-0000-0000-0000-0000000000a1','prof@test.invalid','Classe inconnue','Physique',true);
  exception when others then failed:=true; end;
  if not failed then raise exception 'ECHEC : matière inexistante acceptée'; end if;
  failed:=false;
  begin
    perform public.edukongo_teacher_assignment_manage(
      '10000000-0000-0000-0000-0000000000a1','prof@test.invalid','A','Physique',true);
  exception when others then failed:=true; end;
  if not failed then raise exception 'ECHEC : matière absente du catalogue acceptée'; end if;
end; $$;

select set_config('t.uid','00000000-0000-0000-0000-0000000000e3',false);
do $studies$
declare snap jsonb; denied boolean:=false; assignments jsonb;
begin
  snap:=public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1');
  if snap->>'role'<>'Directeur des études' then
    raise exception 'ECHEC : rôle directeur des études non reconnu';
  end if;
  if jsonb_array_length(snap->'data'->'students')<>3
     or jsonb_array_length(snap->'data'->'grades')<>4 then
    raise exception 'ECHEC : vue pédagogique incomplète ou trop restreinte';
  end if;
  if snap->'data' ? 'payments' and jsonb_array_length(snap->'data'->'payments')<>0 then
    raise exception 'ECHEC : données financières exposées au directeur des études';
  end if;
  if (snap->'data'->'students'->0) ? 'guardianPhone'
     or (snap->'data'->'students'->0) ? 'birthDate' then
    raise exception 'ECHEC : donnée personnelle non nécessaire exposée au directeur des études';
  end if;
  assignments:=public.edukongo_teacher_assignments_list('10000000-0000-0000-0000-0000000000a1');
  if jsonb_array_length(assignments)<>1 then
    raise exception 'ECHEC : le directeur des études ne voit pas l’affectation déjà créée';
  end if;
  perform public.edukongo_teacher_assignment_manage(
    '10000000-0000-0000-0000-0000000000a1','prof@test.invalid','A','Mathématiques',true);
  assignments:=public.edukongo_teacher_assignments_list('10000000-0000-0000-0000-0000000000a1');
  if jsonb_array_length(assignments)<>1 then
    raise exception 'ECHEC : le directeur des études ne peut pas gérer les affectations';
  end if;
  denied:=false;
  begin
    perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',1,
      '{"grades":[{"sid":"a1","subject":"Mathématiques","term":"1","note":18}]}');
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'ECHEC : écriture des notes autorisée au directeur des études'; end if;
  denied:=false;
  begin
    perform public.edukongo_staff_manage(
      '10000000-0000-0000-0000-0000000000a1','autre-prof@test.invalid','Caissier');
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'ECHEC : administration du personnel autorisée au directeur des études'; end if;
end; $studies$;

select set_config('t.uid','00000000-0000-0000-0000-0000000000e1',false);

do $scope$
declare snap jsonb; v bigint; result jsonb; denied boolean:=false; self_scope jsonb;
begin
  self_scope:=public.edukongo_teacher_assignments_self('10000000-0000-0000-0000-0000000000a1');
  if jsonb_array_length(self_scope)<>1 or self_scope->0->>'subject'<>'Mathématiques' then
    raise exception 'ECHEC : l’enseignant ne reçoit pas uniquement ses affectations';
  end if;
  denied:=false;
  begin perform public.edukongo_teacher_assignments_list('10000000-0000-0000-0000-0000000000a1');
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'ECHEC : la liste de gestion est accessible à un enseignant'; end if;
  denied:=false;
  begin perform count(*) from public.edukongo_teacher_assignments;
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'ECHEC : lecture directe des affectations autorisée'; end if;
  snap:=public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1');
  if jsonb_array_length(snap->'data'->'students')<>2 then raise exception 'ECHEC : élèves hors classe ou manquants'; end if;
  if (snap->'data'->'students'->0) ? 'guardianPhone' then
    raise exception 'ECHEC : téléphone du responsable légal exposé à l’enseignant';
  end if;
  if jsonb_array_length(snap->'data'->'grades')<>2 then raise exception 'ECHEC : notes hors matière ou manquantes'; end if;
  if (snap->'data'->'attendance'->'2026-01-01') ? 'b1' then raise exception 'ECHEC : présence autre classe visible'; end if;
  if (select count(*) from jsonb_object_keys(snap->'data'->'subjectAttendance'))<>1
     or not ((snap->'data'->'subjectAttendance'->'2026-01-01|A|Mathématiques') ? 'a1')
  then raise exception 'ECHEC : présence d’une autre matière visible'; end if;

  v:=(snap->>'version')::bigint;
  begin
    perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',v,
      '{"grades":[{"sid":"a1","subject":"Français","note":19}]}');
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'ECHEC : écriture dans une matière non affectée acceptée'; end if;

  denied:=false;
  begin
    perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',v,
      '{"grades":[{"sid":"b1","subject":"Mathématiques","note":19}]}');
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'ECHEC : écriture dans une classe non affectée acceptée'; end if;

  denied:=false;
  begin
    perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',v,
      '{"subjectAttendance":{"2026-01-01|A|Français":{"a1":true}}}');
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'ECHEC : présence dans une matière non affectée acceptée'; end if;

  denied:=false;
  begin
    perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',v,
      '{"subjects":{"A":["Autre"]}}');
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'ECHEC : modification du catalogue des matières acceptée'; end if;

  v:=(public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint;
  result:=public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',v,
    '{"grades":[{"sid":"a1","subject":"Mathématiques","term":"1","note":15},{"sid":"a2","subject":"Mathématiques","term":"1","note":16}],
      "attendance":{"2026-01-02":{"a1":true,"a2":true}},
      "subjectAttendance":{"2026-01-02|A|Mathématiques":{"a1":true,"a2":true}}}');
  if jsonb_array_length(result->'data'->'grades')<>2 then raise exception 'ECHEC : la réponse expose des notes hors affectation'; end if;
  if (select count(*) from jsonb_array_elements(
      public.test_school_data()->'grades') g)<>4
  then raise exception 'ECHEC : les notes des autres matières/classes ont été supprimées'; end if;

  denied:=false;
  begin
    perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',
      (public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint,
      '{"attendance":{"2026-01-03":{"b1":true}}}');
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'ECHEC : présence d’une autre classe acceptée'; end if;
end; $scope$;

select set_config('t.uid','00000000-0000-0000-0000-0000000000d1',false);
select public.edukongo_teacher_assignment_manage(
 '10000000-0000-0000-0000-0000000000a1','prof@test.invalid','A','Mathématiques',false);
select set_config('t.uid','00000000-0000-0000-0000-0000000000e1',false);

do $$
declare snap jsonb; denied boolean:=false;
begin
  snap:=public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1');
  if jsonb_array_length(public.edukongo_teacher_assignments_self('10000000-0000-0000-0000-0000000000a1'))<>0 then
    raise exception 'ECHEC : affectation personnelle encore active après révocation';
  end if;
  if jsonb_array_length(snap->'data'->'students')<>0 then raise exception 'ECHEC : accès conservé après révocation'; end if;
  begin
    perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',
      (snap->>'version')::bigint,'{"grades":[]}');
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'ECHEC : écriture permise après révocation'; end if;
end $$;

select set_config('t.uid','00000000-0000-0000-0000-0000000000e2',false);
do $unassigned$
declare snap jsonb;
begin
  snap:=public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1');
  if jsonb_array_length(snap->'data'->'students')<>0
     or jsonb_array_length(public.edukongo_teacher_assignments_self('10000000-0000-0000-0000-0000000000a1'))<>0
  then raise exception 'ECHEC : un compte sans affectation reçoit des données'; end if;
end; $unassigned$;

select set_config('t.uid','00000000-0000-0000-0000-0000000000d1',false);
select public.edukongo_teacher_assignment_manage(
 '10000000-0000-0000-0000-0000000000a1','autre-prof@test.invalid','B','Mathématiques',true);
select public.edukongo_staff_manage(
 '10000000-0000-0000-0000-0000000000a1','autre-prof@test.invalid','Caissier');
select public.edukongo_staff_manage(
 '10000000-0000-0000-0000-0000000000a1','autre-prof@test.invalid','Enseignant');
select set_config('t.uid','00000000-0000-0000-0000-0000000000e2',false);
do $rolechange$
declare snap jsonb;
begin
  snap:=public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1');
  if jsonb_array_length(snap->'data'->'students')<>0 then
    raise exception 'ECHEC : une ancienne affectation a été réactivée après changement de rôle';
  end if;
end; $rolechange$;

-- Le retrait complet d'un membre du personnel révoque aussi ses affectations.
select set_config('t.uid','00000000-0000-0000-0000-0000000000d1',false);
select public.edukongo_teacher_assignment_manage(
 '10000000-0000-0000-0000-0000000000a1','autre-prof@test.invalid','B','Mathématiques',true);
select public.edukongo_staff_manage(
 '10000000-0000-0000-0000-0000000000a1','autre-prof@test.invalid',null);
do $staffdelete$
declare rows jsonb;
begin
  rows:=public.edukongo_teacher_assignments_list('10000000-0000-0000-0000-0000000000a1');
  if exists (
    select 1 from jsonb_array_elements(rows) a
    where a->>'class'='B' and a->>'subject'='Mathématiques' and (a->>'active')::boolean
  ) then
    raise exception 'ECHEC : une affectation reste active après suppression du compte personnel';
  end if;
end; $staffdelete$;

select set_config('t.uid','00000000-0000-0000-0000-0000000000e4',false);
do $surveillant$
declare snap jsonb;
begin
  snap:=public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1');
  if snap->>'role'<>'Surveillant' or jsonb_array_length(snap->'data'->'students')<>3 then
    raise exception 'ECHEC : vue de surveillance incorrecte';
  end if;
  if (snap->'data'->'students'->0) ? 'guardianPhone'
     or jsonb_array_length(snap->'data'->'grades')<>0 then
    raise exception 'ECHEC : données privées ou notes exposées au surveillant';
  end if;
end; $surveillant$;

select set_config('t.uid','00000000-0000-0000-0000-0000000000e5',false);
do $cashier$
declare snap jsonb;
begin
  snap:=public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1');
  if snap->>'role'<>'Caissier' or jsonb_array_length(snap->'data'->'students')<>3 then
    raise exception 'ECHEC : vue de caisse incorrecte';
  end if;
  if (snap->'data'->'students'->0) ? 'guardianPhone'
     or jsonb_array_length(snap->'data'->'grades')<>0 then
    raise exception 'ECHEC : données privées ou notes exposées au caissier';
  end if;
end; $cashier$;

select set_config('t.uid','00000000-0000-0000-0000-0000000000e6',false);
do $secretary$
declare snap jsonb;
begin
  snap:=public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1');
  if snap->>'role'<>'Secrétaire'
     or not ((snap->'data'->'students'->0) ? 'guardianPhone') then
    raise exception 'ECHEC : les informations d’inscription ne sont pas disponibles au secrétariat';
  end if;
end; $secretary$;

-- Vérifie que les autres rôles ne peuvent pas écrire dans les domaines voisins.
select set_config('t.uid','00000000-0000-0000-0000-0000000000e4',false);
do $surveillant_write$
declare v bigint; denied boolean:=false;
begin
  v:=(public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint;
  begin
    perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',v,'{"payments":[]}');
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'ECHEC : le surveillant peut modifier la caisse'; end if;
end; $surveillant_write$;

select set_config('t.uid','00000000-0000-0000-0000-0000000000e5',false);
do $cashier_write$
declare v bigint; denied boolean:=false;
begin
  v:=(public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint;
  begin
    perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',v,'{"students":[]}');
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'ECHEC : le caissier peut modifier les inscriptions'; end if;
end; $cashier_write$;

select set_config('t.uid','00000000-0000-0000-0000-0000000000e6',false);
do $secretary_write$
declare v bigint; denied boolean:=false;
begin
  v:=(public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint;
  begin
    perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',v,
      '{"grades":[{"sid":"a1","subject":"Mathématiques","term":"1","note":20}]}');
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'ECHEC : le secrétariat peut modifier les notes'; end if;
end; $secretary_write$;


-- Les synchronisations partielles du personnel ne doivent pas effacer les
-- enregistrements ou champs ajoutés depuis un autre appareil.
select set_config('t.uid','00000000-0000-0000-0000-0000000000e6',false);
do $secretary_merge$
declare v bigint; snap jsonb; raw jsonb;
begin
  v:=(public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint;
  perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',v,
    '{"students":[{"id":"a1","name":"Élève A1 modifié"}]}');
  raw:=public.test_school_data();
  if jsonb_array_length(raw->'students')<>3
     or raw->'students'->0->>'guardianPhone'<>'donnée-privée-test'
     or raw->'students'->0->>'cls'<>'A'
     or raw->'students'->0->>'name'<>'Élève A1 modifié' then
    raise exception 'ECHEC : synchronisation partielle du secrétariat a supprimé des élèves ou champs non modifiés';
  end if;
end; $secretary_merge$;

select set_config('t.uid','00000000-0000-0000-0000-0000000000e5',false);
do $cashier_merge$
declare v bigint; raw jsonb;
begin
  v:=(public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint;
  perform public.edukongo_cashier_payment_confirm('10000000-0000-0000-0000-0000000000a1',
    '{"id":"payment-test-1","sid":"a1","amount":500,"date":"2026-01-02","motif":"Frais scolaires","status":"local_unverified"}');
  raw:=public.test_school_data();
  if jsonb_array_length(raw->'payments')<>2
     or not exists (select 1 from jsonb_array_elements(raw->'payments') p where p->>'id'='payment-existing')
     or not exists (select 1 from jsonb_array_elements(raw->'payments') p
       where p->>'id'='payment-test-1' and p->>'no'='2'
         and p->>'status'='server_confirmed' and nullif(p->>'confirmedAt','') is not null) then
    raise exception 'ECHEC : paiement non conservé, non confirmé côté serveur ou numéro non attribué';
  end if;
end; $cashier_merge$;

-- Une resynchronisation du même paiement conserve le numéro et la confirmation
-- attribués par le serveur, même si l'appareil renvoie son ancien état local.
do $cashier_repeat$
declare v bigint; raw jsonb; first_time text; second_time text;
begin
  raw:=public.test_school_data();
  select p->>'confirmedAt' into first_time
  from jsonb_array_elements(raw->'payments') p where p->>'id'='payment-test-1';
  v:=(public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint;
  perform public.edukongo_cashier_payment_confirm('10000000-0000-0000-0000-0000000000a1',
    '{"id":"payment-test-1","sid":"a1","amount":500,"date":"2026-01-02","motif":"Frais scolaires","status":"local_unverified"}');
  raw:=public.test_school_data();
  select p->>'confirmedAt' into second_time
  from jsonb_array_elements(raw->'payments') p where p->>'id'='payment-test-1';
  if jsonb_array_length(raw->'payments')<>2
     or not exists(select 1 from jsonb_array_elements(raw->'payments') p
       where p->>'id'='payment-test-1' and p->>'no'='2' and p->>'status'='server_confirmed')
     or first_time is distinct from second_time then
    raise exception 'ECHEC : resynchronisation a dupliqué ou déclassé le reçu confirmé';
  end if;
end; $cashier_repeat$;

-- La direction utilise la même validation serveur pour enregistrer un paiement.
select set_config('t.uid','00000000-0000-0000-0000-0000000000d1',false);
do $director_cashier_rpc$
declare result jsonb;
begin
  result:=public.edukongo_cashier_payment_confirm('10000000-0000-0000-0000-0000000000a1',
    '{"id":"payment-director-1","sid":"a2","amount":300,"date":"2026-01-03","status":"local_unverified"}');
  if result->>'role'<>'Directeur'
     or not exists(select 1 from jsonb_array_elements(result->'data'->'payments') p
       where p->>'id'='payment-director-1' and p->>'status'='server_confirmed' and p->>'no'='3') then
    raise exception 'ECHEC : confirmation de caisse indisponible pour la direction';
  end if;
end; $director_cashier_rpc$;
select set_config('t.uid','00000000-0000-0000-0000-0000000000e5',false);

-- Une mise à jour directe par la direction ne peut pas injecter un faux reçu.
select set_config('t.uid','00000000-0000-0000-0000-0000000000d1',false);
do $direct_payment_guard$
declare denied boolean:=false;
begin
  begin
    update public.edukongo_schools
      set data=jsonb_set(data,'{payments}',(data->'payments')||jsonb_build_array(
        jsonb_build_object('id','direct-forgery','sid','a1','amount',1,'status','server_confirmed','no',999)
      ),true)
      where id='10000000-0000-0000-0000-0000000000a1';
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'ECHEC : écriture directe de paiements par la direction autorisée'; end if;
end; $direct_payment_guard$;
select set_config('t.uid','00000000-0000-0000-0000-0000000000e5',false);

-- Le chemin générique ne peut plus injecter ou modifier des paiements.
do $cashier_generic_write_block$
declare v bigint; denied boolean:=false;
begin
  v:=(public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint;
  begin perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',v,
    '{"payments":[{"id":"forged","sid":"a1","amount":1,"status":"server_confirmed","no":999}]}');
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'ECHEC : écriture générique de paiements encore autorisée'; end if;
end; $cashier_generic_write_block$;

-- Les données fournies par le client ne peuvent pas définir le statut ou le numéro officiel.
do $cashier_input_validation$
declare denied boolean:=false;
begin
  begin perform public.edukongo_cashier_payment_confirm('10000000-0000-0000-0000-0000000000a1',
    '{"id":"forged-number","sid":"a1","amount":50,"date":"2026-01-05","status":"local_unverified","no":987}');
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'ECHEC : numéro fourni par le client accepté'; end if;
  denied:=false;
  begin perform public.edukongo_cashier_payment_confirm('10000000-0000-0000-0000-0000000000a1',
    '{"id":"foreign-student","sid":"ghost","amount":50,"date":"2026-01-05","status":"local_unverified"}');
  exception when foreign_key_violation then denied:=true; end;
  if not denied then raise exception 'ECHEC : paiement pour un élève absent de l’établissement accepté'; end if;
  denied:=false;
  begin perform public.edukongo_cashier_payment_confirm('10000000-0000-0000-0000-0000000000a1',
    '{"id":"bad-amount","sid":"a1","amount":0,"date":"2026-01-05","status":"local_unverified"}');
  exception when raise_exception then denied:=true; end;
  if not denied then raise exception 'ECHEC : montant nul accepté'; end if;
end; $cashier_input_validation$;

-- Une collision déjà présente dans l'historique bloque toute nouvelle émission.
-- Le jeu de données est préparé hors du rôle authentifié : l'utilisateur ne peut
-- pas modifier directement la table, et le test doit injecter un état historique.
reset role;
begin;
insert into public.edukongo_payment_write_authorizations(transaction_id,school_id)
values(txid_current(),'10000000-0000-0000-0000-0000000000a1');
update public.edukongo_schools
set data=jsonb_set(data,'{payments}',(data->'payments')||jsonb_build_array(
  jsonb_build_object('id','payment-duplicate-test','sid','a1','amount',25,'date','2026-01-03','no',2)
))
where id='10000000-0000-0000-0000-0000000000a1';
commit;
set role authenticated;

do $cashier_collision_guard$
declare v bigint; denied boolean:=false;
begin
  v:=(public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint;
  begin
    perform public.edukongo_cashier_payment_confirm('10000000-0000-0000-0000-0000000000a1',
      '{"id":"payment-after-collision","sid":"a2","amount":50,"date":"2026-01-04","status":"local_unverified"}');
  exception when unique_violation then
    denied:=position('Numéros de reçus déjà en doublon' in sqlerrm)>0;
  end;
  if not denied then raise exception 'ECHEC : nouvelle émission autorisée malgré des reçus en doublon'; end if;
end; $cashier_collision_guard$;

do $cashier_immutable$
declare v bigint; denied boolean:=false;
begin
  v:=(public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint;
  begin
    perform public.edukongo_cashier_payment_confirm('10000000-0000-0000-0000-0000000000a1',
      '{"id":"payment-existing","sid":"a2","amount":999,"date":"2026-01-01","status":"local_unverified"}');
  exception when unique_violation then denied:=true; end;
  if not denied then raise exception 'ECHEC : modification d’un reçu déjà enregistré autorisée'; end if;
end; $cashier_immutable$;

select set_config('t.uid','00000000-0000-0000-0000-0000000000e4',false);
do $attendance_merge$
declare v bigint; raw jsonb;
begin
  v:=(public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint;
  perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',v,
    '{"attendance":{"2026-01-01":{"a1":false}},"incidents":[]}');
  raw:=public.test_school_data();
  if raw->'attendance'->'2026-01-01'->>'a1'<>'false'
     or raw->'attendance'->'2026-01-01'->>'a2'<>'false'
     or raw->'attendance'->'2026-01-01'->>'b1'<>'true' then
    raise exception 'ECHEC : synchronisation de présence a écrasé les autres élèves';
  end if;
end; $attendance_merge$;
 
-- Le surveillant ne peut pas injecter de présences pour un élève,
-- une classe ou une matière inexistants / incohérents.
select set_config('t.uid','00000000-0000-0000-0000-0000000000e4',false);
do $attendance_scope$
declare v bigint; denied boolean;
begin
  v:=(public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint;
  denied:=false;
  begin
    perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',v,
      '{"attendance":{"2026-01-04":{"ghost-student":true}}}');
  exception when others then denied:=true; end;
  if not denied then raise exception 'ECHEC : présence d’un élève inconnu acceptée'; end if;

  v:=(public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint;
  denied:=false;
  begin
    perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',v,
      '{"subjectAttendance":{"2026-01-04|A|Mathématiques":{"b1":true}}}');
  exception when others then denied:=true; end;
  if not denied then raise exception 'ECHEC : présence par matière hors classe acceptée'; end if;

  v:=(public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint;
  denied:=false;
  begin
    perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',v,
      '{"subjectAttendance":{"2026-01-04|A|Matière inconnue":{"a1":true}}}');
  exception when others then denied:=true; end;
  if not denied then raise exception 'ECHEC : matière inconnue acceptée'; end if;

  v:=(public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint;
  denied:=false;
  begin
    perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',v,
      '{"attendance":{"2026-01-04":{"a1":"present"}}}');
  exception when others then denied:=true; end;
  if not denied then raise exception 'ECHEC : statut de présence non booléen accepté'; end if;
end; $attendance_scope$;


-- Deux enregistrements sans identifiant stable ne doivent jamais être fusionnés
-- artificiellement sous une même clé legacy vide.
select set_config('t.uid','00000000-0000-0000-0000-0000000000e6',false);
do $unkeyed_merge$
declare v bigint; raw jsonb;
begin
  v:=(public.edukongo_staff_read('10000000-0000-0000-0000-0000000000a1')->>'version')::bigint;
  perform public.edukongo_staff_write('10000000-0000-0000-0000-0000000000a1',v,
    '{"students":[{"name":"Dossier sans identifiant X"},{"name":"Dossier sans identifiant Y"}]}');
  raw:=public.test_school_data();
  if jsonb_array_length(raw->'students')<>5
     or not exists (select 1 from jsonb_array_elements(raw->'students') s where s->>'name'='Dossier sans identifiant X')
     or not exists (select 1 from jsonb_array_elements(raw->'students') s where s->>'name'='Dossier sans identifiant Y') then
    raise exception 'ECHEC : des dossiers sans identifiant stable ont été fusionnés ou perdus';
  end if;
end; $unkeyed_merge$;

reset role;
select 'OK : affectations, cloisonnement des lectures/écritures, révocation et conservation des données' as result;
