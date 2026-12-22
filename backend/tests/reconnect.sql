-- Run after the migration in a disposable database. Rolls back fixtures.
begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
 ('00000000-0000-0000-0000-000000000011','d@example.test',now(),'{"username":"Delta"}'),
 ('00000000-0000-0000-0000-000000000012','e@example.test',now(),'{"username":"Echo"}');
do $$
declare a uuid := '00000000-0000-0000-0000-000000000011';
 b uuid := '00000000-0000-0000-0000-000000000012';
 r uuid; s jsonb; code text; board integer[] := array(select generate_series(1,25));
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 s := public.room_action('create','{}'); r := (s->>'id')::uuid; code := s->>'code';
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform public.room_action('join',jsonb_build_object('code',code));
 perform public.room_action('ready',jsonb_build_object('id',r,'board',to_jsonb(board)));
 perform set_config('request.jwt.claim.sub',a::text,true);
 s := public.room_action('ready',jsonb_build_object('id',r,'board',to_jsonb(array(select unnest(board) order by 1 desc))));
 s := public.room_action('start',jsonb_build_object('id',r));
 s := public.room_action('call',jsonb_build_object('id',r,'number',12,'revision',s->>'revision'));
 update public.game_room_players set last_seen=now()-interval '2 minutes' where room_id=r and seat=1;
 s := public.room_action('snapshot',jsonb_build_object('id',r));
 if s->>'phase'<>'playing' or s->'called_numbers'<>'[12]'::jsonb or (s->'board'->>0)::int<>25 then raise exception 'Reconnect failed'; end if;
 update public.game_room_players set last_seen=now()-interval '6 minutes' where room_id=r and seat=1;
 s := public.room_action('snapshot',jsonb_build_object('id',r));
 if s->>'phase'<>'completed' or (s->>'winner')::int<>0 then raise exception 'Timeout failed'; end if;
 perform public.room_action('snapshot',jsonb_build_object('id',r));
 if (select count(*) from public.game_results where room_id=r)<>1 then raise exception 'Duplicate timeout result'; end if;
end $$;
rollback;
