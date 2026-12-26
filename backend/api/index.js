import { turnstileEnabled } from '../lib/turnstile.js';
import { z } from 'zod';
import { client, admin } from '../lib/supabase.js';
import { cookie, readCookie, unseal } from '../lib/security.js';
import { allowedOrigin, applyCors } from '../lib/cors.js';
import { queueMail } from '../lib/mail.js';
import { randomUUID } from 'node:crypto';
import { diagnostic, diagnosticCode } from '../lib/diagnostics.js';
import { localApi } from '../lib/local-auth.js';
import { abuseKey, requestIp, networkKey, acceptableEmail, emailVerdict, logEmailRejection, openAppSession,
  validAppSession, revokeSession } from '../lib/abuse.js';

const username = z.string().regex(/^[A-Za-z0-9_]{3,16}$/);
const password = z.string().min(12).max(72).refine(s => Buffer.byteLength(s, 'utf8') <= 72);
const email = z.email().max(254);
const room = z.object({
  id: z.uuid().optional(), code: z.string().regex(/^[A-F0-9]{12}$/).optional(),
  minutes: z.number().int().min(5).max(1440).optional(),
  board: z.array(z.number().int().min(1).max(25)).length(25).optional(),
  number: z.number().int().min(1).max(25).optional(), revision: z.number().int().nonnegative().optional(),
});
const actions = ['create','join','snapshot','ready','start','call','leave','rematch'];
const bodySchema = z.object({
  action: z.enum(['register','login','logout','session','confirm','resend','forgot','reset','password','profile','avatar','leaderboard','history','room','watch']),
  username: username.optional(), email: email.optional(), identifier: z.string().min(1).max(254).optional(),
  password: z.string().min(1).max(72).refine(s => Buffer.byteLength(s, 'utf8') <= 72).optional(),
  confirm: password.optional(), current: password.optional(),
  captcha: z.string().min(1).max(2048).optional(),
  otp: z.string().regex(/^\d{6,10}$/).optional(),
  token_hash: z.string().min(1).max(512).optional(), purpose: z.enum(['signup','recovery']).optional(),
  avatar: z.number().int().min(0).max(5).optional(), offset: z.number().int().min(0).max(1000000).optional(),
  operation: z.enum(actions).optional(), room: room.optional(),
}).refine(b => !['register','reset','password'].includes(b.action) || password.safeParse(b.password).success);
const safeErrors = new Set(['Room unavailable','Room expired','Invalid board','Invalid room state',
  'Host and both ready players required','Invalid or stale move','Cannot leave active game','Match not completed']);
function sessionValue(s, recovery = false, sid = "", uid = "") {
  return { access: s.access_token, refresh: s.refresh_token, expires: s.expires_at, recovery, sid, uid };
}
function reply(res, status, data) { res.status(status).json(data); }
function setSession(res, value) { res.setHeader('Set-Cookie', cookie(value)); }
async function currentSession(req, res) {
  let s = unseal(readCookie(req.headers.cookie));
  if (!s?.access || !s.refresh || !s.uid || !await validAppSession(s.uid,s.sid)) {
    if (s) res.setHeader('Set-Cookie',cookie({},true));
    return null;
  }
  if (s.expires < Date.now()/1000 + 60) {
    const { data, error } = await client().auth.refreshSession({ refresh_token: s.refresh });
    if (error || !data.session) { res.setHeader('Set-Cookie', cookie({}, true)); return null; }
    s = sessionValue(data.session, s.recovery, s.sid, s.uid);
    setSession(res, s);
  }
  const { data, error } = await client().auth.getUser(s.access);
  if (error || !data.user || data.user.id !== s.uid) {
    res.setHeader('Set-Cookie',cookie({},true));
    return null;
  }
  return { ...s, user: data.user };
}
async function limit(req, name, identifier = '') {
  const ip = requestIp(req);
  const db = admin();
  const auth = ['login','register','forgot','confirm','resend','password','reset','logout'].includes(name);
  const rules = [[name + ':ip:' + ip, auth ? 20 : 240, auth ? 900 : 60]];
  if (identifier) rules.push([name + ':id:' + identifier.toLowerCase(), 8, 900]);
  for (const [key, max, seconds] of rules) {
    const { data, error } = await db.rpc('limit_request', { k: abuseKey(key), max_count: max, seconds });
    if (error || !data) return false;
  }
  return true;
}
async function confirmToken(b, res) {
  if (!b.purpose || (!b.token_hash && !(b.email && b.otp)))
    return reply(res,400,{ error: 'Enter your email and code' });
  const credentials = b.token_hash
    ? { token_hash: b.token_hash, type: b.purpose }
    : { email: b.email, token: b.otp, type: b.purpose === 'signup' ? 'email' : 'recovery' };
  const { data, error } = await client().auth.verifyOtp(credentials);
  if (error || !data.session) return reply(res,400,{ error: 'Code or link is invalid or expired' });
  const sid = await openAppSession(data.user);
  if (!sid) return reply(res,403,{ error: 'Account unavailable' });
  let session = sessionValue(data.session,false,sid,data.user.id);
  if (b.purpose === 'recovery') {
    const grant = await admin().rpc('issue_recovery',{ u: data.user.id });
    if (grant.error || !grant.data) return reply(res,500,{ error: 'Could not start password reset' });
    session.recovery = grant.data;
  }
  setSession(res, session);
  if (b.purpose === 'signup') {
    try { await queueMail('welcome:' + data.user.id,'welcome',data.user.email,data.user.user_metadata.username); }
    catch (e) { console.error('Welcome delivery:',e.message); }
  }
  return reply(res,200,{ recovery: b.purpose === 'recovery' });
}
function confirmLink(req,res) {
  const url = new URL(req.url,process.env.APP_URL);
  const query = new URLSearchParams({ flow:'verify', purpose:url.searchParams.get('purpose') || '',
    token_hash:url.searchParams.get('token_hash') || '' });
  return res.redirect(303,'/?' + query);
}
export default async function handler(req, res) {
  if (applyCors(req, res)) return;
  res.setHeader('Cache-Control','no-store');
  res.setHeader('X-Content-Type-Options','nosniff');
  try {
    if (req.method === 'GET' && new URL(req.url, process.env.APP_URL).searchParams.get('type') === 'confirm') return confirmLink(req,res);
    if (req.method !== 'POST') return reply(res,405,{ error: 'Method not allowed' });
    if (!String(req.headers['content-type'] || '').toLowerCase().startsWith('application/json'))
      return reply(res,415,{ error: 'JSON required' });
    if (Number(req.headers['content-length'] || 0) > 16384) return reply(res,413,{ error: 'Request too large' });
    if (!allowedOrigin(req.headers.origin)) return reply(res,403,{ error: 'Origin rejected' });
    const parsed = bodySchema.safeParse(req.body);
    if (!parsed.success) return reply(res,400,{ error: 'Invalid input' });
    const b = parsed.data;
    if (process.env.BINGO_DATABASE_MODE === 'postgres') return await localApi(b,req,res);
    if (b.action === 'session' && !readCookie(req.headers.cookie))
      return reply(res,401,{ error: 'Sign in required' });
    if (b.action === 'confirm' && b.email && b.otp) {
      const { data, error } = await admin().rpc('limit_request', {
        k: abuseKey('otp:' + b.purpose + ':' + b.email.toLowerCase()), max_count: 5, seconds: 900
      });
      if (error || !data) return reply(res,429,{ error: 'Too many attempts. Try again later.' });
    }
    if (!await limit(req, b.action, ['login','forgot','register','resend'].includes(b.action) ? (b.identifier || b.email || '') : ''))
      return reply(res,429,{ error: 'Too many requests. Try again later.' });
    if (turnstileEnabled() && ['register','login','forgot','resend'].includes(b.action) && (!process.env.TURNSTILE_SITE_KEY || !b.captcha))
      return reply(res,400,{ error:'Security check required' });
    if (b.action === 'confirm') return await confirmToken(b,res);
    if (b.action === 'resend') {
      if (!b.email) return reply(res,400,{ error: 'Enter your email' });
      if (await acceptableEmail(b.email)) {
        const { error } = await client().auth.resend({ type: 'signup', email: b.email,
          options: { emailRedirectTo: process.env.APP_URL, captchaToken: b.captcha } });
        if (error?.status === 429)
          return reply(res,429,{ error: 'Please wait before requesting another code.' });
        if (error)
          return reply(res,503,{ error: 'Could not send a code right now. Please try again later.' });
      }
      return reply(res,200,{ message: 'If verification is pending, a new code was sent.' });
    }
    if (b.action === 'register') {
      if (!b.username || !email.safeParse(b.email).success || !b.password || b.password !== b.confirm) return reply(res,400,{ error: 'Check your details and passwords' });
      // Escape LIKE wildcards so underscores in usernames are matched literally.
      const pattern = b.username.replace(/[\\_%]/g, '\\$&');
      const { data: existing, error: lookupError } = await admin().from('profiles')
        .select('id').ilike('username', pattern).maybeSingle();
      if (lookupError) return reply(res,503,{ error: 'Could not check username. Please try again.' });
      if (existing) {
        // A repeated registration can refer to an unverified account. Supabase
        // signup may return success without sending another confirmation.
        const { data: account, error: accountError } = await admin().auth.admin.getUserById(existing.id);
        if (accountError) return reply(res,503,{ error: 'Could not check account. Please try again.' });
        const user = account.user;
        if (!user || user.email_confirmed_at || user.email?.toLowerCase() !== b.email.toLowerCase())
          return reply(res,409,{ error: 'That username is already taken.' });
        const verdict = await emailVerdict(b.email);
        if (verdict !== 'approved') return reply(res,400,{ error: 'Could not verify your email domain.' });
        const { error } = await client().auth.resend({ type:'signup', email:b.email,
          options:{ emailRedirectTo:process.env.APP_URL, captchaToken:b.captcha } });
        if (error) return reply(res,503,{ error: 'Could not resend your code yet. Please wait a minute and try again.' });
        return reply(res,200,{ message:'Check your email to verify your account.' });
      }
      const verdict = await emailVerdict(b.email);
      if (verdict !== 'approved') {
        await logEmailRejection(b.email,verdict);
        return reply(res, verdict === 'mail_dns_unavailable' ? 503 : 400, {
          error: verdict === 'mail_dns_unavailable' ? 'Could not check your email domain. Please try again.' : 'Please use a valid, non-disposable email address.'
        });
      }
      const { error } = await client().auth.signUp({ email: b.email, password: b.password,
        options: { data: { username: b.username }, emailRedirectTo: process.env.APP_URL, captchaToken:b.captcha } });
      if (error) {
        console.error('Registration failed:', error.code || error.status || 'unknown');
        return reply(res,503,{ error: 'Registration could not send your verification code. Please try again.' });
      }
      return reply(res,200,{ message: 'Check your email to verify your account.' });
    }
    if (b.action === 'login') {
      if (!b.identifier || !b.password) return reply(res,400,{ error: 'Invalid credentials' });
      let address = b.identifier;
      if (!email.safeParse(address).success) {
        const { data } = await admin().rpc('lookup_email',{ username_input: address });
        address = data || 'unregistered@example.invalid';
      }
      const { data, error } = await client().auth.signInWithPassword({ email: address, password: b.password, options:{ captchaToken:b.captcha } });
      if (error || !data.session || !data.user.email_confirmed_at) return reply(res,401,{ error: 'Invalid credentials' });
      const sid = await openAppSession(data.user);
      if (!sid) return reply(res,401,{ error: 'Invalid credentials' });
      setSession(res, sessionValue(data.session,false,sid,data.user.id));
      return reply(res,200,{ ok:true });
    }
    if (b.action === 'forgot') {
      if (!email.safeParse(b.email).success) return reply(res,400,{ error: 'Invalid email' });
      if (!await acceptableEmail(b.email)) return reply(res,200,{ message: 'If the account exists, a reset code has been sent.' });
      await client().auth.resetPasswordForEmail(b.email, { redirectTo: process.env.APP_URL, captchaToken:b.captcha });
      return reply(res,200,{ message: 'If the account exists, a reset code has been sent.' });
    }
    if (b.action === 'logout') {
      const s = await currentSession(req,res);
      if (s) {
        await revokeSession(s.user.id,s.sid);
        await client().auth.admin.signOut(s.access, 'local');
      }
      res.setHeader('Set-Cookie',cookie({},true));
      return reply(res,200,{ ok: true });
    }
    const s = await currentSession(req,res);
    if (!s) return reply(res,401,{ error: 'Sign in required' });
    const db = client(undefined,s.access);
    if (b.action === 'session') return reply(res,200,{ realtime_token: s.access, expires: s.expires, recovery: !!s.recovery, realtime_url: process.env.SUPABASE_URL, public_key: process.env.SUPABASE_PUBLISHABLE_KEY });
    if (b.action === 'reset' || b.action === 'password') {
      if (!b.password || b.password !== b.confirm || (b.action === 'reset' && !s.recovery))
        return reply(res,400,{ error: 'Invalid password request' });
      if (b.action === 'password') {
        if (!b.current) return reply(res,400,{ error: 'Current password required' });

      }
      if (b.action === 'reset') {
        const grant = await admin().rpc('consume_recovery',{ n: s.recovery, u: s.user.id });
        if (grant.error || !grant.data) return reply(res,400,{ error: 'Reset link expired' });
      }
      const auth = client();
      const restored = await auth.auth.setSession({ access_token: s.access, refresh_token: s.refresh });
      if (restored.error || !restored.data.session) return reply(res,401,{ error: 'Sign in required' });
      const { error } = await auth.auth.updateUser({
        password: b.password, ...(b.action === 'password' ? { current_password: b.current } : {})
      });
      if (error) return reply(res,400,{ error: 'Password update failed' });
      await revokeSession(s.user.id,s.sid,true);
      const sid = await openAppSession(s.user);
      if (!sid) return reply(res,401,{ error: 'Sign in required' });
      setSession(res,sessionValue(restored.data.session,false,sid,s.user.id));
      try { await queueMail('security:' + randomUUID(),'security',s.user.email); }
      catch (e) { console.error('Security notification:',e.message); }
      return reply(res,200,{ ok: true });
    }
    let rpc, args;
    switch (b.action) {
      case 'room':
        if (!b.operation || !b.room) return reply(res,400,{ error: 'Invalid room request' });
        rpc = 'secure_room_action'; args = { action: b.operation, payload: b.room, actor: s.user.id, network: networkKey(req) }; break;
      case 'profile': rpc = 'my_profile'; args = {}; break;
      case 'avatar':
        if (b.avatar === undefined) return reply(res,400,{ error: 'Invalid avatar' });
        rpc = 'set_avatar'; args = { idx: b.avatar }; break;
      case 'leaderboard': rpc = 'leaderboard_page'; args = { offset_n: b.offset || 0, limit_n: 25 }; break;
      case 'history': rpc = 'my_history'; args = { offset_n: b.offset || 0 }; break;
      default: return reply(res,400,{ error: 'Invalid request' });
    }
    const { data, error } = await (b.action === 'room' ? admin() : db).rpc(rpc,args);
    if (error) return reply(res,400,{ error: safeErrors.has(error.message) ? error.message : 'Request could not be completed' });
    return reply(res,200,{ data });
  } catch (e) {
    const reference = req.bingoRequestId || randomUUID();
    diagnostic('api_failure',{ requestId:reference,stage:req.bingoStage || 'request',code:diagnosticCode(e) });
    return reply(res,503,{ error:'Service unavailable. Please try again.',reference });
  }
}
