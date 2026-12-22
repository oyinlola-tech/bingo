-- Additive security controls. Existing results and profiles are retained.
create table if not exists public.account_trust (
 user_id uuid primary key references auth.users(id) on delete cascade,
 email_hash text not null unique, status text not null default 'approved'
  check(status in ('approved','review','blocked')),
 verified_at timestamptz not null, created_at timestamptz not null default now()
);
create table if not exists public.app_sessions (
 id_hash text primary key, user_id uuid not null references auth.users(id) on delete cascade,
 created_at timestamptz not null default now(), seen_at timestamptz not null default now(),
 expires_at timestamptz not null default now()+interval '12 hours', revoked_at timestamptz
);
create index if not exists app_sessions_user on public.app_sessions(user_id,created_at desc);
create table if not exists public.security_events (
 id uuid primary key default gen_random_uuid(), user_id uuid references auth.users(id) on delete cascade,
 room_id uuid references public.game_rooms(id), reason text not null, created_at timestamptz not null default now()
);
alter table public.account_trust enable row level security;
alter table public.app_sessions enable row level security;
alter table public.security_events enable row level security;
revoke all on public.account_trust,public.app_sessions,public.security_events from anon,authenticated;
alter table public.game_room_players add column if not exists network_hash text;
alter table public.game_results add column if not exists ranked boolean not null default true;
alter table public.game_results add column if not exists ranking_reason text;
create index if not exists results_ranked_winner on public.game_results(winner_id,completed_at desc) where ranked;
create index if not exists results_ranked_loser on public.game_results(loser_id,completed_at desc) where ranked;

create or replace function public.establish_trust(u uuid, fingerprint text) returns text
language plpgsql security definer set search_path='' as $$
declare verified timestamptz; existing uuid; state text;
begin
 select email_confirmed_at into verified from auth.users where id=u;
 if verified is null then return 'blocked'; end if;
 perform pg_advisory_xact_lock(hashtextextended(fingerprint,41));
 if exists(select 1 from public.account_trust where user_id=u and email_hash<>fingerprint) then
  update public.account_trust set status='review' where user_id=u;
  insert into public.security_events(user_id,reason) values(u,'email_identity_changed');
  return 'review';
 end if;
 select user_id,status into existing,state from public.account_trust where email_hash=fingerprint;
 if existing is not null and existing<>u then
  insert into public.security_events(user_id,reason) values(u,'duplicate_email_identity');
  return 'blocked';
 end if;
 insert into public.account_trust(user_id,email_hash,verified_at) values(u,fingerprint,verified)
 on conflict(user_id) do nothing;
 select status into state from public.account_trust where user_id=u;
 return coalesce(state,'blocked');
end $$;
create or replace function public.create_app_session(u uuid, h text) returns void
language plpgsql security definer set search_path='' as $$
begin
 perform pg_advisory_xact_lock(hashtextextended(u::text,42));
 if not exists(select 1 from public.account_trust where user_id=u and status='approved') then
  raise exception 'Account unavailable';
 end if;
 update public.app_sessions set revoked_at=now() where user_id=u and revoked_at is null and
  (expires_at<=now() or seen_at<now()-interval '30 minutes' or id_hash in (
   select id_hash from public.app_sessions where user_id=u and revoked_at is null
   order by created_at desc offset 2));
 insert into public.app_sessions(id_hash,user_id) values(h,u);
end $$;
create or replace function public.check_app_session(u uuid,h text) returns boolean
language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from public.app_sessions s join public.account_trust t on t.user_id=s.user_id
  where s.id_hash=h and s.user_id=u and s.revoked_at is null and s.expires_at>now()
   and s.seen_at>now()-interval '30 minutes' and t.status='approved') then return false; end if;
 update public.app_sessions set seen_at=now() where id_hash=h and seen_at<now()-interval '1 minute';
 return true;
end $$;
create or replace function public.revoke_app_session(u uuid,h text,all_sessions boolean) returns void
language sql security definer set search_path='' as $$
 update public.app_sessions set revoked_at=now() where user_id=u and (all_sessions or id_hash=h) and revoked_at is null
$$;
create or replace function public.secure_room_action(action text,payload jsonb,actor uuid,network text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb; r uuid;
begin
 if not exists(select 1 from public.account_trust where user_id=actor and status='approved') then raise exception 'Account unavailable'; end if;
 if payload ? 'id' then
  r := (payload->>'id')::uuid;
  update public.game_room_players set network_hash=network where room_id=r and user_id=actor;
 end if;
 result := public.room_action(action,payload,actor);
 if result ? 'id' then
  update public.game_room_players set network_hash=network where room_id=(result->>'id')::uuid and user_id=actor;
 end if;
 if result->>'phase'='completed' then
  result := result || coalesce((select jsonb_build_object('ranked',ranked,'ranking_reason',ranking_reason)
   from public.game_results where room_id=(result->>'id')::uuid),'{}'::jsonb);
 end if;
 return result;
end $$;

create or replace function public.record_bingo_result(r uuid,w integer) returns void
language plpgsql security definer set search_path='' as $$
declare winner_id uuid; loser_id uuid; a uuid; b uuid; net_a text; net_b text; why text; calls integer; finish text;
begin
 select user_id,network_hash into winner_id,net_a from public.game_room_players where room_id=r and seat=w;
 select user_id,network_hash into loser_id,net_b from public.game_room_players where room_id=r and seat=1-w;
 a := least(winner_id,loser_id); b := greatest(winner_id,loser_id);
 -- Serialize overlapping results across rooms before checking rolling limits.
 perform pg_advisory_xact_lock(hashtextextended(a::text,43));
 perform pg_advisory_xact_lock(hashtextextended(b::text,43));
 select cardinality(called),finish_reason into calls,finish from public.game_rooms where id=r;
 if net_a is null or net_b is null then why := 'missing_network_evidence';
 elsif net_a=net_b then why := 'shared_network';
 elsif finish is not null then why := 'disconnect';
 elsif calls<12 then why := 'short_match';
 elsif (select count(*) from public.account_trust where user_id in (a,b) and status='approved'
   and verified_at<=now()-interval '24 hours')<>2 then why := 'new_or_restricted_account';
 elsif exists(select 1 from public.game_results x where x.ranked and completed_at>now()-interval '24 hours'
   and ((x.winner_id=a and x.loser_id=b) or (x.winner_id=b and x.loser_id=a))) then why := 'repeat_opponent';
 elsif exists(select 1 from (values(a),(b)) as player(id) where
   (select count(*) from public.game_results x where x.ranked and x.completed_at>now()-interval '24 hours'
     and player.id in (x.winner_id,x.loser_id))>=5) then why := 'daily_rank_limit';
 end if;
 insert into public.game_results(room_id,winner_id,loser_id,ranked,ranking_reason)
 values(r,winner_id,loser_id,why is null,why);
 if why is not null then
  insert into public.security_events(user_id,room_id,reason) values(winner_id,r,why),(loser_id,r,why);
  return;
 end if;
 update public.player_statistics set wins=wins+1,games=games+1,streak=streak+1,
  best_streak=greatest(best_streak,streak+1) where user_id=winner_id;
 update public.player_statistics set games=games+1,streak=0 where user_id=loser_id;
end $$;
create or replace function public.my_history(offset_n integer) returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) from (
 select r.room_id,r.completed_at,(r.winner_id=auth.uid()) as won,r.ranked,r.ranking_reason,p.username as opponent
 from public.game_results r join public.profiles p on p.id=case when r.winner_id=auth.uid() then r.loser_id else r.winner_id end
 where auth.uid() in (r.winner_id,r.loser_id) order by r.completed_at desc
 offset greatest(0,offset_n) limit 25) x
$$;
create or replace function public.my_profile() returns jsonb language sql stable security definer set search_path='' as $$
 select to_jsonb(p) || jsonb_build_object('wins',s.wins,'games',s.games,'streak',s.streak,'best_streak',s.best_streak,
 'completed_games',(select count(*) from public.game_results where p.id in (winner_id,loser_id)),
 'rank',(select count(*)+1 from public.player_statistics t join public.profiles q on q.id=t.user_id
 where (t.wins,coalesce(t.wins::numeric/nullif(t.games,0),-1),t.best_streak) >
 (s.wins,coalesce(s.wins::numeric/nullif(s.games,0),-1),s.best_streak)
 or ((t.wins,coalesce(t.wins::numeric/nullif(t.games,0),-1),t.best_streak) =
 (s.wins,coalesce(s.wins::numeric/nullif(s.games,0),-1),s.best_streak) and q.id<p.id)))
 from public.profiles p join public.player_statistics s on s.user_id=p.id where p.id=auth.uid()
$$;
alter table public.api_limits add column if not exists updated_at timestamptz not null default now();
create or replace function public.limit_request(k text,max_count integer,seconds integer) returns boolean
language plpgsql security definer set search_path='' as $$
declare n integer; b bigint := floor(extract(epoch from now()) / seconds);
begin
 insert into public.api_limits(key,bucket,count,updated_at) values(k,b,1,now())
 on conflict(key) do update set bucket=b,count=case when api_limits.bucket=b then api_limits.count+1 else 1 end,updated_at=now()
 returning count into n;
 return n <= max_count;
end $$;
create or replace function public.prune_security() returns void language plpgsql security definer set search_path='' as $$
begin
 delete from public.api_limits where updated_at<now()-interval '2 days';
 delete from public.app_sessions where expires_at<now()-interval '7 days';
 delete from public.recovery_grants where expires_at<now();
 delete from public.abuse_signals where last_seen<now()-interval '30 days';
 update public.game_room_players set network_hash=null where network_hash is not null and room_id in
  (select id from public.game_rooms where created_at<now()-interval '48 hours' and status<>'playing');
end $$;
-- Restrict all new privileged entry points.
revoke execute on function public.establish_trust(uuid,text),public.create_app_session(uuid,text),
 public.check_app_session(uuid,text),public.revoke_app_session(uuid,text,boolean),
 public.secure_room_action(text,jsonb,uuid,text),public.prune_security(),public.record_bingo_result(uuid,integer),
 public.room_action(text,jsonb,uuid),public.room_snapshot(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.establish_trust(uuid,text),public.create_app_session(uuid,text),
 public.check_app_session(uuid,text),public.revoke_app_session(uuid,text,boolean),
 public.secure_room_action(text,jsonb,uuid,text),public.prune_security() to service_role;

create table if not exists public.abuse_signals (
 fingerprint text not null, reason text not null, hits bigint not null default 1,
 first_seen timestamptz not null default now(), last_seen timestamptz not null default now(),
 primary key(fingerprint,reason)
);
alter table public.abuse_signals enable row level security;
revoke all on public.abuse_signals from anon,authenticated;
create or replace function public.log_abuse(f text,r text) returns void
language sql security definer set search_path='' as $$
 insert into public.abuse_signals(fingerprint,reason) values(f,r)
 on conflict(fingerprint,reason) do update set hits=abuse_signals.hits+1,last_seen=now()
$$;
revoke execute on function public.log_abuse(text,text) from public,anon,authenticated;
grant execute on function public.log_abuse(text,text) to service_role;
