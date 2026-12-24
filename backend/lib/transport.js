import { Resend } from 'resend';
import { createHash } from 'node:crypto';
import { openSmtpTransport } from './smtp-options.js';
import { localMailAvailable, sendLocalMail } from './local-sendmail.js';
import { diagnostic, diagnosticCode } from './diagnostics.js';

// SMTP is preferred on cPanel. Keep Resend available during the hosting transition.
export async function sendTransactional(message, idempotencyKey) {
  if (process.env.BINGO_DATABASE_MODE === 'postgres' && !process.env.SMTP_HOST)
    throw Object.assign(new Error('SMTP is required'),{ code:'SMTP_CONFIG' });
  if (process.env.SMTP_HOST) {
    const port = Number(process.env.SMTP_PORT || 465);
    if (![465,587].includes(port) || !process.env.SMTP_USER || !process.env.SMTP_PASSWORD)
      throw Object.assign(new Error('SMTP configuration is incomplete'),{ code:'SMTP_CONFIG' });
    const payload = {
      ...message,
      ...(idempotencyKey ? { messageId:'<' + createHash('sha256').update(idempotencyKey).digest('hex') + '@bingo-mail>' } : {})
    };
    // Prefer the hosting provider's local MTA for its own mailbox.
    // This avoids opening a second SMTP connection for each verification code.
    if (await localMailAvailable()) {
      try { await sendLocalMail(payload); return; }
      catch (error) { diagnostic('local_mail_failed',{ code:diagnosticCode(error) }); }
    }
    const transport = await openSmtpTransport();
    try {
      const result = await transport.sendMail(payload);
      if (!result.accepted?.length) throw Object.assign(new Error('SMTP rejected recipient'),{ code:'SMTP_REJECTED' });
    } finally { transport.close(); }
    return;
  }
  if (!process.env.RESEND_API_KEY) throw Object.assign(new Error('Email transport is not configured'),{ code:'SMTP_CONFIG' });
  const { error } = await new Resend(process.env.RESEND_API_KEY).emails.send(message,
    idempotencyKey ? { idempotencyKey } : undefined);
  if (error) throw new Error('Email provider rejected request');
}
