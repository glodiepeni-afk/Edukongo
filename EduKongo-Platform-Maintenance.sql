-- EduKongo — messages publics aux établissements et mode maintenance global.
-- Migration déjà appliquée au projet Supabase EduKongo (ref: zuqaabqievjkjjquyjfj).
-- Ce fichier conserve le SQL de référence pour les futures installations.

create table if not exists public.edukongo_platform_maintenance (
  singleton boolean primary key default true check (singleton),
  enabled boolean not null default false,
  message text not null default 'EduKongo est temporairement indisponible pour maintenance. Merci de revenir un peu plus tard.',
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);
alter table public.edukongo_platform_maintenance enable row level security;
revoke all on public.edukongo_platform_maintenance from anon, authenticated;
insert into public.edukongo_platform_maintenance(singleton,enabled)
values (true,false) on conflict(singleton) do nothing;

create or replace function public.edukongo_platform_maintenance_status()
returns jsonb language sql stable security definer set search_path=public
as $$
  select jsonb_build_object('enabled',m.enabled,'message',m.message,'updated_at',m.updated_at)
  from public.edukongo_platform_maintenance m where m.singleton=true
$$;
revoke all on function public.edukongo_platform_maintenance_status() from public;
grant execute on function public.edukongo_platform_maintenance_status() to anon, authenticated;

create or replace function public.edukongo_platform_owner_set_maintenance(p_enabled boolean,p_message text default null)
returns jsonb language plpgsql security definer set search_path=public,auth
as $$
declare result jsonb;
begin
  if not public.edukongo_platform_owner_check() then raise exception 'Accès réservé au propriétaire de la plateforme.'; end if;
  update public.edukongo_platform_maintenance
  set enabled=coalesce(p_enabled,false),
      message=left(trim(coalesce(nullif(p_message,''),'EduKongo est temporairement indisponible pour maintenance. Merci de revenir un peu plus tard.')),1000),
      updated_at=now(),updated_by=auth.uid()
  where singleton=true;
  select jsonb_build_object('enabled',enabled,'message',message,'updated_at',updated_at)
  into result from public.edukongo_platform_maintenance where singleton=true;
  insert into public.edukongo_platform_audit(actor,action,target_type,target_id,details)
  values(auth.uid(),case when p_enabled then 'maintenance_enabled' else 'maintenance_disabled' end,
    'platform','global',jsonb_build_object('message',result->>'message'));
  return result;
end;
$$;
revoke all on function public.edukongo_platform_owner_set_maintenance(boolean,text) from public,anon;
grant execute on function public.edukongo_platform_owner_set_maintenance(boolean,text) to authenticated;

create or replace function public.edukongo_platform_public_announcements(p_audience text default 'directors')
returns jsonb language plpgsql stable security definer set search_path=public
as $$
begin
  if coalesce(p_audience,'directors') not in ('all','directors','students') then raise exception 'Public cible invalide.'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id',a.id,'title',a.title,'body',a.body,'audience',a.audience,'created_at',a.created_at) order by a.created_at desc)
    from public.edukongo_platform_announcements a
    where a.published=true and a.audience in ('all',coalesce(p_audience,'directors'))
  ),'[]'::jsonb);
end;
$$;
revoke all on function public.edukongo_platform_public_announcements(text) from public;
grant execute on function public.edukongo_platform_public_announcements(text) to anon, authenticated;
