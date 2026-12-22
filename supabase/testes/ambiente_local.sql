-- Imita o mínimo do Supabase para testar o schema num PostgreSQL comum. NÃO execute no Supabase.
create role anon nologin;
create role authenticated nologin;
create schema auth;
create table auth.users (id uuid primary key, raw_user_meta_data jsonb);
create function auth.uid() returns uuid language sql stable as
  $$ select nullif(current_setting('app.uid', true), '')::uuid $$;
grant usage on schema auth, public to anon, authenticated;
create publication supabase_realtime;
