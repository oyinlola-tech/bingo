import nodemailer from 'nodemailer';
import { smtpAddress } from './mail-dns.js';

export async function openSmtpTransport() {
  const hostname = process.env.SMTP_HOST;
  const port = Number(process.env.SMTP_PORT || 465);
  if (!hostname || !process.env.SMTP_USER || !process.env.SMTP_PASSWORD || ![465,587].includes(port))
    throw Object.assign(new Error('SMTP configuration incomplete'),{ code:'SMTP_CONFIG' });
  // cPanel hosts the mail service locally. Preserve the public TLS identity.
  const hosts = hostname.toLowerCase() === 'mail.telente.site'
    ? ['127.0.0.1',await smtpAddress(hostname)] : [await smtpAddress(hostname)];
  let lastError;
  for (const host of [...new Set(hosts)]) {
    const transport = nodemailer.createTransport({
      host,port,secure:port === 465,requireTLS:port === 587,
      auth:{ user:process.env.SMTP_USER,pass:process.env.SMTP_PASSWORD },
      tls:{ minVersion:'TLSv1.2',servername:hostname,rejectUnauthorized:true },
      connectionTimeout:5000,greetingTimeout:5000,socketTimeout:10000,dnsTimeout:3000
    });
    try {
      await transport.verify();
      return transport;
    } catch (error) {
      lastError = error;
      transport.close();
    }
  }
  throw lastError || Object.assign(new Error('SMTP unavailable'),{ code:'SMTP_CONNECT' });
}
