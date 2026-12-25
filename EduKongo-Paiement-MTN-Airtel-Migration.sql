-- EduKongo : ajout du choix MTN / Airtel au paiement manuel existant.
-- À exécuter après EduKongo-Paiement-MTN-Manuel.sql.
begin;
alter table public.edukongo_manual_payment_requests add column if not exists provider text not null default 'MTN';
alter table public.edukongo_manual_payment_requests drop constraint if exists edukongo_manual_payment_requests_provider_check;
alter table public.edukongo_manual_payment_requests add constraint edukongo_manual_payment_requests_provider_check check (provider in ('MTN','AIRTEL'));
drop function if exists public.edukongo_manual_payment_create(uuid,text,text,text,text);
create or replace function public.edukongo_manual_payment_create(
 p_school_id uuid,p_email text,p_phone text,p_provider text,p_reference text,p_otp_hash text
) returns jsonb language plpgsql security definer set search_path='' as $$
declare v_id uuid;
begin
 if auth.uid() is null then raise exception 'Connexion requise' using errcode='42501'; end if;
 if not exists(select 1 from public.edukongo_school_admins a where a.school_id=p_school_id and a.user_id=auth.uid()) then raise exception 'Vous ne gérez pas cette école' using errcode='42501'; end if;
 if exists(select 1 from public.edukongo_platform_school_controls c where c.school_id=p_school_id and c.status='suspended') then raise exception 'Cet établissement est suspendu'; end if;
 if p_phone !~ '^242[0-9]{9}$' or p_provider not in ('MTN','AIRTEL') or char_length(trim(coalesce(p_reference,''))) not between 4 and 120 or p_otp_hash !~ '^[a-f0-9]{64}$' then raise exception 'Informations de paiement invalides'; end if;
 if exists(select 1 from public.edukongo_manual_payment_requests where created_by=auth.uid() and status in ('pending_email_verification','pending_owner_review') and created_at>now()-interval '15 minutes') then raise exception 'Une demande est déjà en cours. Réessayez dans quelques minutes.'; end if;
 insert into public.edukongo_manual_payment_requests(school_id,created_by,requester_email,customer_phone,provider,transaction_reference,otp_hash,otp_expires_at)
 values(p_school_id,auth.uid(),lower(trim(p_email)),p_phone,p_provider,trim(p_reference),p_otp_hash,now()+interval '10 minutes') returning id into v_id;
 return jsonb_build_object('request_id',v_id,'expires_in_seconds',600);
end $$;
revoke all on function public.edukongo_manual_payment_create(uuid,text,text,text,text,text) from public,anon;
grant execute on function public.edukongo_manual_payment_create(uuid,text,text,text,text,text) to authenticated;
commit;
