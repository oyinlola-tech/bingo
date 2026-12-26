import { randomInt, randomUUID, timingSafeEqual } from 'node:crypto';
import { pool } from './postgres.js';
import { abuseKey } from './abuse.js';

const newCode = () => String(randomInt(0,100000000)).padStart(8,'0');
const hashCode = (id,code) => abuseKey('otp:' + id + ':signup:' + code);
const asUser = row => ({ id:row.id, email:row.email, raw_user_meta_data:{ username:row.username } });

// Store only a password hash and keyed code hash. No account is created here.
export async function pendingSignup(email,username,passwordHash) {
  const id = randomUUID();
  const code = newCode();
  const db = pool();
  const address = email.toLowerCase();
  await db.query('delete from auth.pending_signups where email in (select email from auth.pending_signups where expires_at<=now() limit 100)');
  const existing = await db.query('select 1 from auth.users where email=$1',[address]);
  if (existing.rowCount) return null;
  const taken = await db.query('select 1 from public.profiles where lower(username)=lower($1)',[username]);
  if (taken.rowCount) throw Object.assign(new Error('Username unavailable'),{ code:'USERNAME_TAKEN' });
  try { await db.query(
    "insert into auth.pending_signups(email,id,username,password_hash,code_hash,code_expires_at,expires_at) " +
    "values($1,$2,$3,$4,$5,now()+interval '10 minutes',now()+interval '24 hours') " +
    "on conflict(email) do update set id=excluded.id,username=excluded.username,password_hash=excluded.password_hash," +
    "code_hash=excluded.code_hash,code_expires_at=excluded.code_expires_at,attempts=0,expires_at=excluded.expires_at",
    [address,id,username,passwordHash,hashCode(id,code)]); }
  catch (error) {
    if (error.code === '23505' && error.constraint === 'pending_signups_username_lower')
      throw Object.assign(new Error('Username unavailable'),{ code:'USERNAME_TAKEN' });
    throw error;
  }
  return { user:asUser({ id,email:address,username }), code };
}

export async function resendPendingSignup(email) {
  const code = newCode();
  const db = await pool().connect();
  try {
    await db.query('begin');
    const found = await db.query('select * from auth.pending_signups where email=$1 and expires_at>now() for update',[email.toLowerCase()]);
    const row = found.rows[0];
    if (!row) { await db.query('commit'); return null; }
    await db.query("update auth.pending_signups set code_hash=$1,code_expires_at=now()+interval '10 minutes',attempts=0 where email=$2",
      [hashCode(row.id,code),row.email]);
    await db.query('commit');
    return { user:asUser(row), code };
  } catch (error) { await db.query('rollback'); throw error; }
  finally { db.release(); }
}

export async function confirmPendingSignup(email,code) {
  const db = await pool().connect();
  try {
    await db.query('begin');
    const found = await db.query('select *,code_expires_at>now() as valid from auth.pending_signups where email=$1 and expires_at>now() for update',
      [email.toLowerCase()]);
    const row = found.rows[0];
    if (!row) { await db.query('commit'); return { found:false }; }
    const actual = Buffer.from(hashCode(row.id,code),'hex');
    const expected = Buffer.from(row.code_hash,'hex');
    if (!row.valid || row.attempts >= 5 || actual.length !== expected.length || !timingSafeEqual(actual,expected)) {
      await db.query('update auth.pending_signups set attempts=attempts+1 where email=$1',[row.email]);
      await db.query('commit'); return { found:true };
    }
    await db.query('insert into auth.users(id,email,encrypted_password,email_confirmed_at,raw_user_meta_data) values($1,$2,$3,now(),$4)',
      [row.id,row.email,row.password_hash,{ username:row.username }]);
    await db.query('delete from auth.pending_signups where email=$1',[row.email]);
    await db.query('commit');
    return { found:true, user:{ ...asUser(row), email_confirmed_at:new Date() } };
  } catch (error) {
    await db.query('rollback');
    if (error.code === '23505') return { found:true };
    throw error;
  } finally { db.release(); }
}
