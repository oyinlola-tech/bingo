import nodemailer from 'nodemailer';
import { Resend } from 'resend';
import { createHash } from 'node:crypto';

// SMTP is preferred on cPanel. Keep Resend available during the hosting transition.
export async function sendTransactional(message, idempotencyKey) {
  if (process.env.BINGO_DATABASE_MODE === 'postgres' && !process.env.SMTP_HOST)
    throw Object.assign(new Error('SMTP is required'),{ code:'SMTP_CONFIG' });
  if (process.env.SMTP_HOST) {
    const port = Number(process.env.SMTP_PORT || 465);
    if (![465,587].includes(port) || !process.env.SMTP_USER || !process.env.SMTP_PASSWORD)
      throw Object.assign(new Error('SMTP configuration is incomplete'),{ code:'SMTP_CONFIG' });
    const transport = nodemailer.createTransport({
      host:process.env.SMTP_HOST, port, secure:port === 465, requireTLS:port === 587,
      auth:{ user:process.env.SMTP_USER, pass:process.env.SMTP_PASSWORD },
      tls:{ minVersion:'TLSv1.2' }, connectionTimeout:10000, socketTimeout:20000
    });
    try {
      const result = await transport.sendMail({
        ...message,
        ...(idempotencyKey ? { messageId:'<' + createHash('sha256').update(idempotencyKey).digest('hex') + '@bingo-mail>' } : {})
      });
      if (!result.accepted?.length) throw Object.assign(new Error('SMTP rejected recipient'),{ code:'SMTP_REJECTED' });
    } finally { transport.close(); }
    return;
  }
  if (!process.env.RESEND_API_KEY) throw Object.assign(new Error('Email transport is not configured'),{ code:'SMTP_CONFIG' });
  const { error } = await new Resend(process.env.RESEND_API_KEY).emails.send(message,
    idempotencyKey ? { idempotencyKey } : undefined);
  if (error) throw new Error('Email provider rejected request');
}
