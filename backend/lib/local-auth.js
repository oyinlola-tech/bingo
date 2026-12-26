import { turnstileEnabled } from './turnstile.js';
import { randomInt, createHmac, timingSafeEqual, randomUUID } from 'node:crypto';
import React from 'react';
import { render } from '@react-email/render';
import { AuthMessage } from '../emails/auth-message.js';
import { sendTransactional } from './transport.js';
import { pool, rpc } from './postgres.js';
import { hashPassword, verifyPassword } from './local-password.js';
import { abuseKey, identityKey, emailVerdict, requestIp, networkKey, newSessionId, sessionHash } from './abuse.js';
import { cookie, readCookie, unseal } from './security.js';
import { deliverLocalMail } from './local-mail.js';
import { waitForRoom } from './room-watch.js';
import { diagnostic } from './diagnostics.js';
import { pendingSignup, resendPendingSignup, confirmPendingSignup } from './pending-signup.js';

async function transaction(fn) {
  const db = await pool().connect();
  try {
    await db.query('begin');
    const result = await fn(db);
    await db.query('commit');
    return result;
  } catch (error) {
    await db.query('rollback');
    throw error;
  } finally { db.release(); }
}
function userRow(row) {
  return row && { id:row.id, email:row.email, email_confirmed_at:row.email_confirmed_at,
    user_metadata:row.raw_user_meta_data };
}
async function findUser(identifier) {
  const result = await pool().query(
    'select u.* from auth.users u join public.profiles p on p.id=u.id where u.email=$1 or lower(p.username)=$1 limit 1',
    [identifier.trim().toLowerCase()]);
  return result.rows[0];
}
function codeHash(id,purpose,code) { return abuseKey('otp:' + id + ':' + purpose + ':' + code); }
async function sendCode(user,purpose,send = sendTransactional,stage = () => {}) {
  stage('code_store');
  const code = String(randomInt(0,100000000)).padStart(8,'0');
  await pool().query(
    'insert into auth.email_codes(user_id,purpose,code_hash,expires_at) values($1,$2,$3,now()+interval \'10 minutes\') ' +
    'on conflict(user_id,purpose) do update set code_hash=excluded.code_hash,expires_at=excluded.expires_at,attempts=0',
    [user.id,purpose,codeHash(user.id,purpose,code)]);
  await deliverCode(user,purpose,code,send,stage);
}
async function deliverCode(user,purpose,code,send = sendTransactional,stage = () => {}) {
  stage('email_render');
  const html = await render(React.createElement(AuthMessage,{
    action:purpose, code, username:user.raw_user_meta_data?.username || '', origin:process.env.APP_URL
  }));
  stage('email_transport');
  await send({ from:process.env.EMAIL_FROM,to:user.email,
    subject:purpose === 'signup' ? 'Verify your Bingo account' : 'Reset your Bingo password',html });
}
async function consumeCode(email,purpose,code) {
  return transaction(async db => {
    const result = await db.query(
      'select u.*,c.code_hash,c.attempts,c.expires_at>now() as valid from auth.users u join auth.email_codes c on c.user_id=u.id ' +
      'where u.email=$1 and c.purpose=$2 for update of c,u',[email.toLowerCase(),purpose]);
    const u = result.rows[0];
    if (!u || !u.valid || u.attempts >= 5) return null;
    const actual = Buffer.from(codeHash(u.id,purpose,code),'hex');
    const expected = Buffer.from(u.code_hash,'hex');
    if (actual.length !== expected.length || !timingSafeEqual(actual,expected)) {
      await db.query('update auth.email_codes set attempts=attempts+1 where user_id=$1 and purpose=$2',[u.id,purpose]);
      return null;
    }
    await db.query('delete from auth.email_codes where user_id=$1 and purpose=$2',[u.id,purpose]);
    if (purpose === 'signup') {
      await db.query('update auth.users set email_confirmed_at=coalesce(email_confirmed_at,now()) where id=$1',[u.id]);
      u.email_confirmed_at ||= new Date();
    }
    return u;
  });
}
async function openSession(user, recovery = false) {
  if (!user?.email_confirmed_at) return null;
  const trust = await rpc('establish_trust',{ u:user.id,fingerprint:identityKey(user.email) });
  if (trust !== 'approved') return null;
  const sid = newSessionId();
  await rpc('create_app_session',{ u:user.id,h:sessionHash(sid) });
  const grant = recovery ? await rpc('issue_recovery',{ u:user.id }) : null;
  return { local:true,uid:user.id,sid,recovery:grant };
}
async function session(req) {
  const s = unseal(readCookie(req.headers.cookie));
  if (!s?.local || !s.uid || typeof s.sid !== 'string' || s.sid.length !== 43) return null;
  if (!await rpc('check_app_session',{ u:s.uid,h:sessionHash(s.sid) })) return null;
  const u = await pool().query('select * from auth.users where id=$1 and email_confirmed_at is not null',[s.uid]);
  return u.rows[0] ? { ...s,user:u.rows[0] } : null;
}
async function captchaValid(token) {
  if (!token || !process.env.TURNSTILE_SECRET_KEY) return false;
  try {
    const res = await fetch('https://challenges.cloudflare.com/turnstile/v0/siteverify',{
      method:'POST', headers:{ 'Content-Type':'application/json' },
      body:JSON.stringify({ secret:process.env.TURNSTILE_SECRET_KEY,response:token }),
      signal:AbortSignal.timeout(10000)
    });
    const result = await res.json();
    return res.ok && result.success === true && result.hostname === new URL(process.env.APP_URL).hostname;
  } catch { return false; }
}
const reply = (res,status,data) => res.status(status).json(data);
export async function localApi(b,req,res,services = {}) {
  if (b.action === 'register') {
    req.bingoStage = 'rate_limit';
    diagnostic('registration_request',{ requestId:req.bingoRequestId });
  }
  const authAction = ['register','login','forgot','confirm','resend','password','reset','logout'].includes(b.action);
  const ip = requestIp(req);
  const keys = [[b.action + ':ip:' + ip,authAction ? 20 : 240,authAction ? 900 : 60]];
  const identifier = b.identifier || b.email;
  if (authAction && identifier) keys.push([b.action + ':id:' + identifier.toLowerCase(),8,900]);
  for (const [key,max,seconds] of keys) {
    if (!await rpc('limit_request',{ k:abuseKey(key),max_count:max,seconds }))
      return reply(res,429,{ error:'Too many requests. Try again later.' });
  }
  if (b.action === 'register') req.bingoStage = 'captcha';
  if (turnstileEnabled() && ['register','login','forgot','resend'].includes(b.action) && !await (services.captchaValid || captchaValid)(b.captcha))
    return reply(res,400,{ error:'Security check required' });
  if (b.action === 'register') {
    if (!b.username || !b.email || !b.password || b.password !== b.confirm)
      return reply(res,400,{ error:'Check your details and passwords' });
    req.bingoStage = 'email_validation';
    const verdict = await (services.emailVerdict || emailVerdict)(b.email);
    if (verdict !== 'approved') {
      diagnostic('registration_email_rejected',{ requestId:req.bingoRequestId,code:verdict.toUpperCase() });
      if (verdict === 'mail_dns_unavailable')
        return reply(res,503,{ error:'Email domain check unavailable. Please try again.' });
      return reply(res,400,{ error:'Please use a valid, non-disposable email address.' });
    }
    req.bingoStage = 'password_hash';
    const hash = await hashPassword(b.password);
    req.bingoStage = 'pending_signup';
    let pending;
    try { pending = await pendingSignup(b.email,b.username,hash); }
    catch (error) {
      if (error.code === 'USERNAME_TAKEN') return reply(res,409,{ error:'That username is unavailable. Choose another.' });
      throw error;
    }
    if (!pending) {
      // Older releases stored unverified users. Let those users finish verification.
      const legacy = await findUser(b.email);
      if (legacy && !legacy.email_confirmed_at && legacy.raw_user_meta_data?.username === b.username)
        await sendCode(legacy,'signup',services.send,stage => { req.bingoStage = stage; });
      return reply(res,200,{ message:'Check your email for your verification code. Check spam too.' });
    }
    req.bingoStage = 'verification_delivery';
    await deliverCode(pending.user,'signup',pending.code,services.send,stage => { req.bingoStage = stage; });
    diagnostic('registration_code_sent',{ requestId:req.bingoRequestId });
    return reply(res,200,{ message:'Check your email for your verification code. Check spam too.' });
  }
  if (b.action === 'resend' || b.action === 'forgot') {
    if (!b.email) return reply(res,400,{ error:'Enter your email' });
    if (b.action === 'resend') {
      const pending = await resendPendingSignup(b.email);
      if (pending) {
        try { await deliverCode(pending.user,'signup',pending.code,services.send); }
        catch { console.error('Account code delivery failed'); }
        return reply(res,200,{ message:'If the account is eligible, a code was sent.' });
      }
    }
    const user = await findUser(b.email);
    if (user && (b.action === 'resend' ? !user.email_confirmed_at : !!user.email_confirmed_at)) {
      try { await sendCode(user,b.action === 'resend' ? 'signup' : 'recovery',services.send); }
      catch { console.error('Account code delivery failed'); }
    }
    return reply(res,200,{ message:'If the account is eligible, a code was sent.' });
  }
  if (b.action === 'confirm') {
    if (!b.email || !b.otp || !b.purpose) return reply(res,400,{ error:'Enter your email and code' });
    const pending = b.purpose === 'signup' ? await confirmPendingSignup(b.email,b.otp) : { found:false };
    const user = pending.found ? pending.user : await consumeCode(b.email,b.purpose,b.otp);
    if (!user) return reply(res,400,{ error:'Code is invalid or expired' });
    const s = await openSession(user,b.purpose === 'recovery');
    if (!s) return reply(res,403,{ error:'Account unavailable' });
    res.setHeader('Set-Cookie',cookie(s));
    if (b.purpose === 'signup') {
      try {
        const id = await rpc('enqueue_mail',{ k:'welcome:' + user.id,kind_value:'welcome',address:user.email,name_value:user.raw_user_meta_data.username });
        await (services.deliverMail || deliverLocalMail)(id);
      } catch { console.error('Welcome mail deferred'); }
    }
    return reply(res,200,{ recovery:b.purpose === 'recovery',local:true });
  }
  if (b.action === 'login') {
    if (!b.identifier || !b.password) return reply(res,401,{ error:'Invalid credentials' });
    const user = await findUser(b.identifier);
    // A valid dummy hash keeps unknown-account checks on the same KDF path.
    const dummy = 'scrypt-v1$00000000000000000000000000000000$' + '00'.repeat(32);
    const valid = await verifyPassword(b.password,user?.encrypted_password || dummy);
    if (!valid || !user?.email_confirmed_at) return reply(res,401,{ error:'Invalid credentials' });
    const s = await openSession(user);
    if (!s) return reply(res,401,{ error:'Invalid credentials' });
    res.setHeader('Set-Cookie',cookie(s));
    return reply(res,200,{ ok:true });
  }
  const s = await session(req);
  if (b.action === 'logout') {
    if (s) await rpc('revoke_app_session',{ u:s.uid,h:sessionHash(s.sid),all_sessions:false });
    res.setHeader('Set-Cookie',cookie({},true));
    return reply(res,200,{ ok:true });
  }
  if (!s) return reply(res,401,{ error:'Sign in required' });
  if (b.action === 'session') return reply(res,200,{ expires:0,local:true,recovery:!!s.recovery });
  if (b.action === 'watch') {
    if (!b.room?.id || b.room.revision === undefined) return reply(res,400,{ error:'Invalid room request' });
    const args = { action:'snapshot',payload:{ id:b.room.id },actor:s.uid,network:networkKey(req) };
    try {
      let snapshot = await rpc('secure_room_action',args,s.uid);
      if (Number(snapshot.revision) === b.room.revision) {
        await waitForRoom(b.room.id,res);
        snapshot = await rpc('secure_room_action',args,s.uid);
      }
      return reply(res,200,{ data:snapshot });
    } catch { return reply(res,400,{ error:'Room unavailable' }); }
  }
  if (b.action === 'password' || b.action === 'reset') {
    if (!b.password || b.password !== b.confirm || (b.action === 'reset' && !s.recovery))
      return reply(res,400,{ error:'Invalid password request' });
    if (b.action === 'password' && (!b.current || !await verifyPassword(b.current,s.user.encrypted_password)))
      return reply(res,400,{ error:'Current password is incorrect' });
    const hash = await hashPassword(b.password);
    const changed = await transaction(async db => {
      if (b.action === 'reset') {
        const grant = await db.query('select public.consume_recovery($1,$2) as ok',[s.recovery,s.uid]);
        if (!grant.rows[0].ok) return false;
      }
      const update = await db.query('update auth.users set encrypted_password=$1 where id=$2 and encrypted_password=$3',
        [hash,s.uid,s.user.encrypted_password]);
      if (!update.rowCount) return false;
      await db.query('select public.revoke_app_session($1,$2,true)',[s.uid,sessionHash(s.sid)]);
      return true;
    });
    if (!changed) return reply(res,400,{ error:'Password request expired' });
    const next = await openSession(s.user);
    if (!next) return reply(res,401,{ error:'Sign in required' });
    res.setHeader('Set-Cookie',cookie(next));
    const id = await rpc('enqueue_mail',{ k:'security:' + randomUUID(),kind_value:'security',address:s.user.email,name_value:'' });
    await (services.deliverMail || deliverLocalMail)(id).catch(() => console.error('Security mail deferred'));
    return reply(res,200,{ ok:true });
  }
  let name, args;
  switch (b.action) {
    case 'room':
      if (!b.operation || !b.room) return reply(res,400,{ error:'Invalid room request' });
      name = 'secure_room_action'; args = { action:b.operation,payload:b.room,actor:s.uid,network:networkKey(req) }; break;
    case 'profile': name = 'my_profile'; args = {}; break;
    case 'avatar':
      if (b.avatar === undefined) return reply(res,400,{ error:'Invalid avatar' });
      name = 'set_avatar'; args = { idx:b.avatar }; break;
    case 'leaderboard': name = 'leaderboard_page'; args = { offset_n:b.offset || 0,limit_n:25 }; break;
    case 'history': name = 'my_history'; args = { offset_n:b.offset || 0 }; break;
    default: return reply(res,400,{ error:'Invalid request' });
  }
  try { return reply(res,200,{ data:await rpc(name,args,s.uid) }); }
  catch (error) {
    const safe = ['Room unavailable','Room expired','Invalid board','Invalid room state','Host and both ready players required','Invalid or stale move','Cannot leave active game','Match not completed'];
    return reply(res,400,{ error:safe.includes(error.message) ? error.message : 'Request could not be completed' });
  }
}
