import { randomBytes, scrypt as derive, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';
import bcrypt from 'bcryptjs';

const scrypt = promisify(derive);
const options = { N:65536, r:8, p:1, maxmem:128 * 1024 * 1024 };
export async function hashPassword(password) {
  const salt = randomBytes(16).toString('hex');
  const hash = await scrypt(password,salt,32,options);
  return 'scrypt-v1$' + salt + '$' + hash.toString('hex');
}
export async function verifyPassword(password, encoded) {
  if (/^\$2[aby]\$\d\d\$/.test(encoded || '')) {
    // Imported Supabase bcrypt hashes can still authenticate during migration.
    return bcrypt.compare(password,encoded.replace(/^\$2y\$/,'$2b$'));
  }
  const [version,salt,hex] = String(encoded || '').split('$');
  if (version !== 'scrypt-v1' || !/^[a-f0-9]{32}$/.test(salt || '') || !/^[a-f0-9]{64}$/.test(hex || '')) return false;
  const actual = await scrypt(password,salt,32,options);
  return timingSafeEqual(actual,Buffer.from(hex,'hex'));
}
