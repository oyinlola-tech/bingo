-- Pending email verification is separate from accounts and leaderboard profiles.
create table auth.pending_signups (
 email text primary key check(email=lower(email)),
 id uuid not null unique,
 username text not null check(username ~ '^[A-Za-z0-9_]{3,16}$'),
 password_hash text not null,
 code_hash text not null,
 code_expires_at timestamptz not null,
 attempts integer not null default 0 check(attempts >= 0),
 expires_at timestamptz not null,
 created_at timestamptz not null default now()
);
create index pending_signups_expiry on auth.pending_signups(expires_at);
revoke all on auth.pending_signups from public;
-- Reserve names case-insensitively while verification is pending.
create unique index pending_signups_username_lower on auth.pending_signups(lower(username));
