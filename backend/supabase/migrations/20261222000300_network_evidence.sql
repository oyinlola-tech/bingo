-- Preserve network changes throughout a match to prevent last-move network switching.
alter table public.game_rooms add column if not exists network_changed boolean not null default false;

create or replace function public.observe_room_network(r uuid,u uuid,n text) returns void
language plpgsql security definer set search_path='' as $$
declare previous text;
begin
 perform 1 from public.game_rooms where id=r for update;
 select network_hash into previous from public.game_room_players where room_id=r and user_id=u;
 if not found then return; end if;
 if previous is not null and previous<>n then
  update public.game_rooms set network_changed=true where id=r;
 elsif previous is null then
  update public.game_room_players set network_hash=n where room_id=r and user_id=u;
 end if;
end $$;

create or replace function public.secure_room_action(action text,payload jsonb,actor uuid,network text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb; r uuid;
begin
 if not exists(select 1 from public.account_trust where user_id=actor and status='approved') then raise exception 'Account unavailable'; end if;
 if payload ? 'id' then
  r := (payload->>'id')::uuid;
  perform public.observe_room_network(r,actor,network);
 end if;
 result := public.room_action(action,payload,actor);
 if result ? 'id' then
  perform public.observe_room_network((result->>'id')::uuid,actor,network);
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
 if exists(select 1 from public.game_rooms where id=r and network_changed) then why := 'network_changed';
 elsif net_a is null or net_b is null then why := 'missing_network_evidence';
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

revoke execute on function public.observe_room_network(uuid,uuid,text),public.record_bingo_result(uuid,integer)
 from public,anon,authenticated,service_role;
