import { openSmtpTransport } from './smtp-options.js';
import { diagnostic, diagnosticCode } from './diagnostics.js';
import { localMailAvailable } from './local-sendmail.js';

export async function checkSmtp() {
  const port = Number(process.env.SMTP_PORT || 465);
  if (!process.env.SMTP_HOST || !process.env.SMTP_USER || !process.env.SMTP_PASSWORD ||
      !process.env.EMAIL_FROM || ![465,587].includes(port)) {
    diagnostic('smtp_check_failed',{ code:'SMTP_CONFIG' });
    return false;
  }
  diagnostic('smtp_check_started');
  let transport;
  try {
    transport = await openSmtpTransport();
    diagnostic('smtp_check_ok');
    return true;
  } catch (error) {
    diagnostic('smtp_check_failed',{ code:diagnosticCode(error) });
    if (await localMailAvailable()) diagnostic('local_mail_available');
    return false;
  } finally { transport?.close(); }
}
