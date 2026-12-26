import test from 'node:test';
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { randomBytes } from 'node:crypto';

const url = process.env.BINGO_TEST_POSTGRES_URL;
test('PostgreSQL accounts, codes, sessions and room synchronization', { skip:!url }, async () => {
  process.env.DATABASE_URL = url;
  process.env.SESSION_SECRET = randomBytes(32).toString('base64');
  process.env.ABUSE_HASH_SECRET = randomBytes(32).toString('base64');
  process.env.APP_URL = 'https://bingo.example';
  process.env.EMAIL_FROM = 'Bingo <bingo@telente.site>';
  delete process.env.VERCEL;
  const { migrate } = await import('../migrate.js');
  const { pool } = await import('../lib/postgres.js');
  const { localApi } = await import('../lib/local-auth.js');
  const { closeRoomListener } = await import('../lib/room-watch.js');
  await migrate();
  const messages = [];
  const services = {
    captchaValid:async () => true, emailVerdict:async () => 'approved',
    send:async message => { messages.push(message); }, deliverMail:async () => {}
  };
  const call = async (body,cookie = '') => {
    const req = { headers:{ cookie },socket:{ remoteAddress:'127.0.0.1' } };
    const res = new EventEmitter();
    res.statusCode = 200; res.headers = {};
    res.status = n => { res.statusCode = n; return res; };
    res.setHeader = (k,v) => { res.headers[k] = v; };
    res.json = data => ({ status:res.statusCode,data,cookie:res.headers['Set-Cookie']?.split(';')[0] });
    return localApi(body,req,res,services);
  };
  const suffix = randomBytes(4).toString('hex');
  const password = 'Correct horse battery 123!';
  const email = 'one-' + suffix + '@example.com';
  const second = 'two-' + suffix + '@example.com';
  const register = async (address,username) => {
    const result = await call({ action:'register',email:address,username,password,confirm:password,captcha:'test' });
    assert.equal(result.status,200);
    const { rows:[before] } = await pool().query('select count(*)::int as n from auth.users where email=$1',[address]);
    assert.equal(before.n,0,'Unverified signup must not create an account');
    const { rows:[pending] } = await pool().query('select count(*)::int as n from auth.pending_signups where email=$1',[address]);
    assert.equal(pending.n,1);
    const reserved = await call({ action:'register',email:'other-' + suffix + '@example.com',
      username:username.toUpperCase(),password,confirm:password });
    assert.equal(reserved.status,409,'Pending usernames are reserved case-insensitively');
    const code = messages.at(-1).html.match(/>(\d{8})</)?.[1];
    assert.ok(code);
    const verified = await call({ action:'confirm',email:address,otp:code,purpose:'signup' });
    assert.equal(verified.status,200);
    const { rows:[after] } = await pool().query('select count(*)::int as n from auth.users where email=$1 and email_confirmed_at is not null',[address]);
    assert.equal(after.n,1,'Verified signup must create the account');
    assert.equal((await call({ action:'confirm',email:address,otp:code,purpose:'signup' })).status,400);
    return verified.cookie;
  };
  try {
    const a = await register(email,'a_' + suffix);
    const b = await register(second,'b_' + suffix);
    assert.equal((await call({ action:'login',identifier:'A_' + suffix,password,captcha:'test' })).status,200);
    assert.equal((await call({ action:'login',identifier:email,password:'wrong',captcha:'test' })).status,401);
    const room = await call({ action:'room',operation:'create',room:{ minutes:60 } },a);
    assert.equal(room.status,200);
    const joined = await call({ action:'room',operation:'join',room:{ code:room.data.data.code } },b);
    assert.equal(joined.status,200);
    assert.equal(joined.data.data.players.length,2);
    const snapshot = await call({ action:'room',operation:'snapshot',room:{ id:room.data.data.id } },a);
    assert.equal(snapshot.status,200);
    const watching = call({ action:'watch',room:{ id:room.data.data.id,revision:snapshot.data.data.revision } },a);
    await new Promise(resolve => setTimeout(resolve,300));
    await call({ action:'room',operation:'ready',room:{ id:room.data.data.id,board:Array.from({length:25},(_,i)=>i+1) } },b);
    const changed = await watching;
    assert.ok(changed.data.data.revision > snapshot.data.data.revision);
    await call({ action:'forgot',email,captcha:'test' });
    const resetCode = messages.at(-1).html.match(/>(\d{8})</)?.[1];
    const recovery = await call({ action:'confirm',email,otp:resetCode,purpose:'recovery' });
    assert.equal(recovery.status,200);
    const reset = await call({ action:'reset',password:'Another strong password 456!',confirm:'Another strong password 456!' },recovery.cookie);
    assert.equal(reset.status,200);
    assert.equal((await call({ action:'session' },a)).status,401);
  } finally { closeRoomListener(); await pool().end(); }
});
