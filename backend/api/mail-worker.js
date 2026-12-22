import { timingSafeEqual } from 'node:crypto';
import { deliverMail } from '../lib/mail.js';
import { admin } from '../lib/supabase.js';
export default async function handler(req,res) {
  const expected = Buffer.from('Bearer ' + (process.env.CRON_SECRET || ''));
  const given = Buffer.from(String(req.headers.authorization || ''));
  if (req.method !== 'GET' || !process.env.CRON_SECRET || given.length !== expected.length || !timingSafeEqual(given,expected))
    return res.status(401).json({ error:'Unauthorized' });
  try {
    await deliverMail();
    const { error } = await admin().rpc('prune_security');
    if (error) throw error;
    return res.status(200).json({ ok:true });
  } catch {
    return res.status(500).json({ error:'Delivery unavailable' });
  }
}
