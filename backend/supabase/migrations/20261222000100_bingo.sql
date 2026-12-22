create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create table public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 username text not null check (username ~ '^[A-Za-z0-9_]{3,16}$'),
 avatar_idx integer not null default 0 check (avatar_idx between 0 and 5),
 created_at timestamptz not null default now()
);
create unique index profiles_username_lower on public.profiles(lower(username));
create table public.player_statistics (
 user_id uuid primary key references public.profiles(id),
 wins integer not null default 0, games integer not null default 0,
 streak integer not null default 0, best_streak integer not null default 0,
 check (wins >= 0 and games >= wins and streak >= 0 and best_streak >= streak)
);
create function public.handle_new_user() returns trigger language plpgsql security definer set search_path = '' as $$
begin
 insert into public.profiles(id,username) values(new.id,new.raw_user_meta_data->>'username');
 insert into public.player_statistics(user_id) values(new.id);
 return new;
end $$;
create trigger create_bingo_profile after insert on auth.users for each row execute function public.handle_new_user();

create index statistics_ranking on public.player_statistics
 (wins desc, (wins::numeric/nullif(games,0)) desc nulls last, best_streak desc, user_id);
create table public.game_rooms (
 id uuid primary key default gen_random_uuid(), code text not null unique,
 host_id uuid not null references public.profiles(id),
 status text not null default 'waiting' check(status in ('waiting','ready','playing','completed','cancelled','expired')),
 expires_at timestamptz not null, created_at timestamptz not null default now(),
 turn integer not null default 0 check(turn in (0,1)), called integer[] not null default '{}',
 winner integer check(winner in (0,1)), finish_reason text, revision bigint not null default 0,
 next_room_id uuid references public.game_rooms(id),
 rematch boolean[] not null default '{false,false}'
);
create table public.game_room_players (
 room_id uuid not null references public.game_rooms(id), user_id uuid not null references public.profiles(id),
 seat integer not null check(seat in (0,1)), ready boolean not null default false,
 last_seen timestamptz not null default now(),
 primary key(room_id,seat), unique(room_id,user_id)
);
create index room_members_user on public.game_room_players(user_id,room_id);
create table public.game_boards (
 room_id uuid not null, seat integer not null, board integer[] not null,
 primary key(room_id,seat), foreign key(room_id,seat) references public.game_room_players(room_id,seat) on delete cascade
);
create table public.game_moves (
 room_id uuid not null references public.game_rooms(id), turn_index integer not null,
 number integer not null check(number between 1 and 25), seat integer not null check(seat in (0,1)),
 created_at timestamptz not null default now(), primary key(room_id,turn_index), unique(room_id,number)
);
create table public.game_results (
 room_id uuid primary key references public.game_rooms(id),
 winner_id uuid not null references public.profiles(id), loser_id uuid not null references public.profiles(id),
 completed_at timestamptz not null default now()
);
create index results_winner on public.game_results(winner_id,completed_at desc);
create index results_loser on public.game_results(loser_id,completed_at desc);
create table public.api_limits (key text primary key, bucket bigint not null, count integer not null);
alter table public.profiles enable row level security;
alter table public.player_statistics enable row level security;
alter table public.game_rooms enable row level security;
alter table public.game_room_players enable row level security;
alter table public.game_boards enable row level security;
alter table public.game_moves enable row level security;
alter table public.game_results enable row level security;
alter table public.api_limits enable row level security;
create policy profiles_read on public.profiles for select to authenticated using (true);
create policy stats_read on public.player_statistics for select to authenticated using (true);
create function public.is_room_member(r uuid) returns boolean language sql stable security definer set search_path = '' as $$
 select exists(select 1 from public.game_room_players where room_id=r and user_id=auth.uid())
$$;
create policy room_read on public.game_rooms for select to authenticated using (public.is_room_member(id));
-- No direct board or move access. Snapshots expose only the caller's board.
revoke all on public.profiles, public.player_statistics, public.game_rooms, public.game_room_players,
 public.game_boards, public.game_moves, public.game_results, public.api_limits from anon, authenticated;
grant select on public.profiles, public.player_statistics, public.game_rooms to authenticated;
-- Realtime publishes only the room row, which contains no private boards.
alter publication supabase_realtime add table public.game_rooms;

create function public.limit_request(k text, max_count integer, seconds integer) returns boolean
language plpgsql security definer set search_path = '' as $$
declare n integer; b bigint := floor(extract(epoch from now()) / seconds);
begin
 insert into public.api_limits(key,bucket,count) values(k,b,1)
 on conflict(key) do update set bucket=b, count=case when api_limits.bucket=b then api_limits.count+1 else 1 end
 returning count into n;
 return n <= max_count;
end $$;
create function public.lookup_email(username_input text) returns text language sql stable security definer set search_path = '' as $$
 select u.email::text from auth.users u join public.profiles p on p.id=u.id
 where lower(p.username)=lower(username_input) and u.email_confirmed_at is not null
$$;
create function public.bingo_lines(b integer[], c integer[]) returns integer[] language plpgsql immutable set search_path = '' as $$
declare i integer; j integer; ok boolean; out_lines integer[] := '{}'; idx integer;
begin
 for i in 0..11 loop
  ok := true;
  for j in 0..4 loop
   idx := case when i<5 then i*5+j when i<10 then j*5+i-5 when i=10 then j*6 else (j+1)*4 end;
   if not (b[idx+1] = any(c)) then ok := false; end if;
  end loop;
  if ok then out_lines := array_append(out_lines,i); end if;
 end loop;
 return out_lines;
end $$;
create function public.room_snapshot(r uuid, actor uuid default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare g public.game_rooms; s integer; result jsonb;
begin
 select seat into s from public.game_room_players where room_id=r and user_id=coalesce(actor,auth.uid());
 if s is null then raise exception 'Room unavailable'; end if;
 select * into g from public.game_rooms where id=r;
 select jsonb_build_object('id',g.id,'code',g.code,'phase',g.status,'seat_idx',s,'current_turn',g.turn,
 'starting_player',0,'called_numbers',g.called,'called_by',array(select seat from public.game_moves where room_id=r order by turn_index),'winner',g.winner,'finish_reason',g.finish_reason,'revision',g.revision,'votes',g.rematch,
 'next_room_id',g.next_room_id,'expires_at',g.expires_at,'players',coalesce(jsonb_agg(jsonb_build_object('name',p.username,'avatar_idx',p.avatar_idx,
 'ready',m.ready,'connected',m.last_seen>now()-interval '30 seconds','bingo_count',case when b.board is null then 0 else least(5,cardinality(public.bingo_lines(b.board,g.called))) end) order by m.seat),'[]'::jsonb))
 into result from public.game_room_players m join public.profiles p on p.id=m.user_id
 left join public.game_boards b on b.room_id=m.room_id and b.seat=m.seat where m.room_id=r;
 return result || jsonb_build_object('board',(select board from public.game_boards where room_id=r and seat=s),
 'your_completed_lines',coalesce((select to_jsonb(public.bingo_lines(board,g.called)) from public.game_boards where room_id=r and seat=s),'[]'::jsonb));
end $$;

create function public.record_bingo_result(r uuid, w integer) returns void language plpgsql security definer set search_path = '' as $$
declare winner_id uuid; loser_id uuid;
begin
 select user_id into winner_id from public.game_room_players where room_id=r and seat=w;
 select user_id into loser_id from public.game_room_players where room_id=r and seat=1-w;
 insert into public.game_results(room_id,winner_id,loser_id) values(r,winner_id,loser_id);
 update public.player_statistics set wins=wins+1,games=games+1,streak=streak+1,
  best_streak=greatest(best_streak,streak+1) where user_id=winner_id;
 update public.player_statistics set games=games+1,streak=0 where user_id=loser_id;
end $$;
revoke execute on function public.record_bingo_result(uuid,integer) from public,anon,authenticated;
create function public.room_action(action text, payload jsonb, actor uuid default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare u uuid := coalesce(actor,auth.uid()); g public.game_rooms; s integer; r uuid; n integer; b integer[]; w integer; other_id uuid; winner_id uuid; loser_id uuid; code_value text; duration integer;
begin
 if u is null then raise exception 'Authentication required'; end if;
 if action <> 'snapshot' and not public.limit_request('game:' || u::text,120,60) then raise exception 'Too many requests'; end if;
 if action='create' then
  duration := coalesce((payload->>'minutes')::integer,60);
  if duration not between 5 and 1440 then raise exception 'Invalid expiration'; end if;
  code_value := upper(encode(extensions.gen_random_bytes(6),'hex'));
  insert into public.game_rooms(code,host_id,expires_at) values(code_value,u,now()+make_interval(mins=>duration)) returning * into g;
  insert into public.game_room_players(room_id,user_id,seat,ready) values(g.id,u,0,false);
  return public.room_snapshot(g.id,u);
 elsif action='join' then
  select * into g from public.game_rooms where code=upper(payload->>'code') for update;
  if not found then raise exception 'Room unavailable'; end if;
  if exists(select 1 from public.game_room_players where room_id=g.id and user_id=u) then return public.room_snapshot(g.id,u); end if;
  if g.status<>'waiting' or g.expires_at<=now() or exists(select 1 from public.game_room_players where room_id=g.id and seat=1) then raise exception 'Room unavailable'; end if;
  insert into public.game_room_players(room_id,user_id,seat,ready) values(g.id,u,1,false);
  update public.game_rooms set revision=revision+1 where id=g.id;
  return public.room_snapshot(g.id,u);
 end if;
 r := (payload->>'id')::uuid;
 select * into g from public.game_rooms where id=r for update;
 if not found then raise exception 'Room unavailable'; end if;
 select seat into s from public.game_room_players where room_id=r and user_id=u;
 if s is null then raise exception 'Room unavailable'; end if;
 if g.expires_at<=now() and g.status in ('waiting','ready') then
  update public.game_rooms set status='expired',revision=revision+1 where id=r;
  g.status := 'expired';
 end if;
 if action='snapshot' then
  -- A live opponent may claim a server-validated timeout after five minutes.
  -- If both seats have been absent, cancel without affecting rankings.
  if g.status='playing' and exists(select 1 from public.game_room_players where room_id=r and seat=1-s and last_seen<now()-interval '5 minutes') then
   if exists(select 1 from public.game_room_players where room_id=r and seat=s and last_seen<now()-interval '5 minutes') then
    update public.game_rooms set status='cancelled',finish_reason='Both players disconnected',revision=revision+1 where id=r;
   else
    update public.game_rooms set status='completed',winner=s,finish_reason='Opponent disconnected',revision=revision+1 where id=r;
    perform public.record_bingo_result(r,s);
   end if;
  end if;
  update public.game_room_players set last_seen=now() where room_id=r and seat=s;
  return public.room_snapshot(r,u);
 end if;
 update public.game_room_players set last_seen=now() where room_id=r and seat=s;
 if g.status='expired' then raise exception 'Room expired'; end if;
 if action='ready' then
  if g.status not in ('waiting','ready') then raise exception 'Invalid room state'; end if;
  select array_agg(value::integer order by ord) into b from jsonb_array_elements_text(payload->'board') with ordinality as x(value,ord);
  if b is null or cardinality(b)<>25 or (select count(distinct v) from unnest(b) v where v between 1 and 25)<>25 then raise exception 'Invalid board'; end if;
  insert into public.game_boards values(r,s,b) on conflict(room_id,seat) do update set board=excluded.board;
  update public.game_room_players set ready=true where room_id=r and seat=s;
  if (select count(*) from public.game_room_players where room_id=r and ready)=2 then
   update public.game_rooms set status='ready' where id=r;
  end if;
 elsif action='start' then
  if s<>0 or g.status<>'ready' then raise exception 'Host and both ready players required'; end if;
  update public.game_rooms set status='playing',turn=0 where id=r;
  update public.game_room_players set last_seen=now() where room_id=r;
 elsif action='call' then
  n := (payload->>'number')::integer;
  if g.status<>'playing' or g.turn<>s or n is null or n not between 1 and 25 or n=any(g.called)
    or (payload->>'revision')::bigint is distinct from g.revision then raise exception 'Invalid or stale move'; end if;
  insert into public.game_moves values(r,cardinality(g.called),n,s,now());
  g.called := array_append(g.called,n);
  select seat into w from public.game_boards where room_id=r and cardinality(public.bingo_lines(board,g.called))>=5
   order by (seat=s) desc limit 1;
  update public.game_rooms set called=g.called,turn=1-s,winner=w,
   status=case when w is null then 'playing' else 'completed' end where id=r;
  if w is not null then
   perform public.record_bingo_result(r,w);
  end if;
 elsif action='leave' then
  if g.status not in ('waiting','ready') then raise exception 'Cannot leave active game'; end if;
  if s=0 then update public.game_rooms set status='cancelled' where id=r;
  else
   delete from public.game_room_players where room_id=r and seat=s;
   update public.game_room_players set ready=false where room_id=r;
   delete from public.game_boards where room_id=r;
   update public.game_rooms set status='waiting' where id=r;
  end if;
  update public.game_rooms set revision=revision+1 where id=r;
  return jsonb_build_object('phase','left');
 elsif action='rematch' then
  if g.status<>'completed' then raise exception 'Match not completed'; end if;
  if g.next_room_id is not null then return public.room_snapshot(g.next_room_id,u); end if;
  g.rematch[s+1] := true;
  update public.game_rooms set rematch=g.rematch where id=r;
  if g.rematch[1] and g.rematch[2] then
   -- A new room preserves the completed match and its unique result.
   code_value := upper(encode(extensions.gen_random_bytes(6),'hex'));
   insert into public.game_rooms(code,host_id,expires_at) values(code_value,g.host_id,now()+interval '60 minutes') returning * into g;
   insert into public.game_room_players(room_id,user_id,seat)
    select g.id,user_id,seat from public.game_room_players where room_id=r;
   update public.game_rooms set revision=revision+1,next_room_id=g.id where id=r;
   return public.room_snapshot(g.id,u);
  end if;
 else raise exception 'Unknown action';
 end if;
 update public.game_rooms set revision=revision+1 where id=r;
 return public.room_snapshot(r,u);
end $$;

create function public.leaderboard_page(offset_n integer, limit_n integer) returns jsonb language sql stable security definer set search_path = '' as $$
 select coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb) from (
 select p.username as name,p.avatar_idx,s.wins,s.games,s.streak,s.best_streak,
 row_number() over(order by s.wins desc, (s.wins::numeric/nullif(s.games,0)) desc nulls last,s.best_streak desc,p.id) as rank
 from public.player_statistics s join public.profiles p on p.id=s.user_id
 order by s.wins desc,(s.wins::numeric/nullif(s.games,0)) desc nulls last,s.best_streak desc,p.id
 offset greatest(0,offset_n) limit least(100,greatest(1,limit_n))) x
$$;
create function public.my_profile() returns jsonb language sql stable security definer set search_path = '' as $$
 select to_jsonb(p) || jsonb_build_object('wins',s.wins,'games',s.games,'streak',s.streak,'best_streak',s.best_streak,
 'rank',(select count(*)+1 from public.player_statistics t join public.profiles q on q.id=t.user_id
 where (t.wins,coalesce(t.wins::numeric/nullif(t.games,0),-1),t.best_streak) >
 (s.wins,coalesce(s.wins::numeric/nullif(s.games,0),-1),s.best_streak)
 or ((t.wins,coalesce(t.wins::numeric/nullif(t.games,0),-1),t.best_streak) =
 (s.wins,coalesce(s.wins::numeric/nullif(s.games,0),-1),s.best_streak) and q.id<p.id)))
 from public.profiles p join public.player_statistics s on s.user_id=p.id where p.id=auth.uid()
$$;
create function public.set_avatar(idx integer) returns void language plpgsql security definer set search_path = '' as $$
begin
 if auth.uid() is null or idx not between 0 and 5 then raise exception 'Invalid avatar'; end if;
 update public.profiles set avatar_idx=idx where id=auth.uid();
end $$;
create function public.my_history(offset_n integer) returns jsonb language sql stable security definer set search_path = '' as $$
 select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) from (
 select r.room_id,r.completed_at,(r.winner_id=auth.uid()) as won,p.username as opponent
 from public.game_results r join public.profiles p on p.id=case when r.winner_id=auth.uid() then r.loser_id else r.winner_id end
 where auth.uid() in (r.winner_id,r.loser_id) order by r.completed_at desc
 offset greatest(0,offset_n) limit 25) x
$$;
revoke execute on function public.handle_new_user(), public.is_room_member(uuid), public.limit_request(text,integer,integer),
 public.lookup_email(text), public.bingo_lines(integer[],integer[]),public.room_snapshot(uuid,uuid),public.room_action(text,jsonb,uuid),
 public.leaderboard_page(integer,integer),public.my_profile(),public.set_avatar(integer),public.my_history(integer) from public,anon,authenticated;
grant execute on function public.is_room_member(uuid),
 public.leaderboard_page(integer,integer),public.my_profile(),public.set_avatar(integer),public.my_history(integer) to authenticated;
grant execute on function public.limit_request(text,integer,integer),public.lookup_email(text),
 public.room_snapshot(uuid,uuid),public.room_action(text,jsonb,uuid) to service_role;

create table public.recovery_grants (
 nonce uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles(id),
 expires_at timestamptz not null default now()+interval '15 minutes'
);
alter table public.recovery_grants enable row level security;
revoke all on public.recovery_grants from anon,authenticated;
create function public.issue_recovery(u uuid) returns uuid language sql security definer set search_path = '' as $$
 insert into public.recovery_grants(user_id) values(u) returning nonce
$$;
create function public.consume_recovery(n uuid,u uuid) returns boolean language plpgsql security definer set search_path = '' as $$
begin
 delete from public.recovery_grants where nonce=n and user_id=u and expires_at>now();
 return found;
end $$;
revoke execute on function public.issue_recovery(uuid),public.consume_recovery(uuid,uuid) from public,anon,authenticated;
grant execute on function public.issue_recovery(uuid),public.consume_recovery(uuid,uuid) to service_role;

create table public.mail_outbox (
 id uuid primary key default gen_random_uuid(), dedupe_key text not null unique,
 kind text not null check(kind in ('welcome','security')), email text not null, username text not null default '',
 attempts integer not null default 0, available_at timestamptz not null default now(), sent_at timestamptz
);
alter table public.mail_outbox enable row level security;
revoke all on public.mail_outbox from anon,authenticated;
create function public.enqueue_mail(k text, kind_value text, address text, name_value text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare result uuid;
begin
 insert into public.mail_outbox(dedupe_key,kind,email,username) values(k,kind_value,address,name_value)
 on conflict(dedupe_key) do update set dedupe_key=excluded.dedupe_key returning id into result;
 return result;
end $$;
create function public.claim_mail(target uuid default null) returns setof public.mail_outbox
language plpgsql security definer set search_path = '' as $$
begin
 return query with chosen as (
  select id from public.mail_outbox where sent_at is null and available_at<=now() and attempts<12
   and (target is null or id=target) order by available_at for update skip locked limit 20
 ) update public.mail_outbox m set attempts=m.attempts+1,available_at=now()+interval '5 minutes'
 from chosen where m.id=chosen.id returning m.*;
end $$;
create function public.finish_mail(target uuid, success boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
 update public.mail_outbox set sent_at=case when success then now() else null end,
  available_at=case when success then now() else now()+make_interval(mins=>least(60,attempts*5)) end
 where id=target;
end $$;
revoke execute on function public.enqueue_mail(text,text,text,text),public.claim_mail(uuid),public.finish_mail(uuid,boolean)
 from public,anon,authenticated;
grant execute on function public.enqueue_mail(text,text,text,text),public.claim_mail(uuid),public.finish_mail(uuid,boolean) to service_role;
