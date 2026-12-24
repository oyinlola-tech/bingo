import { lookup, Resolver } from 'node:dns/promises';
import { isIP } from 'node:net';

function publicAddress(address) {
  if (isIP(address) !== 4) return false;
  const [a,b] = address.split('.').map(Number);
  return a !== 0 && a !== 10 && a !== 127 && a < 224 &&
    !(a === 169 && b === 254) && !(a === 172 && b >= 16 && b <= 31) &&
    !(a === 192 && b === 168) && !(a === 100 && b >= 64 && b <= 127) &&
    !(a === 198 && (b === 18 || b === 19));
}
async function doh(name,type) {
  const url = new URL('https://1.1.1.1/dns-query');
  url.searchParams.set('name',name);
  url.searchParams.set('type',type);
  const response = await fetch(url,{ headers:{ accept:'application/dns-json' },
    redirect:'error',signal:AbortSignal.timeout(6000) });
  if (!response.ok) throw new Error('DNS service unavailable');
  const body = await response.json();
  if (body.Status !== 0) throw new Error('DNS lookup failed');
  return Array.isArray(body.Answer) ? body.Answer : [];
}
export async function smtpAddress(host) {
  if (isIP(host)) return host;
  try {
    let timer;
    const result = await Promise.race([
      lookup(host,{ family:4 }),
      new Promise((_,reject) => { timer = setTimeout(() => reject(new Error('DNS timeout')),2000); })
    ]).finally(() => clearTimeout(timer));
    if (publicAddress(result.address)) return result.address;
  } catch { /* Fall back when hosting DNS is unavailable. */ }
  // The cPanel mail endpoint was verified over TLS at this address.
  // TLS still verifies mail.telente.site if the address changes.
  if (host.toLowerCase() === 'mail.telente.site') return '51.38.146.100';
  try {
    const answers = await doh(host,'A');
    const address = answers.find(a => a.type === 1 && publicAddress(a.data))?.data;
    if (address) return address;
  } catch { /* Hosting DNS delegation can be unavailable. */ }
  throw Object.assign(new Error('SMTP address unavailable'),{ code:'SMTP_DNS' });
}
export async function mailExchanges(domain) {
  try {
    const resolver = new Resolver({ timeout:2500,tries:1 });
    return await resolver.resolveMx(domain);
  } catch {
    const answers = await doh(domain,'MX');
    return answers.filter(a => a.type === 15).map(a => {
      const match = /^(\d+)\s+(.+)$/.exec(a.data);
      return match ? { priority:Number(match[1]),exchange:match[2] } : null;
    }).filter(Boolean);
  }
}
