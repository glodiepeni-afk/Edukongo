-- PostgreSQL local UNIQUEMENT : imite le strict minimum de Supabase.
create schema auth;
create table auth.users(id uuid primary key, email text, email_confirmed_at timestamptz default now(), raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql as $$ select nullif(current_setting('t.uid',true),'')::uuid $$;
create function auth.jwt() returns jsonb language sql as $$ select '{}'::jsonb $$;
do $roles$
begin
  create role anon;
exception when duplicate_object then null;
end $roles$;
do $roles$
begin
  create role authenticated;
exception when duplicate_object then null;
end $roles$;
grant usage on schema auth, public to authenticated;
