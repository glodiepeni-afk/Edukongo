-- EduKongo : affectations d'enseignants approuvées et contrôlées côté serveur.
-- À exécuter après EduKongo-Equipe.sql (et après le verrou des périodes s'il est installé).
-- Migration additive : ne reclasse aucun compte et ne modifie aucune note existante.
begin;

create table if not exists public.edukongo_teacher_assignments (
  id bigint generated always as identity primary key,
  school_id uuid not null references public.edukongo_schools(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  class_name text not null check (length(btrim(class_name)) between 1 and 120),
  subject_name text not null check (length(btrim(subject_name)) between 1 and 120),
  active boolean not null default true,
  approved_by uuid references auth.users(id) on delete set null,
  approved_at timestamptz,
  revoked_at timestamptz,
  created_at timestamptz not null default now(),
  constraint edukongo_teacher_assignment_state check (
    (active and approved_by is not null and approved_at is not null and revoked_at is null)
    or (not active and revoked_at is not null)
  )
);
create unique index if not exists edukongo_teacher_assignment_active_unique
  on public.edukongo_teacher_assignments
  (school_id,user_id,lower(btrim(class_name)),lower(btrim(subject_name)))
  where active;
create index if not exists edukongo_teacher_assignment_lookup
  on public.edukongo_teacher_assignments (school_id,user_id,active);

-- Une rétrogradation ou un retrait de rôle révoque les affectations actives.
create or replace function public.edukongo_revoke_teacher_assignments_on_staff_change()
returns trigger
language plpgsql security definer set search_path = '' as $revoke$
begin
  if tg_op='DELETE' or (old.staff_role='Enseignant' and new.staff_role<>'Enseignant') then
    update public.edukongo_teacher_assignments
      set active=false,revoked_at=now()
    where school_id=old.school_id and user_id=old.user_id and active;
  end if;
  if tg_op='DELETE' then return old; end if;
  return new;
end $revoke$;

drop trigger if exists edukongo_revoke_teacher_assignments_role on public.edukongo_staff;
create trigger edukongo_revoke_teacher_assignments_role
after update of staff_role on public.edukongo_staff
for each row execute function public.edukongo_revoke_teacher_assignments_on_staff_change();

drop trigger if exists edukongo_revoke_teacher_assignments_delete on public.edukongo_staff;
create trigger edukongo_revoke_teacher_assignments_delete
after delete on public.edukongo_staff
for each row execute function public.edukongo_revoke_teacher_assignments_on_staff_change();

alter table public.edukongo_teacher_assignments enable row level security;
revoke all on public.edukongo_teacher_assignments from public, anon, authenticated;

create or replace function public.edukongo_teacher_assignments_list(p_school uuid)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare result jsonb;
begin
  if not exists (
    select 1 from public.edukongo_school_admins a
    where a.school_id=p_school and a.user_id=(select auth.uid())
  ) then raise exception 'Accès refusé' using errcode='42501'; end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'email',u.email,'class',a.class_name,'subject',a.subject_name,
    'active',a.active,'approved_at',a.approved_at,'revoked_at',a.revoked_at
  ) order by lower(u.email),lower(a.class_name),lower(a.subject_name)), '[]'::jsonb)
  into result
  from public.edukongo_teacher_assignments a
  join auth.users u on u.id=a.user_id
  where a.school_id=p_school;
  return result;
end $$;

create or replace function public.edukongo_teacher_assignments_self(p_school uuid)
returns jsonb
language plpgsql security definer set search_path = '' as $self$
declare result jsonb;
begin
  if not exists (
    select 1 from public.edukongo_staff m
    where m.school_id=p_school and m.user_id=(select auth.uid()) and m.staff_role='Enseignant'
  ) then raise exception 'Accès refusé' using errcode='42501'; end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'class',a.class_name,'subject',a.subject_name,'approved_at',a.approved_at
  ) order by lower(a.class_name),lower(a.subject_name)), '[]'::jsonb)
  into result
  from public.edukongo_teacher_assignments a
  where a.school_id=p_school and a.user_id=(select auth.uid()) and a.active;
  return result;
end $self$;

create or replace function public.edukongo_teacher_assignment_manage(
  p_school uuid,p_email text,p_class text,p_subject text,p_active boolean
)
returns boolean
language plpgsql security definer set search_path = '' as $$
declare target uuid; school_data jsonb;
begin
  if not exists (
    select 1 from public.edukongo_school_admins a
    where a.school_id=p_school and a.user_id=(select auth.uid())
  ) then raise exception 'Accès refusé' using errcode='42501'; end if;
  if p_active is null or p_email is null or p_class is null or p_subject is null
     or length(btrim(p_class))=0 or length(btrim(p_subject))=0 then
    raise exception 'Affectation invalide';
  end if;

  select u.id into target
  from auth.users u
  join public.edukongo_staff m on m.user_id=u.id and m.school_id=p_school
  where lower(u.email)=lower(btrim(p_email))
    and u.email_confirmed_at is not null and m.staff_role='Enseignant';
  if target is null then raise exception 'Compte enseignant confirmé introuvable'; end if;

  select s.data into school_data from public.edukongo_schools s where s.id=p_school;
  if not found then raise exception 'École introuvable'; end if;

  if p_active then
    if not exists (
      select 1 from jsonb_array_elements(coalesce(school_data->'students','[]'::jsonb)) st
      where lower(btrim(coalesce(st->>'cls','')))=lower(btrim(p_class))
    ) and not (coalesce(school_data->'subjects','{}'::jsonb) ? btrim(p_class))
    then raise exception 'Classe inconnue pour cet établissement'; end if;

    -- Le choix explicite du directeur constitue l'approbation de la matière.
    -- Les lignes de notes ne seront visibles que si leur matière correspond exactement.
    insert into public.edukongo_teacher_assignments
      (school_id,user_id,class_name,subject_name,active,approved_by,approved_at,revoked_at)
    values (p_school,target,btrim(p_class),btrim(p_subject),true,(select auth.uid()),now(),null)
    on conflict (school_id,user_id,lower(btrim(class_name)),lower(btrim(subject_name)))
      where active
    do update set class_name=excluded.class_name,subject_name=excluded.subject_name,
      approved_by=excluded.approved_by,approved_at=excluded.approved_at,revoked_at=null;
  else
    update public.edukongo_teacher_assignments
      set active=false,revoked_at=now()
    where school_id=p_school and user_id=target
      and lower(btrim(class_name))=lower(btrim(p_class))
      and lower(btrim(subject_name))=lower(btrim(p_subject)) and active;
  end if;
  return true;
end $$;

-- Remplace la lecture : un enseignant ne reçoit que les élèves, notes,
-- présences et matières correspondant à ses affectations actives.
create or replace function public.edukongo_staff_read(p_school uuid)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  r text; d jsonb; v bigint; n text; out_data jsonb;
  student_ids text[]; v_students jsonb; v_grades jsonb;
  v_attendance jsonb; v_subject_attendance jsonb; v_subjects jsonb; v_teachers jsonb;
begin
  select m.staff_role into r from public.edukongo_staff m
  where m.school_id=p_school and m.user_id=(select auth.uid());
  if r is null then raise exception 'Accès refusé' using errcode='42501'; end if;

  select s.data,s.version,s.name into d,v,n
  from public.edukongo_schools s where s.id=p_school;
  if not found then raise exception 'École introuvable'; end if;

  out_data := jsonb_build_object('school',n,'students',coalesce(d->'students','[]'::jsonb),
    'attendance','{}'::jsonb,'subjectAttendance','{}'::jsonb,'grades','[]'::jsonb,'payments','[]'::jsonb);

  if r='Enseignant' then
    select coalesce(array_agg(distinct st->>'id'),array[]::text[])
    into student_ids
    from jsonb_array_elements(coalesce(d->'students','[]'::jsonb)) st
    where exists (
      select 1 from public.edukongo_teacher_assignments a
      where a.school_id=p_school and a.user_id=(select auth.uid()) and a.active
        and lower(btrim(a.class_name))=lower(btrim(coalesce(st->>'cls','')))
    );

    select coalesce(jsonb_agg(st),'[]'::jsonb) into v_students
    from jsonb_array_elements(coalesce(d->'students','[]'::jsonb)) st
    where st->>'id'=any(student_ids);

    select coalesce(jsonb_agg(g),'[]'::jsonb) into v_grades
    from jsonb_array_elements(coalesce(d->'grades','[]'::jsonb)) g
    where g->>'sid'=any(student_ids) and exists (
      select 1
      from jsonb_array_elements(coalesce(d->'students','[]'::jsonb)) st
      join public.edukongo_teacher_assignments a
        on a.school_id=p_school and a.user_id=(select auth.uid()) and a.active
      where st->>'id'=g->>'sid'
        and lower(btrim(a.class_name))=lower(btrim(coalesce(st->>'cls','')))
        and lower(btrim(a.subject_name))=lower(btrim(coalesce(g->>'subject','')))
    );

    select coalesce(jsonb_object_agg(day_key,filtered),'{}'::jsonb) into v_attendance
    from (
      select day_key,coalesce((
        select jsonb_object_agg(k,val) from jsonb_each(day_data) e(k,val)
        where k=any(student_ids)
      ),'{}'::jsonb) filtered
      from jsonb_each(coalesce(d->'attendance','{}'::jsonb)) x(day_key,day_data)
      where jsonb_typeof(day_data)='object'
    ) q;

    select coalesce(jsonb_object_agg(day_key,filtered),'{}'::jsonb) into v_subject_attendance
    from (
      select day_key,coalesce((
        select jsonb_object_agg(k,val) from jsonb_each(day_data) e(k,val)
        where k=any(student_ids)
      ),'{}'::jsonb) filtered
      from jsonb_each(coalesce(d->'subjectAttendance','{}'::jsonb)) x(day_key,day_data)
      where jsonb_typeof(day_data)='object' and exists (
        select 1 from public.edukongo_teacher_assignments a
        where a.school_id=p_school and a.user_id=(select auth.uid()) and a.active
          and lower(btrim(a.class_name))=lower(btrim(split_part(day_key,'|',2)))
          and lower(btrim(a.subject_name))=lower(btrim(split_part(day_key,'|',3)))
      )
    ) q;

    select coalesce(jsonb_object_agg(class_name,subjects),'{}'::jsonb) into v_subjects
    from (
      select a.class_name,jsonb_agg(distinct a.subject_name) subjects
      from public.edukongo_teacher_assignments a
      where a.school_id=p_school and a.user_id=(select auth.uid()) and a.active
      group by a.class_name
    ) q;

    select coalesce(jsonb_object_agg(k,val),'{}'::jsonb) into v_teachers
    from jsonb_each(coalesce(d->'teachers','{}'::jsonb)) t(k,val)
    where exists (
      select 1 from public.edukongo_teacher_assignments a
      where a.school_id=p_school and a.user_id=(select auth.uid()) and a.active
        and k=a.class_name||'|'||a.subject_name
    );

    out_data := out_data || jsonb_build_object(
      'students',v_students,'grades',v_grades,'attendance',v_attendance,
      'subjectAttendance',v_subject_attendance,'subjects',v_subjects,'teachers',v_teachers,
      'schoolProfile',jsonb_build_object('closures',coalesce(d#>'{schoolProfile,closures}','{}'::jsonb))
    );
  elsif r in ('Enseignant','Surveillant','Secrétaire') then
    out_data := out_data || jsonb_build_object('attendance',coalesce(d->'attendance','{}'::jsonb),
      'subjectAttendance',coalesce(d->'subjectAttendance','{}'::jsonb));
  end if;

  if r in ('Secrétaire') then
    out_data := out_data || jsonb_build_object('grades',coalesce(d->'grades','[]'::jsonb),
      'subjects',coalesce(d->'subjects','{}'::jsonb),'teachers',coalesce(d->'teachers','{}'::jsonb));
  end if;
  if r='Surveillant' then
    out_data := out_data || jsonb_build_object('incidents',coalesce(d->'incidents','[]'::jsonb));
  end if;
  if r='Caissier' then
    out_data := out_data || jsonb_build_object('payments',coalesce(d->'payments','[]'::jsonb));
  end if;
  return jsonb_build_object('role',r,'data',out_data,'version',v);
end $$;

-- Remplace l'écriture : chaque note et chaque présence envoyée par un enseignant
-- est vérifiée contre le compte, l'école, la classe et la matière approuvées.
create or replace function public.edukongo_staff_write(p_school uuid,p_version bigint,p_patch jsonb)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  r text; allowed text[]; k text; val jsonb; expected text; affected integer;
  d jsonb; v_student_ids text[]; v_data jsonb; v_keep jsonb; v_day text; v_day_data jsonb;
  v_sid text; v_grade jsonb; v_item jsonb; v_mark numeric;
begin
  select m.staff_role into r from public.edukongo_staff m
  where m.school_id=p_school and m.user_id=(select auth.uid());
  if r is null then raise exception 'Accès refusé' using errcode='42501'; end if;

  allowed := case r
    when 'Enseignant' then array['grades','attendance','subjectAttendance']
    when 'Surveillant' then array['attendance','subjectAttendance','incidents']
    when 'Secrétaire' then array['students']
    when 'Caissier' then array['payments']
    else array[]::text[] end;

  if p_patch is null or jsonb_typeof(p_patch)<>'object' or p_patch='{}'::jsonb then
    raise exception 'Données invalides';
  end if;
  for k,val in select key,value from jsonb_each(p_patch) loop
    if not (k=any(allowed)) then raise exception 'Champ interdit' using errcode='42501'; end if;
    expected := case when k in ('grades','students','payments','incidents') then 'array' else 'object' end;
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
        if jsonb_typeof(v_grade)<>'object'
           or coalesce(btrim(v_grade->>'sid'),'')=''
           or coalesce(btrim(v_grade->>'subject'),'')=''
           or coalesce(v_grade->>'term','') not in ('1','2','3')
           or (v_grade ? 'schoolYear' and coalesce(v_grade->>'schoolYear','') !~ '^[0-9]{4}-[0-9]{4}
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
    v_data:=v_data||p_patch;
  end if;

  update public.edukongo_schools s set data=v_data,version=s.version+1
  where s.id=p_school and s.version=p_version;
  get diagnostics affected = row_count;
  if affected<>1 then raise exception 'Conflit de version. Relancez la synchronisation.' using errcode='40001'; end if;
  return public.edukongo_staff_read(p_school);
end $$;

revoke all on function public.edukongo_teacher_assignments_list(uuid) from public, anon;
revoke all on function public.edukongo_teacher_assignments_self(uuid) from public, anon;
revoke all on function public.edukongo_teacher_assignment_manage(uuid,text,text,text,boolean) from public, anon;
revoke all on function public.edukongo_staff_read(uuid) from public, anon;
revoke all on function public.edukongo_staff_write(uuid,bigint,jsonb) from public, anon;
grant execute on function public.edukongo_teacher_assignments_list(uuid) to authenticated;
grant execute on function public.edukongo_teacher_assignments_self(uuid) to authenticated;
grant execute on function public.edukongo_teacher_assignment_manage(uuid,text,text,text,boolean) to authenticated;
grant execute on function public.edukongo_staff_read(uuid) to authenticated;
grant execute on function public.edukongo_staff_write(uuid,bigint,jsonb) to authenticated;

commit;
)
           or (v_grade ? 'coef' and (
             coalesce(v_grade->>'coef','') !~ '^[0-9]+([.][0-9]+)?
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
    v_data:=v_data||p_patch;
  end if;

  update public.edukongo_schools s set data=v_data,version=s.version+1
  where s.id=p_school and s.version=p_version;
  get diagnostics affected = row_count;
  if affected<>1 then raise exception 'Conflit de version. Relancez la synchronisation.' using errcode='40001'; end if;
  return public.edukongo_staff_read(p_school);
end $$;

revoke all on function public.edukongo_teacher_assignments_list(uuid) from public, anon;
revoke all on function public.edukongo_teacher_assignments_self(uuid) from public, anon;
revoke all on function public.edukongo_teacher_assignment_manage(uuid,text,text,text,boolean) from public, anon;
revoke all on function public.edukongo_staff_read(uuid) from public, anon;
revoke all on function public.edukongo_staff_write(uuid,bigint,jsonb) from public, anon;
grant execute on function public.edukongo_teacher_assignments_list(uuid) to authenticated;
grant execute on function public.edukongo_teacher_assignments_self(uuid) to authenticated;
grant execute on function public.edukongo_teacher_assignment_manage(uuid,text,text,text,boolean) to authenticated;
grant execute on function public.edukongo_staff_read(uuid) to authenticated;
grant execute on function public.edukongo_staff_write(uuid,bigint,jsonb) to authenticated;

commit;

             or (v_grade->>'coef')::numeric not between 1 and 10
           ))
           or (v_grade ? 'note' and (
             coalesce(v_grade->>'note','') !~ '^[0-9]+([.][0-9]+)?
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
    v_data:=v_data||p_patch;
  end if;

  update public.edukongo_schools s set data=v_data,version=s.version+1
  where s.id=p_school and s.version=p_version;
  get diagnostics affected = row_count;
  if affected<>1 then raise exception 'Conflit de version. Relancez la synchronisation.' using errcode='40001'; end if;
  return public.edukongo_staff_read(p_school);
end $$;

revoke all on function public.edukongo_teacher_assignments_list(uuid) from public, anon;
revoke all on function public.edukongo_teacher_assignments_self(uuid) from public, anon;
revoke all on function public.edukongo_teacher_assignment_manage(uuid,text,text,text,boolean) from public, anon;
revoke all on function public.edukongo_staff_read(uuid) from public, anon;
revoke all on function public.edukongo_staff_write(uuid,bigint,jsonb) from public, anon;
grant execute on function public.edukongo_teacher_assignments_list(uuid) to authenticated;
grant execute on function public.edukongo_teacher_assignments_self(uuid) to authenticated;
grant execute on function public.edukongo_teacher_assignment_manage(uuid,text,text,text,boolean) to authenticated;
grant execute on function public.edukongo_staff_read(uuid) to authenticated;
grant execute on function public.edukongo_staff_write(uuid,bigint,jsonb) to authenticated;

commit;

             or (v_grade->>'note')::numeric not between 0 and 20
           )) then
          raise exception 'Format de note invalide' using errcode='22023';
        end if;

        if v_grade ? 'devoirs' then
          if jsonb_typeof(v_grade->'devoirs')<>'array'
             or jsonb_array_length(v_grade->'devoirs')<>3 then
            raise exception 'Les trois devoirs sont requis' using errcode='22023';
          end if;
          for v_item in select value from jsonb_array_elements(v_grade->'devoirs') loop
            if jsonb_typeof(v_item)='string' and btrim(v_item#>>'{}')='' then
              continue;
            end if;
            if jsonb_typeof(v_item) not in ('number','string')
               or coalesce(v_item#>>'{}','') !~ '^[0-9]+([.][0-9]+)?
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
    v_data:=v_data||p_patch;
  end if;

  update public.edukongo_schools s set data=v_data,version=s.version+1
  where s.id=p_school and s.version=p_version;
  get diagnostics affected = row_count;
  if affected<>1 then raise exception 'Conflit de version. Relancez la synchronisation.' using errcode='40001'; end if;
  return public.edukongo_staff_read(p_school);
end $$;

revoke all on function public.edukongo_teacher_assignments_list(uuid) from public, anon;
revoke all on function public.edukongo_teacher_assignments_self(uuid) from public, anon;
revoke all on function public.edukongo_teacher_assignment_manage(uuid,text,text,text,boolean) from public, anon;
revoke all on function public.edukongo_staff_read(uuid) from public, anon;
revoke all on function public.edukongo_staff_write(uuid,bigint,jsonb) from public, anon;
grant execute on function public.edukongo_teacher_assignments_list(uuid) to authenticated;
grant execute on function public.edukongo_teacher_assignments_self(uuid) to authenticated;
grant execute on function public.edukongo_teacher_assignment_manage(uuid,text,text,text,boolean) to authenticated;
grant execute on function public.edukongo_staff_read(uuid) to authenticated;
grant execute on function public.edukongo_staff_write(uuid,bigint,jsonb) to authenticated;

commit;

               or (v_item#>>'{}')::numeric not between 0 and 20 then
              raise exception 'Devoir hors barème autorisé' using errcode='22023';
            end if;
          end loop;
        end if;

        if v_grade ? 'composition' then
          if jsonb_typeof(v_grade->'composition')='string'
             and btrim(v_grade->>'composition')='' then
            null;
          elsif jsonb_typeof(v_grade->'composition') in ('number','string')
             and coalesce(v_grade->>'composition','') ~ '^[0-9]+([.][0-9]+)?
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
    v_data:=v_data||p_patch;
  end if;

  update public.edukongo_schools s set data=v_data,version=s.version+1
  where s.id=p_school and s.version=p_version;
  get diagnostics affected = row_count;
  if affected<>1 then raise exception 'Conflit de version. Relancez la synchronisation.' using errcode='40001'; end if;
  return public.edukongo_staff_read(p_school);
end $$;

revoke all on function public.edukongo_teacher_assignments_list(uuid) from public, anon;
revoke all on function public.edukongo_teacher_assignments_self(uuid) from public, anon;
revoke all on function public.edukongo_teacher_assignment_manage(uuid,text,text,text,boolean) from public, anon;
revoke all on function public.edukongo_staff_read(uuid) from public, anon;
revoke all on function public.edukongo_staff_write(uuid,bigint,jsonb) from public, anon;
grant execute on function public.edukongo_teacher_assignments_list(uuid) to authenticated;
grant execute on function public.edukongo_teacher_assignments_self(uuid) to authenticated;
grant execute on function public.edukongo_teacher_assignment_manage(uuid,text,text,text,boolean) to authenticated;
grant execute on function public.edukongo_staff_read(uuid) to authenticated;
grant execute on function public.edukongo_staff_write(uuid,bigint,jsonb) to authenticated;

commit;

             and (v_grade->>'composition')::numeric between 0 and 20 then
            null;
          else
            raise exception 'Composition hors barème autorisé' using errcode='22023';
          end if;
        end if;

        if (v_grade ? 'dispense' and jsonb_typeof(v_grade->'dispense')<>'boolean')
           or (v_grade ? 'absenceJustifiee' and jsonb_typeof(v_grade->'absenceJustifiee')<>'boolean') then
          raise exception 'Statut de note invalide' using errcode='22023';
        end if;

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
    v_data:=v_data||p_patch;
  end if;

  update public.edukongo_schools s set data=v_data,version=s.version+1
  where s.id=p_school and s.version=p_version;
  get diagnostics affected = row_count;
  if affected<>1 then raise exception 'Conflit de version. Relancez la synchronisation.' using errcode='40001'; end if;
  return public.edukongo_staff_read(p_school);
end $$;

revoke all on function public.edukongo_teacher_assignments_list(uuid) from public, anon;
revoke all on function public.edukongo_teacher_assignments_self(uuid) from public, anon;
revoke all on function public.edukongo_teacher_assignment_manage(uuid,text,text,text,boolean) from public, anon;
revoke all on function public.edukongo_staff_read(uuid) from public, anon;
revoke all on function public.edukongo_staff_write(uuid,bigint,jsonb) from public, anon;
grant execute on function public.edukongo_teacher_assignments_list(uuid) to authenticated;
grant execute on function public.edukongo_teacher_assignments_self(uuid) to authenticated;
grant execute on function public.edukongo_teacher_assignment_manage(uuid,text,text,text,boolean) to authenticated;
grant execute on function public.edukongo_staff_read(uuid) to authenticated;
grant execute on function public.edukongo_staff_write(uuid,bigint,jsonb) to authenticated;

commit;
