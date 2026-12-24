import { createCipheriv, createDecipheriv, randomBytes, createHmac } from 'node:crypto';

export function secret() {
  const key = Buffer.from(process.env.SESSION_SECRET || '', 'base64');
  if (key.length !== 32) throw new Error('SESSION_SECRET must be 32 random bytes, base64 encoded');
  return key;
}
export function seal(value) {
  const iv = randomBytes(12);
  const cipher = createCipheriv('aes-256-gcm', secret(), iv);
  const data = Buffer.concat([cipher.update(JSON.stringify(value)), cipher.final()]);
  return Buffer.concat([iv, cipher.getAuthTag(), data]).toString('base64url');
}
export function unseal(value) {
  try {
    const b = Buffer.from(value, 'base64url');
    if (b.toString('base64url') !== value) return null;
    const d = createDecipheriv('aes-256-gcm', secret(), b.subarray(0, 12));
    d.setAuthTag(b.subarray(12, 28));
    return JSON.parse(Buffer.concat([d.update(b.subarray(28)), d.final()]).toString());
  } catch { return null; }
}
export function limitKey(value) {
  return createHmac('sha256', secret()).update(value).digest('hex');
}
export function readCookie(header = '') {
  return header.split(';').map(s => s.trim()).find(s => s.startsWith('__Host-bingo='))?.slice(13) || '';
}
export function cookie(value, clear = false) {
  return '__Host-bingo=' + (clear ? '' : seal(value)) +
    '; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=' + (clear ? 0 : 2592000);
}
export function validOrigin(origin, appUrl) {
  try { return !!origin && new URL(origin).origin === new URL(appUrl).origin; } catch { return false; }
}
