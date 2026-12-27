-- EduKongo : migration du paiement mensuel vers le paiement trimestriel.
-- Tarif trimestriel : 2 600 FCFA pour 3 mois.
-- Les anciennes commandes à 1 600 FCFA restent validables pendant leur traitement.
begin;
alter table public.edukongo_payment_orders alter column amount set default 2600;
alter table public.edukongo_payment_orders drop constraint if exists edukongo_payment_orders_amount_check;
alter table public.edukongo_payment_orders add constraint edukongo_payment_orders_amount_check check (amount in (1600,2600,4800));
alter table public.edukongo_manual_payment_requests alter column amount set default 2600;
alter table public.edukongo_manual_payment_requests drop constraint if exists edukongo_manual_payment_requests_amount_check;
alter table public.edukongo_manual_payment_requests add constraint edukongo_manual_payment_requests_amount_check check (amount in (1600,2600));
alter table public.edukongo_school_subscriptions alter column amount set default 2600;
alter table public.edukongo_school_subscriptions alter column plan_name set default 'Abonnement trimestriel';
alter table public.edukongo_platform_plans drop constraint if exists edukongo_platform_plans_billing_period_check;
alter table public.edukongo_platform_plans add constraint edukongo_platform_plans_billing_period_check
 check (billing_period in ('monthly','quarterly','yearly','one_time'));

create or replace function public.edukongo_payment_apply_callback(p_reference text,p_status text,p_amount integer,p_provider text,p_payload jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $function$
declare v_order public.edukongo_payment_orders; v_period interval; v_plan text;
begin
 select * into v_order from public.edukongo_payment_orders where openpay_reference=p_reference for update;
 if not found then raise exception 'Référence de paiement inconnue'; end if;
 if p_amount <> v_order.amount or p_provider <> v_order.provider then raise exception 'Montant ou opérateur non conforme'; end if;
 v_period := case when v_order.amount in (2600,4800) then interval '3 months' else interval '30 days' end;
 v_plan := case when v_order.amount in (2600,4800) then 'Abonnement trimestriel' else 'Ancien abonnement mensuel' end;
 if p_status='success' then
   if v_order.status <> 'success' then
     update public.edukongo_payment_orders set status='success',paid_at=coalesce(paid_at,now()),raw_callback=coalesce(p_payload,'{}'::jsonb),updated_at=now() where id=v_order.id;
     insert into public.edukongo_school_subscriptions(school_id,status,plan_name,amount,currency,started_at,expires_at,last_payment_reference,updated_at)
     values(v_order.school_id,'active',v_plan,v_order.amount,'XAF',now(),now()+v_period,p_reference,now())
     on conflict (school_id) do update set status='active',plan_name=excluded.plan_name,amount=excluded.amount,currency='XAF',
       started_at=coalesce(public.edukongo_school_subscriptions.started_at,now()),
       expires_at=greatest(coalesce(public.edukongo_school_subscriptions.expires_at,now()),now())+v_period,
       last_payment_reference=p_reference,updated_at=now();
   end if;
 elsif p_status in ('failed','cancelled') then
   update public.edukongo_payment_orders set status=case when p_status='cancelled' then 'cancelled' else 'failed' end,raw_callback=coalesce(p_payload,'{}'::jsonb),updated_at=now()
   where id=v_order.id and status <> 'success';
 else
   update public.edukongo_payment_orders set status='pending',raw_callback=coalesce(p_payload,'{}'::jsonb),updated_at=now() where id=v_order.id and status <> 'success';
 end if;
 return jsonb_build_object('received',true,'order_id',v_order.id,'status',p_status);
end $function$;

create or replace function public.edukongo_manual_payment_owner_decide(p_request_id uuid,p_approve boolean,p_note text default '')
returns jsonb language plpgsql security definer set search_path = '' as $function$
declare v public.edukongo_manual_payment_requests; v_exp timestamptz; v_period interval; v_plan text;
begin
 if not public.edukongo_platform_owner_check() then raise exception 'Accès propriétaire refusé' using errcode='42501'; end if;
 select * into v from public.edukongo_manual_payment_requests where id=p_request_id for update;
 if not found then raise exception 'Demande introuvable'; end if;
 if v.status<>'pending_owner_review' then raise exception 'Cette demande n’est plus en attente'; end if;
 v_period := case when v.amount in (2600,4800) then interval '3 months' else interval '30 days' end;
 v_plan := case when v.amount in (2600,4800) then 'Abonnement trimestriel' else 'Ancien abonnement mensuel' end;
 if p_approve then
   insert into public.edukongo_school_subscriptions(school_id,status,plan_name,amount,currency,started_at,expires_at,last_payment_reference,updated_at)
   values(v.school_id,'active',v_plan,v.amount,'XAF',now(),now()+v_period,'MTN-MANUAL-'||v.transaction_reference,now())
   on conflict(school_id) do update set status='active',plan_name=excluded.plan_name,amount=excluded.amount,currency='XAF',
     started_at=coalesce(public.edukongo_school_subscriptions.started_at,now()),
     expires_at=greatest(coalesce(public.edukongo_school_subscriptions.expires_at,now()),now())+v_period,
     last_payment_reference='MTN-MANUAL-'||v.transaction_reference,updated_at=now()
   returning expires_at into v_exp;
   update public.edukongo_manual_payment_requests set status='approved',reviewed_at=now(),reviewed_by=auth.uid(),review_note=left(coalesce(p_note,''),1000) where id=v.id;
   perform public.edukongo_platform_owner_audit_write('manual_mtn_payment_approved','manual_payment',v.id::text,jsonb_build_object('school_id',v.school_id,'amount',v.amount,'transaction_reference',v.transaction_reference));
   return jsonb_build_object('success',true,'status','approved','expires_at',v_exp);
 else
   update public.edukongo_manual_payment_requests set status='rejected',reviewed_at=now(),reviewed_by=auth.uid(),review_note=left(coalesce(p_note,''),1000) where id=v.id;
   perform public.edukongo_platform_owner_audit_write('manual_mtn_payment_rejected','manual_payment',v.id::text,jsonb_build_object('school_id',v.school_id,'reason',left(coalesce(p_note,''),1000)));
   return jsonb_build_object('success',true,'status','rejected');
 end if;
end $function$;
commit;
