import { smtpAddress } from './mail-dns.js';

export async function smtpOptions() {
  const hostname = process.env.SMTP_HOST;
  const port = Number(process.env.SMTP_PORT || 465);
  const host = await smtpAddress(hostname);
  return {
    host, port, secure:port === 465, requireTLS:port === 587,
    auth:{ user:process.env.SMTP_USER, pass:process.env.SMTP_PASSWORD },
    // Connect by address while verifying the certificate against the configured hostname.
    tls:{ minVersion:'TLSv1.2',servername:hostname,rejectUnauthorized:true },
    connectionTimeout:10000, socketTimeout:20000
  };
}
