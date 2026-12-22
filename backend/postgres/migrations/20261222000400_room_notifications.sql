-- Notifications carry only the room ID. Clients receive authorized snapshots.
create function public.notify_bingo_room() returns trigger
language plpgsql set search_path='' as $$
begin
 if new.revision is distinct from old.revision then
  perform pg_notify('bingo_room',new.id::text);
 end if;
 return new;
end $$;
create trigger bingo_room_notification after update on public.game_rooms
for each row execute function public.notify_bingo_room();
