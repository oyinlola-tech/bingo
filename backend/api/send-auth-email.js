import { Webhook } from 'standardwebhooks';
import { Resend } from 'resend';
import React from 'react';
import { render } from '@react-email/render';
import { AuthMessage, authCopy } from '../emails/auth-message.js';
import { authDeliveries } from '../lib/auth-email.js';

async function rawBody(req) {
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > 65536) throw new Error('Request too large');
    chunks.push(Buffer.from(chunk));
  }
  return Buffer.concat(chunks).toString('utf8');
}

export default async function handler(req,res) {
  res.setHeader('Cache-Control','no-store');
  if (req.method !== 'POST') return res.status(405).json({});
  const secret = process.env.SEND_EMAIL_HOOK_SECRET;
  if (!secret || !process.env.RESEND_API_KEY || !process.env.EMAIL_FROM || !process.env.APP_URL)
    return res.status(503).json({ error:{ http_code:503, message:'Email unavailable' } });
  let payload;
  try {
    const raw = await rawBody(req);
    const headers = Object.fromEntries(Object.entries(req.headers).map(([k,v]) => [k,String(v)]));
    payload = new Webhook(secret.replace(/^v1,whsec_/,'')).verify(raw,headers);
  } catch {
    return res.status(401).json({ error:{ http_code:401, message:'Invalid hook signature' } });
  }
  let stage = 'payload';
  try {
    const deliveries = authDeliveries(payload);
    const resend = new Resend(process.env.RESEND_API_KEY);
    for (const [i,item] of deliveries.entries()) {
      stage = 'render';
      const html = await render(React.createElement(AuthMessage,{
        action:item.action, code:item.code, username:item.username, origin:process.env.APP_URL.replace(/\/$/,'')
      }));
      stage = 'provider';
      const { error } = await resend.emails.send({
        from:process.env.EMAIL_FROM, to:item.to, subject:'Bingo Grid Duel · '+authCopy(item.action)[0], html
      }, { idempotencyKey:'auth-'+req.headers['webhook-id']+'-'+i });
      if (error) {
        const message = String(error.message || '').toLowerCase();
        const reason = message.includes('testing emails') || message.includes('your own email')
          ? 'sandbox_recipient_restricted' : message.includes('domain') && message.includes('verif')
          ? 'sender_domain_unverified' : message.includes('api key') ? 'api_key_rejected' : 'other_validation';
        console.error('Auth email provider rejected request', JSON.stringify({
          name: String(error.name || 'unknown').replace(/[^a-zA-Z0-9_]/g,'').slice(0,60),
          status: error.statusCode || 0, reason,
          detail: message.replace(/[a-z0-9._%+-]+@[a-z0-9.-]+/gi,'[redacted]')
            .replace(/[a-z0-9_-]{24,}/gi,'[redacted]').slice(0,300)
        }));
        throw new Error('Delivery failed');
      }
    }
    return res.status(200).json({});
  } catch {
    console.error('Auth email delivery failed at stage:',stage);
    return res.status(500).json({ error:{ http_code:500, message:'Email delivery failed' } });
  }
}
