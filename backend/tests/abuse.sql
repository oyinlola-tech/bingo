-- Run only on a disposable migrated database. All fixtures roll back.
begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
 ('00000000-0000-0000-0000-000000000021','rank-a@example.test',now(),'{"username":"RankA"}'),
 ('00000000-0000-0000-0000-000000000022','rank-b@example.test',now(),'{"username":"RankB"}'),
 ('00000000-0000-0000-0000-000000000023','rank-c@example.test',now(),'{"username":"RankC"}');
insert into public.account_trust(user_id,email_hash,verified_at)
 select id,id::text,case when email='rank-c@example.test' then now() else now()-interval '2 days' end
 from auth.users where email in ('rank-a@example.test','rank-b@example.test','rank-c@example.test');
create function public.test_rank(a uuid,b uuid,net_a text,net_b text,switch_network boolean default false) returns jsonb language plpgsql as $$
declare s jsonb; r text; i integer; actor uuid; net text; board integer[] := array(select generate_series(1,25));
begin
 s := public.secure_room_action('create','{}',a,net_a); r:=s->>'id';
 s := public.secure_room_action('join',jsonb_build_object('code',s->>'code'),b,net_b);
 s := public.secure_room_action('ready',jsonb_build_object('id',r,'board',to_jsonb(board)),a,net_a);
 s := public.secure_room_action('ready',jsonb_build_object('id',r,'board',to_jsonb(board)),b,net_b);
 s := public.secure_room_action('start',jsonb_build_object('id',r),a,net_a);
 if switch_network then
  s := public.secure_room_action('snapshot',jsonb_build_object('id',r),a,'changed-network');
 end if;
 for i in 1..25 loop
  exit when s->>'phase'='completed';
  actor:=case when (s->>'current_turn')::int=0 then a else b end;
  net:=case when actor=a then net_a else net_b end;
  s:=public.secure_room_action('call',jsonb_build_object('id',r,'number',i,'revision',s->'revision'),actor,net);
 end loop;
 return s;
end $$;
do $$
declare a uuid:='00000000-0000-0000-0000-000000000021';
 b uuid:='00000000-0000-0000-0000-000000000022'; c uuid:='00000000-0000-0000-0000-000000000023'; s jsonb;
begin
 s:=public.test_rank(a,b,'same','same');
 if s->>'ranking_reason'<>'shared_network' then raise exception 'Shared network ranked'; end if;
 s:=public.test_rank(a,c,'one','two');
 if s->>'ranking_reason'<>'new_or_restricted_account' then raise exception 'New account ranked'; end if;
 s:=public.test_rank(a,b,'one','two');
 if (s->>'ranked')::boolean is not true then raise exception 'Eligible game not ranked'; end if;
 s:=public.test_rank(a,b,'one','two');
 if s->>'ranking_reason'<>'repeat_opponent' then raise exception 'Repeat opponent ranked'; end if;
 s:=public.test_rank(a,b,'one','two',true);
 if s->>'ranking_reason'<>'network_changed' then raise exception 'Network change ranked'; end if;
 if (select sum(games) from public.player_statistics)<>2 then raise exception 'Unexpected ranking change'; end if;
 if has_function_privilege('authenticated','public.secure_room_action(text,jsonb,uuid,text)','execute') or
    has_function_privilege('authenticated','public.room_action(text,jsonb,uuid)','execute') then
  raise exception 'Client can mutate rooms directly';
 end if;
end $$;
rollback;
