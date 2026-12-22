-- Standalone account storage. The database must be dedicated to Bingo.
create schema auth;
create function auth.uid() returns uuid language sql stable set search_path='' as $$
 select nullif(current_setting('bingo.user_id',true),'')::uuid
$$;
create table auth.users (
 id uuid primary key default gen_random_uuid(),
 email text not null unique check (email=lower(email)),
 encrypted_password text not null,
 email_confirmed_at timestamptz,
 raw_user_meta_data jsonb not null,
 created_at timestamptz not null default now()
);
create table auth.email_codes (
 user_id uuid not null references auth.users(id) on delete cascade,
 purpose text not null check (purpose in ('signup','recovery')),
 code_hash text not null, expires_at timestamptz not null,
 attempts integer not null default 0, primary key(user_id,purpose)
);
revoke all on schema auth from public;
revoke all on all tables in schema auth from public;
revoke execute on function auth.uid() from public;
