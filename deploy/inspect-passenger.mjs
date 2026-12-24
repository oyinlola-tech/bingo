const { CPANEL_API_URL, CPANEL_USER, CPANEL_TOKEN } = process.env;
const origin = new URL(CPANEL_API_URL);
if (origin.protocol !== 'https:' || origin.username || origin.password ||
    origin.pathname !== '/' || !/^[a-zA-Z0-9_]+$/.test(CPANEL_USER || '') || !CPANEL_TOKEN)
  throw new Error('Invalid cPanel configuration');
async function read(module, fn, params = {}) {
  const url = new URL('/execute/' + module + '/' + fn, origin);
  for (const [key, value] of Object.entries(params)) url.searchParams.set(key, value);
  const response = await fetch(url, { headers: { Authorization: 'cpanel ' + CPANEL_USER + ':' + CPANEL_TOKEN },
    redirect: 'error', signal: AbortSignal.timeout(45000) });
  const result = await response.json();
  if (!response.ok || result.status !== 1) throw new Error(module + '/' + fn + ' unavailable');
  return result.data;
}
function list(data) {
  return Array.isArray(data) ? data : data?.files || data?.applications || Object.values(data || {});
}
const name = item => String(item.file || item.filename || item.name || item.basename || '').split('/').pop();
const apps = list(await read('PassengerApps','list_applications'));
for (const app of apps.filter(a => (a.name || a.app_name) === 'bingo-passenger')) {
  console.log('Application', JSON.stringify({ name: app.name || app.app_name, path: app.path,
    domain: app.domain, base_uri: app.base_uri, enabled: app.enabled, mode: app.deployment_mode }));
}
const domains = list(await read('DomainInfo','domains_data',{ format: 'list' }));
const domain = domains.find(d => (d.domain || d.servername) === 'bingo.telente.site');
const root = domain?.documentroot || domain?.docroot || domain?.document_root;
console.log('Domain document root', root || 'missing');
for (const dir of [root, '/home/' + CPANEL_USER + '/bingo-passenger'].filter(Boolean)) {
  try {
    const files = list(await read('Fileman','list_files',{ dir, show_hidden: '1' }));
    console.log('Directory', dir, JSON.stringify(files.map(name)));
    if (files.some(f => name(f) === '.htaccess')) {
      const data = await read('Fileman','get_file_content',{ dir, file: '.htaccess' });
      const directives = String(data.content || '').split('\n').filter(line => /^\s*Passenger/i.test(line));
      console.log('Passenger directives', JSON.stringify(directives));
    }
    for (const file of files.map(name).filter(f => /^(stderr\.log|passenger\.log)$/i.test(f))) {
      const data = await read('Fileman','get_file_content',{ dir, file });
      const content = String(data.content || '');
      console.log('Startup log indicators', JSON.stringify({ file, bytes: content.length,
        nodeVersion: /Node\.js v[\d.]+/.exec(content)?.[0],
        moduleError: /MODULE_NOT_FOUND|ERR_MODULE_NOT_FOUND/.test(content),
        permission: /EACCES|permission denied/i.test(content),
        database: /ECONNREFUSED|password authentication failed|database .* does not exist/i.test(content),
        syntax: /SyntaxError|Unexpected token/.test(content),
        probe: (content.match(/Bingo PostgreSQL capabilities: \{[a-zA-Z0-9_":,]+\}/g) || []).slice(-1),
      probeError: (content.match(/Bingo PostgreSQL probe failed: [A-Za-z0-9_]+/g) || []).slice(-1),
      startup: /Bingo startup failed/.test(content), startupReason: /Bingo startup failed: ([A-Za-z0-9_]+)/.exec(content)?.[1], missingFunctions:[...new Set(content.match(/missing function [a-zA-Z0-9_.]+/g) || [])] }));
    }
  } catch { console.log('Directory inspection unavailable', dir); }
}
const appRoot = '/home/' + CPANEL_USER + '/bingo-passenger';
try {
  const logs = list(await read('Fileman','list_files',{ dir:appRoot + '/logs', show_hidden:'1' }));
  console.log('Log files', JSON.stringify(logs.map(name)));
  for (const file of logs.map(name).filter(f => /^[a-zA-Z0-9_.-]+\.(log|txt)$/.test(f)).slice(0,5)) {
    const data = await read('Fileman','get_file_content',{ dir:appRoot + '/logs', file });
    const content = String(data.content || '');
    console.log('Log indicators', JSON.stringify({ file, bytes:content.length,
      nodeVersion:/Node\.js v[\d.]+/.exec(content)?.[0],
      codes:[...new Set(content.match(/ECONNREFUSED|ETIMEDOUT|EACCES|ENOENT|ERR_MODULE_NOT_FOUND|MODULE_NOT_FOUND|SyntaxError|TypeError|Error|FATAL|28P01|42P01|Bingo startup failed|Passenger|permission denied|password authentication failed|Node.js 22/g) || [])] }));
  }
} catch { console.log('Passenger logs unavailable'); }
try {
  const files = list(await read('Fileman','list_files',{ dir:'/home/' + CPANEL_USER, show_hidden:'1' }));
  console.log('Private configuration present', files.some(f => name(f) === '.bingo-passenger.env'));
  if (files.some(f => name(f) === '.bingo-passenger.env')) {
    const { parseEnv } = await import('node:util');
    const data = await read('Fileman','get_file_content',{dir:'/home/' + CPANEL_USER, file:'.bingo-passenger.env'});
    const config = parseEnv(data.content);
    let url;
    try { if (config.DATABASE_URL) url = new URL(config.DATABASE_URL); } catch {}
    console.log('Private configuration checks', JSON.stringify({
      hasUrl:!!config.DATABASE_URL, validUrl:!!url,
      localHost:!!url && ['localhost','127.0.0.1','[::1]'].includes(url.hostname),
      expectedDatabase:!!url && decodeURIComponent(url.pathname.slice(1)) === 'telente_bingo',
      expectedUser:!!url && decodeURIComponent(url.username) === 'telente_bingo_app',
      hasFields:!!config.PGHOST && !!config.PGDATABASE && !!config.PGUSER,
      sessionKeyBytes:Buffer.from(config.SESSION_SECRET || '', 'base64').length,
      hasAbuseKey:!!config.ABUSE_HASH_SECRET, hasCronKey:!!config.CRON_SECRET
    }));
  }

} catch { console.log('Private configuration metadata unavailable'); }
for (const path of ['/', '/api/challenge']) {
  try {
    const r = await fetch('https://bingo.telente.site' + path,{ redirect:'manual', signal:AbortSignal.timeout(15000) });
    console.log('Public', path, r.status, r.headers.get('content-type'), r.headers.get('server'));
    await r.body?.cancel();
  } catch { console.log('Public request failed'); }
}
