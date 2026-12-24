import { applyCors } from '../lib/cors.js';

export default function handler(req,res) {
  if (applyCors(req, res)) return;
  res.setHeader('Cache-Control','public, max-age=300');
  if (req.method !== 'GET') return res.status(405).json({ error:'Method not allowed' });
  if (!process.env.TURNSTILE_SITE_KEY) return res.status(503).json({ error:'Challenge unavailable' });
  return res.status(200).json({ site_key:process.env.TURNSTILE_SITE_KEY });
}
