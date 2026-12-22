import test from 'node:test';
import assert from 'node:assert/strict';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { randomUUID } from 'node:crypto';
const run = promisify(execFile);
const url = process.env.BINGO_TEST_DATABASE_URL;
async function sql(statement) {
  const { stdout } = await run('psql',[url,'-X','-qAt','-v','ON_ERROR_STOP=1','-c',statement]);
  return stdout.trim();
}
test('simultaneous calls commit only one move', { skip: !url }, async () => {
  // This test requires a disposable database with the migration applied.
  const a = randomUUID(), b = randomUUID();
  const suffix = a.replaceAll('-','').slice(0,9);
  let room;
  try {
    await sql(`insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
      ('${a}','a${suffix}@example.test',now(),'{"username":"A${suffix}"}'),
      ('${b}','b${suffix}@example.test',now(),'{"username":"B${suffix}"}')`);
    const created = JSON.parse(await sql(`select public.room_action('create','{}','${a}')`));
    room = created.id;
    const board = JSON.stringify(Array.from({length:25},(_,i)=>i+1));
    await sql(`select public.room_action('join','{"code":"${created.code}"}','${b}')`);
    for (const user of [a,b]) await sql(`select public.room_action('ready','{"id":"${room}","board":${board}}','${user}')`);
    const started = JSON.parse(await sql(`select public.room_action('start','{"id":"${room}"}','${a}')`));
    const call = `select public.room_action('call','{"id":"${room}","number":12,"revision":${started.revision}}','${a}')`;
    const outcomes = await Promise.allSettled([sql(call),sql(call)]);
    assert.equal(outcomes.filter(x=>x.status==='fulfilled').length,1);
    assert.equal(await sql(`select count(*) from public.game_moves where room_id='${room}'`),'1');
  } finally {
    if (room) await sql(`delete from public.game_moves where room_id='${room}';
      delete from public.game_boards where room_id='${room}';
      delete from public.game_room_players where room_id='${room}';
      delete from public.game_rooms where id='${room}'`);
    await sql(`delete from public.player_statistics where user_id in ('${a}','${b}');
      delete from auth.users where id in ('${a}','${b}')`);
  }
});
