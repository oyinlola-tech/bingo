// Reads only our redacted application diagnostics through the cPanel API.
const { CPANEL_API_URL, CPANEL_USER, CPANEL_TOKEN } = process.env;
const origin = new URL(CPANEL_API_URL);
if (origin.protocol !== 'https:' || origin.username || origin.password || origin.pathname !== '/' ||
    !/^[a-zA-Z0-9_]+$/.test(CPANEL_USER || '') || !CPANEL_TOKEN) throw new Error('Invalid cPanel configuration');
const url = new URL('/execute/Fileman/get_file_content',origin);
url.searchParams.set('dir','/home/' + CPANEL_USER + '/bingo-private-logs');
url.searchParams.set('file','application.jsonl');
const response = await fetch(url,{ headers:{ Authorization:'cpanel ' + CPANEL_USER + ':' + CPANEL_TOKEN },
  redirect:'error',signal:AbortSignal.timeout(45000) });
const result = await response.json();
if (!response.ok || result.status !== 1 || typeof result.data?.content !== 'string')
  throw new Error('Could not read private diagnostics');
for (const line of result.data.content.trim().split('\n').slice(-50)) {
  try {
    const entry = JSON.parse(line);
    const safe = {};
    for (const key of ['time','event','requestId','stage','code','action']) {
      if (typeof entry[key] === 'string' && /^[A-Za-z0-9_.:-]{1,80}$/.test(entry[key])) safe[key] = entry[key];
    }
    console.log(JSON.stringify(safe));
  } catch { /* Ignore incomplete records. */ }
}

async function privateFile(dir,file) {
  const endpoint = new URL('/execute/Fileman/get_file_content',origin);
  endpoint.searchParams.set('dir',dir);
  endpoint.searchParams.set('file',file);
  const r = await fetch(endpoint,{headers:{Authorization:'cpanel ' + CPANEL_USER + ':' + CPANEL_TOKEN},
    redirect:'error',signal:AbortSignal.timeout(45000)});
  const data = await r.json();
  return r.ok && data.status === 1 ? data.data?.content : null;
}
const home = '/home/' + CPANEL_USER;
const entry = await privateFile(home + '/bingo-passenger','app.js');
const release = /releases\/([a-f0-9]{40}-\d+-\d+)\/server\.mjs/.exec(entry || '')?.[1];
console.log('Installed release',release || 'unrecognized');
const envFile = await privateFile(home,'.bingo-passenger.env');
if (envFile) {
  const { parseEnv } = await import('node:util');
  const env = parseEnv(envFile);
  console.log('Configuration presence',JSON.stringify({
    smtpHostPresent:!!env.SMTP_HOST, smtpPortValid:['465','587'].includes(env.SMTP_PORT || '465'),
    smtpUserPresent:!!env.SMTP_USER,smtpPasswordPresent:!!env.SMTP_PASSWORD,
    emailFromPresent:!!env.EMAIL_FROM,turnstileSecretPresent:!!env.TURNSTILE_SECRET_KEY,
    abuseSecretValid:Buffer.from(env.ABUSE_HASH_SECRET || '','base64').length >= 32,
    expectedSmtpHost:env.SMTP_HOST === 'mail.telente.site'
  }));
}

const sourceFile = await privateFile(home,'.bingo.env');
if (sourceFile && envFile) {
  const { parseEnv } = await import('node:util');
  const source = parseEnv(sourceFile);
  const active = parseEnv(envFile);
  console.log('SMTP configuration comparison',JSON.stringify({
    sourcePasswordPresent:!!source.SMTP_PASSWORD,
    activePasswordMatches:!!source.SMTP_PASSWORD && source.SMTP_PASSWORD === active.SMTP_PASSWORD,
    hostMatches:source.SMTP_HOST === active.SMTP_HOST,
    userMatches:source.SMTP_USER === active.SMTP_USER,
    portMatches:source.SMTP_PORT === active.SMTP_PORT
  }));
}
