import { access } from 'node:fs/promises';
import { constants } from 'node:fs';
import nodemailer from 'nodemailer';
import { diagnostic } from './diagnostics.js';

export async function localMailAvailable() {
  const from = String(process.env.EMAIL_FROM || '').match(/<?([A-Za-z0-9._+-]+@telente\.site)>?$/i)?.[1];
  if (process.env.SMTP_HOST?.toLowerCase() !== 'mail.telente.site' ||
      !from || from.toLowerCase() !== process.env.SMTP_USER?.toLowerCase()) return false;
  try { await access('/usr/sbin/sendmail',constants.X_OK); return true; } catch { return false; }
}
export async function sendLocalMail(message) {
  if (!await localMailAvailable()) throw Object.assign(new Error('Local mail unavailable'),{ code:'MAIL_LOCAL_UNAVAILABLE' });
  const transport = nodemailer.createTransport({ sendmail:true,path:'/usr/sbin/sendmail',newline:'unix' });
  try {
    await transport.sendMail(message);
    diagnostic('local_mail_submitted');
  } finally { transport.close(); }
}
