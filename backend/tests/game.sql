-- Run against a disposable database after the migration. Rolls back all fixtures.
begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
 ('00000000-0000-0000-0000-000000000001','a@example.test',now(),'{"username":"Alpha"}'),
 ('00000000-0000-0000-0000-000000000002','b@example.test',now(),'{"username":"Bravo"}'),
 ('00000000-0000-0000-0000-000000000003','c@example.test',now(),'{"username":"Charlie"}');
insert into public.account_trust(user_id,email_hash,verified_at)
 select id,id::text,now()-interval '2 days' from auth.users where email in ('a@example.test','b@example.test','c@example.test');
create function public.test_room_action(action text,payload jsonb) returns jsonb language sql as $$
 select public.secure_room_action(action,payload,auth.uid(),auth.uid()::text)
$$;
do $$
declare a uuid := '00000000-0000-0000-0000-000000000001';
 b uuid := '00000000-0000-0000-0000-000000000002';
 c uuid := '00000000-0000-0000-0000-000000000003';
 s jsonb; r uuid; code text; board integer[] := array(select generate_series(1,25)); rev bigint; i integer;
begin
 if cardinality(public.bingo_lines(board,board))<>12 then raise exception 'Line detection failed'; end if;
 if not (public.bingo_lines(board,array[1,2,3,4,5]) @> array[0]) then raise exception 'Row failed'; end if;
 if not (public.bingo_lines(board,array[1,6,11,16,21]) @> array[5]) then raise exception 'Column failed'; end if;
 if not (public.bingo_lines(board,array[1,7,13,19,25]) @> array[10]) then raise exception 'Diagonal failed'; end if;
 if not (public.bingo_lines(board,array[5,9,13,17,21]) @> array[11]) then raise exception 'Diagonal failed'; end if;
 perform set_config('request.jwt.claim.sub',a::text,true);
 s := public.test_room_action('create','{"minutes":60}'); r := (s->>'id')::uuid; code := s->>'code';
 perform set_config('request.jwt.claim.sub',b::text,true);
 s := public.test_room_action('join',jsonb_build_object('code',code));
 perform set_config('request.jwt.claim.sub',c::text,true);
 begin perform public.test_room_action('join',jsonb_build_object('code',code)); raise exception 'Third player accepted';
 exception when unique_violation then null; when others then if sqlerrm='Third player accepted' then raise; end if; end;
 begin perform public.room_snapshot(r); raise exception 'Private room leaked';
 exception when others then if sqlerrm='Private room leaked' then raise; end if; end;
 perform set_config('request.jwt.claim.sub',a::text,true);
 s := public.test_room_action('ready',jsonb_build_object('id',r,'board',to_jsonb(board)));
 perform set_config('request.jwt.claim.sub',b::text,true);
 s := public.test_room_action('ready',jsonb_build_object('id',r,'board',to_jsonb(board)));
 begin perform public.test_room_action('start',jsonb_build_object('id',r)); raise exception 'Guest started';
 exception when others then if sqlerrm='Guest started' then raise; end if; end;
 perform set_config('request.jwt.claim.sub',a::text,true);
 s := public.test_room_action('start',jsonb_build_object('id',r));
 for i in 1..25 loop
  exit when s->>'phase'='completed';
  rev := (s->>'revision')::bigint;
  perform set_config('request.jwt.claim.sub',case when (s->>'current_turn')::int=0 then a::text else b::text end,true);
  s := public.test_room_action('call',jsonb_build_object('id',r,'number',i,'revision',rev));
  begin perform public.test_room_action('call',jsonb_build_object('id',r,'number',i,'revision',rev)); raise exception 'Replay accepted';
  exception when others then if sqlerrm='Replay accepted' then raise; end if; end;
 end loop;
 if s->>'phase'<>'completed' then raise exception 'No winner'; end if;
 if (select count(*) from public.game_results where room_id=r)<>1 then raise exception 'Duplicate result'; end if;
 if (select sum(games) from public.player_statistics)<>2 or (select sum(wins) from public.player_statistics)<>1 then raise exception 'Statistics failed'; end if;
 perform set_config('request.jwt.claim.sub',a::text,true);
 s := public.test_room_action('rematch',jsonb_build_object('id',r));
 perform set_config('request.jwt.claim.sub',b::text,true);
 s := public.test_room_action('rematch',jsonb_build_object('id',r));
 if (s->>'id')::uuid=r then raise exception 'Rematch failed'; end if;
end $$;
rollback;
