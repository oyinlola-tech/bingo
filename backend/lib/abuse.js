import { createHmac, createHash, randomBytes } from 'node:crypto';
import { isIP } from 'node:net';
import { Resolver } from 'node:dns/promises';
import disposable from 'disposable-email-domains' with { type: 'json' };
import wildcard from 'disposable-email-domains/wildcard.json' with { type: 'json' };
import { admin } from './supabase.js';

const blocked = new Set([...disposable,...wildcard]);
export function abuseKey(value) {
  const key = Buffer.from(process.env.ABUSE_HASH_SECRET || '', 'base64');
  if (key.length < 32) throw new Error('ABUSE_HASH_SECRET must contain at least 32 random bytes');
  return createHmac('sha256',key).update(value).digest('hex');
}
export function requestIp(req) {
  const normalize = value => String(value || '').trim().replace(/^::ffff:/,'');
  const socket = normalize(req.socket?.remoteAddress);
  const trusted = new Set((process.env.TRUSTED_PROXY_IPS || '').split(',').map(normalize).filter(Boolean));
  let raw = process.env.VERCEL ? normalize(String(req.headers['x-vercel-forwarded-for'] || '').split(',')[0]) : socket;
  // Walk from the immediate peer toward the client only through configured proxies.
  if (!process.env.VERCEL && trusted.has(socket)) {
    const chain = String(req.headers['x-forwarded-for'] || '').split(',').map(normalize);
    while (trusted.has(raw) && chain.length) raw = chain.pop();
  }
  if (!isIP(raw)) throw new Error('Trusted client address unavailable');
  return raw;
}
export function networkKey(req) { return abuseKey('network:' + requestIp(req)); }
export function emailIdentity(email) {
  const [local,domainRaw] = email.trim().toLowerCase().split('@');
  const domain = domainRaw === 'googlemail.com' ? 'gmail.com' : domainRaw;
  if (!local || !domain) return '';
  const normalized = domain === 'gmail.com' ? local.split('+')[0].replaceAll('.','')
    : ['outlook.com','hotmail.com','live.com'].includes(domain) ? local.split('+')[0] : local;
  return normalized + '@' + domain;
}
export function disposableDomain(domain) {
  const parts = domain.toLowerCase().split('.');
  return parts.some((_,i) => blocked.has(parts.slice(i).join('.')));
}
export async function emailVerdict(email) {
  const domain = email?.trim().toLowerCase().split('@')[1];
  if (!domain) return 'invalid_domain';
  if (disposableDomain(domain)) return 'disposable_domain';
  const resolver = new Resolver({ timeout: 2500, tries: 1 });
  try {
    const records = await resolver.resolveMx(domain);
    return records.some(r => r.exchange && r.exchange !== '.') ? 'approved' : 'no_mail_exchange';
  } catch { return 'mail_dns_unavailable'; }
}
export async function logEmailRejection(email, reason) {
  const { error } = await admin().rpc('log_abuse',{ f:identityKey(email),r:reason });
  if (error) throw new Error('Could not record email security signal');
}
export async function acceptableEmail(email) {
  return await emailVerdict(email) === 'approved';
}
export function identityKey(email) { return abuseKey('email:' + emailIdentity(email)); }
export function sessionHash(sid) { return createHash('sha256').update(sid).digest('hex'); }
export function newSessionId() { return randomBytes(32).toString('base64url'); }
export async function trustedUser(user) {
  if (!user?.email || !user.email_confirmed_at) return false;
  const verdict = await emailVerdict(user.email);
  if (verdict !== 'approved') {
    await logEmailRejection(user.email, verdict);
    return false;
  }
  const { data, error } = await admin().rpc('establish_trust',{ u:user.id, fingerprint:identityKey(user.email) });
  return !error && data === 'approved';
}
export async function openAppSession(user) {
  if (!await trustedUser(user)) return null;
  const sid = newSessionId();
  const { error } = await admin().rpc('create_app_session',{ u:user.id,h:sessionHash(sid) });
  if (error) throw new Error('Could not create session');
  return sid;
}
export async function validAppSession(userId,sid) {
  if (!sid || typeof sid !== 'string' || sid.length !== 43) return false;
  const { data,error } = await admin().rpc('check_app_session',{ u:userId,h:sessionHash(sid) });
  return !error && data === true;
}
export async function revokeSession(userId,sid,all = false) {
  const { error } = await admin().rpc('revoke_app_session',{ u:userId,h:sessionHash(sid),all_sessions:all });
  if (error) throw new Error('Could not revoke session');
}
