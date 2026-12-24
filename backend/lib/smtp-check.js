import nodemailer from 'nodemailer';
import { smtpOptions } from './smtp-options.js';
import { diagnostic, diagnosticCode } from './diagnostics.js';

export async function checkSmtp() {
  const port = Number(process.env.SMTP_PORT || 465);
  if (!process.env.SMTP_HOST || !process.env.SMTP_USER || !process.env.SMTP_PASSWORD ||
      !process.env.EMAIL_FROM || ![465,587].includes(port)) {
    diagnostic('smtp_check_failed',{ code:'SMTP_CONFIG' });
    return;
  }
  diagnostic('smtp_check_started');
  let transport;
  try {
    transport = nodemailer.createTransport(await smtpOptions());
    await transport.verify();
    diagnostic('smtp_check_ok');
  } catch (error) {
    diagnostic('smtp_check_failed',{ code:diagnosticCode(error) });
  } finally { transport?.close(); }
}
