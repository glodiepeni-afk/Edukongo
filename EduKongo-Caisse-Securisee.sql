-- EduKongo : verrouillage des paiements et numérotation officielle atomique.
-- À exécuter après EduKongo-Equipe.sql. Ne pas activer avant la version applicative correspondante.
begin;

create or replace function public.edukongo_staff_write(p_school uuid,p_version bigint,p_patch jsonb)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  r text; allowed text[]; k text; val jsonb; expected text; affected integer;
  d jsonb; v_student_ids text[]; v_data jsonb; v_keep jsonb; v_day text; v_day_data jsonb;
  v_sid text; v_grade jsonb; access_allowed boolean:=true;
begin
  select m.staff_role into r from public.edukongo_staff m
  where m.school_id=p_school and m.user_id=(select auth.uid()) for share;
  if r is null then raise exception 'Accès refusé' using errcode='42501'; end if;
  if to_regprocedure('public.edukongo_school_access_check(uuid)') is not null then
    execute 'select coalesce((public.edukongo_school_access_check($1)->>''allowed'')::boolean,false)' into access_allowed using p_school;
    if not access_allowed then raise exception 'Établissement bloqué : abonnement requis pour enregistrer les données.' using errcode='42501'; end if;
  end if;
  if r='Caissier' and p_patch ? 'payments' then
    raise exception 'Utilisez la confirmation sécurisée de la caisse' using errcode='42501';
  end if;

  allowed := case r
    when 'Enseignant' then array['grades','attendance','subjectAttendance']
    when 'Surveillant' then array['attendance','subjectAttendance','incidents']
    when 'Secrétaire' then array['students']
    else array[]::text[] end;

  if p_patch is null or jsonb_typeof(p_patch)<>'object' or p_patch='{}'::jsonb then
    raise exception 'Données invalides';
  end if;
  for k,val in select key,value from jsonb_each(p_patch) loop
    if not (k=any(allowed)) then raise exception 'Champ interdit' using errcode='42501'; end if;
    expected := case when k in ('grades','students','incidents') then 'array' else 'object' end;
    if jsonb_typeof(val)<>expected then raise exception 'Format de champ invalide'; end if;
  end loop;

  select s.data into d from public.edukongo_schools s where s.id=p_school;
  if not found then raise exception 'École introuvable'; end if;
  v_data:=d;

  if r='Enseignant' then
    select coalesce(array_agg(distinct st->>'id'),array[]::text[])
    into v_student_ids
    from jsonb_array_elements(coalesce(d->'students','[]'::jsonb)) st
    where exists (
      select 1 from public.edukongo_teacher_assignments a
      where a.school_id=p_school and a.user_id=(select auth.uid()) and a.active
        and lower(btrim(a.class_name))=lower(btrim(coalesce(st->>'cls','')))
    );
    if cardinality(v_student_ids)=0 then
      raise exception 'Aucune affectation active pour ce compte' using errcode='42501';
    end if;

    if p_patch ? 'grades' then
      for v_grade in select value from jsonb_array_elements(p_patch->'grades') loop
        if not (v_grade->>'sid'=any(v_student_ids)) or not exists (
          select 1
          from jsonb_array_elements(coalesce(d->'students','[]'::jsonb)) st
          join public.edukongo_teacher_assignments a
            on a.school_id=p_school and a.user_id=(select auth.uid()) and a.active
          where st->>'id'=v_grade->>'sid'
            and lower(btrim(a.class_name))=lower(btrim(coalesce(st->>'cls','')))
            and lower(btrim(a.subject_name))=lower(btrim(coalesce(v_grade->>'subject','')))
        ) then raise exception 'Note hors affectation autorisée' using errcode='42501'; end if;
      end loop;

      select coalesce(jsonb_agg(g),'[]'::jsonb) into v_keep
      from jsonb_array_elements(coalesce(d->'grades','[]'::jsonb)) g
      where not (
        g->>'sid'=any(v_student_ids) and exists (
          select 1 from jsonb_array_elements(coalesce(d->'students','[]'::jsonb)) st
          join public.edukongo_teacher_assignments a
            on a.school_id=p_school and a.user_id=(select auth.uid()) and a.active
          where st->>'id'=g->>'sid'
            and lower(btrim(a.class_name))=lower(btrim(coalesce(st->>'cls','')))
            and lower(btrim(a.subject_name))=lower(btrim(coalesce(g->>'subject','')))
        )
      );
      v_data:=jsonb_set(v_data,'{grades}',v_keep||(p_patch->'grades'),true);
    end if;

    foreach k in array array['attendance','subjectAttendance'] loop
      if p_patch ? k then
        for v_day,v_day_data in select key,value from jsonb_each(p_patch->k) loop
          if jsonb_typeof(v_day_data)<>'object' then raise exception 'Format de présence invalide'; end if;
          for v_sid,v_grade in select key,value from jsonb_each(v_day_data) loop
            if jsonb_typeof(v_grade)<>'boolean' then
              raise exception 'Valeur de présence invalide';
            end if;
            if not coalesce(v_sid=any(v_student_ids),false) then
              raise exception 'Présence hors classe autorisée' using errcode='42501';
            end if;
            if k='subjectAttendance' and not exists (
              select 1
              from jsonb_array_elements(coalesce(d->'students','[]'::jsonb)) st
              join public.edukongo_teacher_assignments a
                on a.school_id=p_school and a.user_id=(select auth.uid()) and a.active
              where st->>'id'=v_sid
                and lower(btrim(a.class_name))=lower(btrim(split_part(v_day,'|',2)))
                and lower(btrim(a.subject_name))=lower(btrim(split_part(v_day,'|',3)))
                and lower(btrim(coalesce(st->>'cls','')))=lower(btrim(split_part(v_day,'|',2)))
            ) then
              raise exception 'Présence de matière hors affectation autorisée' using errcode='42501';
            end if;
          end loop;
          if k='subjectAttendance' and not exists (
            select 1 from public.edukongo_teacher_assignments a
            where a.school_id=p_school and a.user_id=(select auth.uid()) and a.active
              and lower(btrim(a.class_name))=lower(btrim(split_part(v_day,'|',2)))
              and lower(btrim(a.subject_name))=lower(btrim(split_part(v_day,'|',3)))
          ) then raise exception 'Matière hors affectation autorisée' using errcode='42501'; end if;
          select coalesce(jsonb_object_agg(key,value),'{}'::jsonb) into v_keep
          from jsonb_each(coalesce(v_data->k->v_day,'{}'::jsonb))
          where not (key=any(v_student_ids));
          v_data:=jsonb_set(v_data,array[k,v_day],v_keep||v_day_data,true);
        end loop;
      end if;
    end loop;
  else
    -- Les tableaux ne sont jamais remplacés en bloc : une copie partielle ou
    -- ancienne ne doit pas supprimer les dossiers/paiements/incidents ajoutés ailleurs.
    if r='Secrétaire' and p_patch ? 'students' then
      v_data:=jsonb_set(v_data,'{students}',
        public.edukongo_merge_staff_records(coalesce(d->'students','[]'::jsonb),p_patch->'students'),true);
    end if;
    if r='Surveillant' and p_patch ? 'incidents' then
      v_data:=jsonb_set(v_data,'{incidents}',
        public.edukongo_merge_staff_records(coalesce(d->'incidents','[]'::jsonb),p_patch->'incidents'),true);
    end if;
    if r='Surveillant' then
      foreach k in array array['attendance','subjectAttendance'] loop
        if p_patch ? k then
          for v_day,v_day_data in select key,value from jsonb_each(p_patch->k) loop
            if jsonb_typeof(v_day_data)<>'object' then raise exception 'Format de présence invalide'; end if;
            if k='attendance' then
              if v_day !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then raise exception 'Date de présence invalide'; end if;
            else
              if split_part(v_day,'|',1) !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
                 or nullif(split_part(v_day,'|',2),'') is null
                 or nullif(split_part(v_day,'|',3),'') is null
                 or split_part(v_day,'|',4)<>'' then
                raise exception 'Clé de présence par matière invalide';
              end if;
              if not exists (
                select 1 from jsonb_array_elements(coalesce(d->'students','[]'::jsonb)) st
                where lower(btrim(coalesce(st->>'cls','')))=lower(btrim(split_part(v_day,'|',2)))
              ) or not exists (
                select 1 from jsonb_array_elements_text(
                  case
                    when jsonb_typeof(d->'subjects'->split_part(v_day,'|',2))='array'
                      then d->'subjects'->split_part(v_day,'|',2)
                    else '[]'::jsonb
                  end
                ) sub
                where lower(btrim(sub))=lower(btrim(split_part(v_day,'|',3)))
              ) then raise exception 'Classe ou matière de présence introuvable'; end if;
            end if;

            for v_sid,v_grade in select key,value from jsonb_each(v_day_data) loop
              if jsonb_typeof(v_grade)<>'boolean' then raise exception 'Statut de présence invalide'; end if;
              if k='attendance' then
                if not exists (
                  select 1 from jsonb_array_elements(coalesce(d->'students','[]'::jsonb)) st
                  where st->>'id'=v_sid
                ) then raise exception 'Élève de présence introuvable'; end if;
              elsif not exists (
                select 1 from jsonb_array_elements(coalesce(d->'students','[]'::jsonb)) st
                where st->>'id'=v_sid
                  and lower(btrim(coalesce(st->>'cls','')))=lower(btrim(split_part(v_day,'|',2)))
              ) then raise exception 'Élève hors classe pour cette matière'; end if;
            end loop;

            v_keep:=coalesce(v_data->k->v_day,'{}'::jsonb);
            if jsonb_typeof(v_keep)<>'object' then v_keep:='{}'::jsonb; end if;
            v_data:=jsonb_set(v_data,array[k,v_day],v_keep||v_day_data,true);
          end loop;
        end if;
      end loop;
    end if;
    end if;

  update public.edukongo_schools s set data=v_data,version=s.version+1
  where s.id=p_school and s.version=p_version;
  get diagnostics affected = row_count;
  if affected<>1 then raise exception 'Conflit de version. Relancez la synchronisation.' using errcode='40001'; end if;
  return public.edukongo_staff_read(p_school);
end $$;

create table if not exists public.edukongo_payment_write_authorizations (
  transaction_id bigint not null,
  school_id uuid not null references public.edukongo_schools(id) on delete cascade,
  primary key(transaction_id,school_id)
);
alter table public.edukongo_payment_write_authorizations enable row level security;
revoke all on public.edukongo_payment_write_authorizations from public, anon, authenticated;

create or replace function public.edukongo_guard_school_payment_changes()
returns trigger language plpgsql security definer set search_path = '' as $guard$
begin
  if coalesce(old.data->'payments','[]'::jsonb) is not distinct from coalesce(new.data->'payments','[]'::jsonb) then
    return new;
  end if;
  delete from public.edukongo_payment_write_authorizations
    where transaction_id=txid_current() and school_id=new.id;
  if found then return new; end if;
  raise exception 'Les paiements doivent être enregistrés par la confirmation sécurisée de la caisse' using errcode='42501';
end $guard$;
revoke all on function public.edukongo_guard_school_payment_changes() from public, anon, authenticated;
drop trigger if exists edukongo_guard_school_payment_changes on public.edukongo_schools;
create trigger edukongo_guard_school_payment_changes
before update on public.edukongo_schools
for each row execute function public.edukongo_guard_school_payment_changes();

create or replace function public.edukongo_cashier_payment_confirm(p_school uuid,p_payment jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $cashier$
declare
  r text; school_data jsonb; current_version bigint; current_payments jsonb;
  existing jsonb; confirmed jsonb; updated_payments jsonb;
  payment_id text; student_id text; payment_amount numeric; receipt_no bigint;
  duplicate_numbers boolean; payment_date date; is_school_admin boolean:=false; access_allowed boolean:=true;
begin
  select m.staff_role into r from public.edukongo_staff m
    where m.school_id=p_school and m.user_id=(select auth.uid()) for share;
  select exists(select 1 from public.edukongo_school_admins a
    where a.school_id=p_school and a.user_id=(select auth.uid())) into is_school_admin;
  if r is distinct from 'Caissier' and not is_school_admin then
    raise exception 'Accès réservé au caissier ou à la direction' using errcode='42501';
  end if;
  if p_payment is null or jsonb_typeof(p_payment)<>'object' or length(p_payment::text)>524288 then
    raise exception 'Paiement invalide';
  end if;
  if exists(select 1 from jsonb_object_keys(p_payment) as keys(key)
    where key not in ('id','sid','amount','motif','date','attachment','status')) then
    raise exception 'Champ de paiement interdit' using errcode='42501';
  end if;
  if p_payment->>'status' is distinct from 'local_unverified' then
    raise exception 'Seuls les paiements locaux non validés peuvent être confirmés' using errcode='42501';
  end if;
  payment_id:=nullif(btrim(p_payment->>'id'),'');
  student_id:=nullif(btrim(p_payment->>'sid'),'');
  if payment_id is null or length(payment_id)>128 or student_id is null or length(student_id)>128 then
    raise exception 'Identifiant de paiement ou d’élève invalide';
  end if;
  if jsonb_typeof(p_payment->'amount')<>'number' then raise exception 'Montant invalide'; end if;
  payment_amount:=(p_payment->>'amount')::numeric;
  if payment_amount<=0 or payment_amount>100000000 or payment_amount<>trunc(payment_amount) then
    raise exception 'Montant hors limites';
  end if;
  if coalesce(p_payment->>'date','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
    raise exception 'Date de paiement invalide';
  end if;
  payment_date:=(p_payment->>'date')::date;
  if length(coalesce(p_payment->>'motif','Paiement scolaire'))>200 then raise exception 'Motif trop long'; end if;

  select s.data,s.version into school_data,current_version
    from public.edukongo_schools s where s.id=p_school for update;
  if not found then raise exception 'École introuvable'; end if;
  if to_regprocedure('public.edukongo_school_access_check(uuid)') is not null then
    execute 'select coalesce((public.edukongo_school_access_check($1)->>''allowed'')::boolean,false)'
      into access_allowed using p_school;
    if not access_allowed then raise exception 'Accès de l’établissement suspendu' using errcode='42501'; end if;
  end if;
  if not exists(select 1 from jsonb_array_elements(coalesce(school_data->'students','[]'::jsonb)) st
    where st->>'id'=student_id) then
    raise exception 'Élève introuvable dans cet établissement' using errcode='23503';
  end if;
  current_payments:=coalesce(school_data->'payments','[]'::jsonb);
  if jsonb_typeof(current_payments)<>'array' then raise exception 'Historique des paiements invalide'; end if;
  select p into existing from jsonb_array_elements(current_payments) p where p->>'id'=payment_id limit 1;
  if existing is not null then
    if existing->>'sid' is distinct from student_id or
       (case when existing->>'amount' ~ '^-?[0-9]+([.][0-9]+)?$' then (existing->>'amount')::numeric end)
         is distinct from payment_amount then
      raise exception 'Cet identifiant de paiement existe déjà avec des données différentes' using errcode='23505';
    end if;
    if existing->>'status'='server_confirmed' and
       coalesce(case when existing->>'receiptNumber' ~ '^[0-9]+$' then (existing->>'receiptNumber')::bigint end,
                case when existing->>'no' ~ '^[0-9]+$' then (existing->>'no')::bigint end,0)>0 then
      if is_school_admin then
        return jsonb_build_object('role','Directeur','data',school_data,'version',current_version);
      end if;
      return public.edukongo_staff_read(p_school);
    end if;
    if existing->>'status' is distinct from 'local_unverified' then
      raise exception 'Identifiant déjà utilisé par un paiement historique' using errcode='23505';
    end if;
  end if;

  select count(*)>count(distinct numbered.receipt_no) into duplicate_numbers
  from (
    select case
      when p->>'status'='server_confirmed' then
        case when coalesce(p->>'receiptNumber',p->>'no') ~ '^[0-9]+$'
          then coalesce(p->>'receiptNumber',p->>'no')::bigint end
      when p->>'status' is null then
        case when p->>'no' ~ '^[0-9]+$' then (p->>'no')::bigint end
      else null end as receipt_no
    from jsonb_array_elements(current_payments) p
  ) numbered where numbered.receipt_no>0;
  if duplicate_numbers then
    raise exception 'Numéros de reçus déjà en doublon : émission suspendue' using errcode='23505';
  end if;

  select coalesce(max(numbered.receipt_no),0)+1 into receipt_no
  from (
    select case
      when p->>'status'='server_confirmed' then
        case when coalesce(p->>'receiptNumber',p->>'no') ~ '^[0-9]+$'
          then coalesce(p->>'receiptNumber',p->>'no')::bigint end
      when p->>'status' is null then
        case when p->>'no' ~ '^[0-9]+$' then (p->>'no')::bigint end
      else null end as receipt_no
    from jsonb_array_elements(current_payments) p
  ) numbered where numbered.receipt_no>0;
  if receipt_no<=0 then raise exception 'Séquence de reçus épuisée'; end if;

  confirmed:=jsonb_build_object(
    'id',payment_id,'sid',student_id,'amount',payment_amount,
    'motif',coalesce(nullif(btrim(p_payment->>'motif'),''),'Paiement scolaire'),
    'date',payment_date,'status','server_confirmed',
    'receiptNumber',receipt_no,'no',receipt_no,'confirmedAt',clock_timestamp()
  );
  if p_payment ? 'attachment' then confirmed:=confirmed||jsonb_build_object('attachment',p_payment->'attachment'); end if;
  if existing is null then updated_payments:=current_payments||jsonb_build_array(confirmed);
  else
    select coalesce(jsonb_agg(case when p->>'id'=payment_id then confirmed else p end order by ord),'[]'::jsonb)
      into updated_payments
      from jsonb_array_elements(current_payments) with ordinality as entries(p,ord);
  end if;
  insert into public.edukongo_payment_write_authorizations(transaction_id,school_id)
    values(txid_current(),p_school);
  update public.edukongo_schools
    set data=jsonb_set(school_data,'{payments}',updated_payments,true),version=current_version+1
    where id=p_school;
  if is_school_admin then
    return jsonb_build_object('role','Directeur',
      'data',jsonb_set(school_data,'{payments}',updated_payments,true),'version',current_version+1);
  end if;
  return public.edukongo_staff_read(p_school);
end $cashier$;

revoke all on function public.edukongo_cashier_payment_confirm(uuid,jsonb) from public, anon;
grant execute on function public.edukongo_cashier_payment_confirm(uuid,jsonb) to authenticated;

commit;
