import { deliverMail } from '../lib/mail.js';
import { admin } from '../lib/supabase.js';
if (process.env.BINGO_ENV_FILE) process.loadEnvFile(process.env.BINGO_ENV_FILE);
await deliverMail();
const { error } = await admin().rpc('prune_security');
if (error) throw new Error('Security cleanup failed');
