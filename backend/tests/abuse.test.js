import test from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { emailIdentity, disposableDomain, abuseKey, identityKey, newSessionId, sessionHash, requestIp } from '../lib/abuse.js';
process.env.ABUSE_HASH_SECRET = randomBytes(32).toString('base64');
test('email aliases and disposable subdomains cannot create separate identities', () => {
  assert.equal(emailIdentity(' A.B+test@GoogleMail.com '),'ab@gmail.com');
  assert.equal(identityKey('a.b+test@gmail.com'),identityKey('ab@gmail.com'));
  assert.equal(emailIdentity('user+tag@outlook.com'),'user@outlook.com');
  assert.ok(disposableDomain('mail.mailinator.com'));
  assert.ok(!disposableDomain('gmail.com'));
});
test('security identifiers are keyed and session secrets are unique', () => {
  const a = newSessionId(), b = newSessionId();
  assert.equal(a.length,43);
  assert.notEqual(a,b);
  assert.notEqual(sessionHash(a),a);
  assert.notEqual(abuseKey('a'),abuseKey('b'));
});
test('local IP comes from the socket, never a forwarded header', () => {
  if (process.env.VERCEL) return;
  assert.equal(requestIp({headers:{'x-vercel-forwarded-for':'1.2.3.4'},socket:{remoteAddress:'::ffff:127.0.0.1'}}),'127.0.0.1');
  assert.throws(() => requestIp({headers:{},socket:{}}));
});
