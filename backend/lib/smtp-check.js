import nodemailer from 'nodemailer';
import { diagnostic, diagnosticCode } from './diagnostics.js';

export async function checkSmtp() {
  const port = Number(process.env.SMTP_PORT || 465);
  if (!process.env.SMTP_HOST || !process.env.SMTP_USER || !process.env.SMTP_PASSWORD ||
      !process.env.EMAIL_FROM || ![465,587].includes(port)) {
    diagnostic('smtp_check_failed',{ code:'SMTP_CONFIG' });
    return;
  }
  const transport = nodemailer.createTransport({
    host:process.env.SMTP_HOST, port, secure:port === 465, requireTLS:port === 587,
    auth:{ user:process.env.SMTP_USER, pass:process.env.SMTP_PASSWORD },
    tls:{ minVersion:'TLSv1.2' }, connectionTimeout:10000, socketTimeout:20000
  });
  try {
    await transport.verify();
    diagnostic('smtp_check_ok');
  } catch (error) {
    diagnostic('smtp_check_failed',{ code:diagnosticCode(error) });
  } finally { transport.close(); }
}
