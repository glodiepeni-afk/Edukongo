-- PROPOSITION D'AUDIT — ne pas appliquer en production sans revue.
-- Ferme une demande OTP si l'envoi de l'e-mail échoue, afin de ne pas
-- bloquer inutilement l'utilisateur pendant le délai anti-doublon.
create or replace function public.edukongo_manual_payment_email_failed(
  p_request_id uuid
)
returns boolean
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if auth.uid() is null then
    raise exception 'Connexion requise' using errcode = '42501';
  end if;

  update public.edukongo_manual_payment_requests
     set status = 'expired',
         otp_hash = null,
         otp_expires_at = null
   where id = p_request_id
     and created_by = auth.uid()
     and status = 'pending_email_verification';

  return found;
end
$function$;

revoke all on function public.edukongo_manual_payment_email_failed(uuid) from public, anon;
grant execute on function public.edukongo_manual_payment_email_failed(uuid) to authenticated;
