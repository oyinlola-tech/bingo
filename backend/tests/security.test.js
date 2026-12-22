import test from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { seal, unseal, cookie, readCookie, validOrigin, limitKey } from '../lib/security.js';
process.env.SESSION_SECRET = randomBytes(32).toString('base64');
test('session cookies are encrypted, authenticated and protected', () => {
  const value = { access: 'private', refresh: 'secret' };
  const encoded = seal(value);
  assert.ok(!encoded.includes('private'));
  assert.deepEqual(unseal(encoded),value);
  assert.equal(unseal(encoded.slice(0,10)+'x'+encoded.slice(11)),null);
  const header = cookie(value);
  assert.match(header,/HttpOnly; Secure; SameSite=Lax/);
  assert.deepEqual(unseal(readCookie(header)),value);
  assert.match(cookie({},true),/Max-Age=0/);
});
test('origin and rate limit identifiers', () => {
  assert.ok(validOrigin('https://bingo.example','https://bingo.example/path'));
  assert.ok(!validOrigin('https://bingo.example.evil','https://bingo.example'));
  assert.ok(!validOrigin(undefined,'https://bingo.example'));
  assert.equal(limitKey('abc'),limitKey('abc'));
  assert.notEqual(limitKey('abc'),limitKey('def'));
});
