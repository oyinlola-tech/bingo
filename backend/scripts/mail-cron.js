import { deliverMail } from '../lib/mail.js';
import { admin } from '../lib/supabase.js';
if (process.env.BINGO_ENV_FILE) process.loadEnvFile(process.env.BINGO_ENV_FILE);
if (process.env.BINGO_DATABASE_MODE === 'postgres') {
  const { deliverLocalMail } = await import('../lib/local-mail.js');
  const { pool, rpc } = await import('../lib/postgres.js');
  try { await deliverLocalMail(); await rpc('prune_security'); }
  finally { await pool().end(); }
} else {
  await deliverMail();
  const { error } = await admin().rpc('prune_security');
  if (error) throw new Error('Security cleanup failed');
}
