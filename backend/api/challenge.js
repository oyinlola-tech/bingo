import { turnstileEnabled } from '../lib/turnstile.js';
import { applyCors } from '../lib/cors.js';

export default function handler(req,res) {
  if (applyCors(req, res)) return;
  res.setHeader('Cache-Control','no-store');
  if (req.method !== 'GET') return res.status(405).json({ error:'Method not allowed' });
  if (!turnstileEnabled()) return res.status(200).json({ enabled:false });
  if (!process.env.TURNSTILE_SITE_KEY || !process.env.TURNSTILE_SECRET_KEY) return res.status(503).json({ error:'Challenge unavailable' });
  return res.status(200).json({ enabled:true, site_key:process.env.TURNSTILE_SITE_KEY });
}
