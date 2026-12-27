-- PROPOSITION D'AUDIT — NE PAS EXÉCUTER DIRECTEMENT EN PRODUCTION.
-- Objectif : conserver les tentatives OTP et l'état expiré.
-- À valider sur une base Supabase isolée avant toute migration.
-- La signature, SECURITY DEFINER, search_path vide et les GRANT existants sont conservés.

begin;

create or replace function public.edukongo_manual_payment_verify(
  p_request_id uuid,
  p_otp_hash text
)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v public.edukongo_manual_payment_requests;
  v_attempts integer;
begin
  if coalesce(p_otp_hash, '') !~ '^[a-f0-9]{64}$' then
    raise exception 'Code invalide';
  end if;

  select *
    into v
    from public.edukongo_manual_payment_requests
   where id = p_request_id
     and created_by = auth.uid()
   for update;

  if not found then
    raise exception 'Demande introuvable' using errcode = '42501';
  end if;

  if v.status <> 'pending_email_verification' then
    return jsonb_build_object(
      'success', false,
      'code', 'not_pending',
      'message', 'Cette demande a déjà été vérifiée ou clôturée.'
    );
  end if;

  if v.otp_expires_at is null or v.otp_expires_at <= now() then
    update public.edukongo_manual_payment_requests
       set status = 'expired',
           otp_hash = null,
           otp_expires_at = null
     where id = v.id;

    return jsonb_build_object(
      'success', false,
      'code', 'expired',
      'message', 'Code expiré. Recommencez la demande.'
    );
  end if;

  if v.otp_attempts >= 5 then
    update public.edukongo_manual_payment_requests
       set status = 'expired',
           otp_hash = null,
           otp_expires_at = null
     where id = v.id;

    return jsonb_build_object(
      'success', false,
      'code', 'too_many_attempts',
      'message', 'Trop de tentatives. Recommencez la demande.',
      'attempts_remaining', 0
    );
  end if;

  if v.otp_hash is distinct from p_otp_hash then
    v_attempts := v.otp_attempts + 1;

    update public.edukongo_manual_payment_requests
       set otp_attempts = v_attempts,
           status = case when v_attempts >= 5 then 'expired' else status end,
           otp_hash = case when v_attempts >= 5 then null else otp_hash end,
           otp_expires_at = case when v_attempts >= 5 then null else otp_expires_at end
     where id = v.id;

    if v_attempts >= 5 then
      return jsonb_build_object(
        'success', false,
        'code', 'too_many_attempts',
        'message', 'Trop de tentatives. Recommencez la demande.',
        'attempts_remaining', 0
      );
    end if;

    return jsonb_build_object(
      'success', false,
      'code', 'incorrect_code',
      'message', 'Code incorrect.',
      'attempts_remaining', 5 - v_attempts
    );
  end if;

  update public.edukongo_manual_payment_requests
     set status = 'pending_owner_review',
         verified_at = now(),
         otp_hash = null,
         otp_expires_at = null
   where id = v.id;

  return jsonb_build_object(
    'success', true,
    'status', 'pending_owner_review'
  );
end
$function$;

commit;
