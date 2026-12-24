import test from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

test('authoritative PostgreSQL game completes and rematches', { skip:!process.env.BINGO_TEST_POSTGRES_URL }, async () => {
  process.env.DATABASE_URL = process.env.BINGO_TEST_POSTGRES_URL;
  const { migrate } = await import('../migrate.js');
  const { pool } = await import('../lib/postgres.js');
  await migrate();
  const db = await pool().connect();
  const a = randomUUID(), b = randomUUID();
  const board = Array.from({length:25},(_,i) => i+1);
  try {
    await db.query('begin');
    await db.query('insert into auth.users(id,email,encrypted_password,email_confirmed_at,raw_user_meta_data) values($1,$2,\'test\',now(),$3),($4,$5,\'test\',now(),$6)',
      [a,a+'@example.test',{username:'a'+a.replaceAll('-','').slice(0,12)},b,b+'@example.test',{username:'b'+b.replaceAll('-','').slice(0,12)}]);
    await db.query("insert into public.account_trust(user_id,email_hash,verified_at) values($1,$2,now()-interval '2 days'),($3,$4,now()-interval '2 days')",[a,a,b,b]);
    async function move(action, payload, actor) {
      const result = await db.query('select public.secure_room_action($1,$2,$3,$4) as s',[action,payload,actor,actor]);
      return result.rows[0].s;
    }
    let s = await move('create',{},a);
    assert.match(s.code,/^[A-F0-9]{12}$/);
    const id = s.id;
    s = await move('join',{code:s.code},b);
    await move('ready',{id,board},a);
    await move('ready',{id,board},b);
    s = await move('start',{id},a);
    for (let number=1; number<=25 && s.phase !== 'completed'; number++) {
      s = await move('call',{id,number,revision:s.revision},s.current_turn === 0 ? a : b);
    }
    assert.equal(s.phase,'completed');
    const count = await db.query('select count(*)::int as n from public.game_results where room_id=$1',[id]);
    assert.equal(count.rows[0].n,1);
    await move('rematch',{id},a);
    const rematch = await move('rematch',{id},b);
    assert.notEqual(rematch.id,id);
  } finally {
    await db.query('rollback');
    db.release();
    await pool().end();
  }
});
