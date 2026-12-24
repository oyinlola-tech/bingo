import { checkHealth } from './check-passenger-health.mjs';
const { CPANEL_API_URL, CPANEL_USER, CPANEL_TOKEN } = process.env;
const origin = new URL(CPANEL_API_URL);
if (origin.protocol !== 'https:' || origin.username || origin.password || origin.pathname !== '/' ||
    !/^[a-zA-Z0-9_]+$/.test(CPANEL_USER || '') || !CPANEL_TOKEN) throw new Error('Invalid cPanel configuration');
const auth = { Authorization: 'cpanel ' + CPANEL_USER + ':' + CPANEL_TOKEN };
async function read(module, fn, params = {}) {
  const url = new URL('/execute/' + module + '/' + fn, origin);
  for (const [key, value] of Object.entries(params)) url.searchParams.set(key, value);
  const response = await fetch(url, { headers: auth, redirect: 'error', signal: AbortSignal.timeout(45000) });
  const result = await response.json();
  if (!response.ok || result.status !== 1) throw new Error(module + '/' + fn + ' rejected');
  return result.data;
}
async function upload(dir, file, content, overwrite = false) {
  const form = new FormData();
  form.set('dir', dir);
  form.set('overwrite', overwrite ? '1' : '0');
  form.append('file-0', new Blob([content]), file);
  const response = await fetch(new URL('/execute/Fileman/upload_files', origin), {
    method: 'POST', headers: auth, body: form, redirect: 'error', signal: AbortSignal.timeout(60000),
  });
  const result = await response.json();
  if (!response.ok || result.status !== 1 || result.data?.succeeded !== 1 || result.data?.failed)
    throw new Error('File upload rejected');
}
const home = '/home/' + CPANEL_USER;
const root = home + '/public_html/bingo';
const app = home + '/bingo-passenger';
const array = data => Array.isArray(data) ? data : data?.applications || data?.files || Object.values(data || {});
const domains = array(await read('DomainInfo','domains_data',{ format:'list' }));
const domain = domains.find(d => (d.domain || d.servername) === 'bingo.telente.site');
if ((domain?.documentroot || domain?.docroot || domain?.document_root) !== root)
  throw new Error('Unexpected document root');
const apps = array(await read('PassengerApps','list_applications'));
if (!apps.some(a => (a.name || a.app_name) === 'bingo-passenger' && a.path === app &&
    a.domain === 'bingo.telente.site' && a.base_uri === '/')) throw new Error('Passenger registration mismatch');
const data = await read('Fileman','get_file_content',{ dir:root, file:'.htaccess' });
const original = data.content;
if (typeof original !== 'string') throw new Error('Cannot read existing routing');
let updated = original;
if (!updated.includes('# Bingo Passenger routing')) {
  if (/^\s*Passenger/im.test(updated)) throw new Error('Existing Passenger directives require review');
  updated = '# Bingo Passenger routing\n' +
    'PassengerAppRoot "' + app + '"\n' +
    'PassengerBaseURI /\nPassengerAppType node\nPassengerStartupFile app.js\n' +
    'PassengerNodejs /opt/cpanel/ea-nodejs22/bin/node\nPassengerAppEnv production\n' +
    '# End Bingo Passenger routing\n' + updated;
}
if (!updated.includes('# Bingo HTTPS redirect')) {
  updated = '# Bingo HTTPS redirect\nRewriteEngine On\nRewriteCond %{HTTPS} !=on\n' +
    'RewriteRule ^ https://bingo.telente.site%{REQUEST_URI} [R=301,L,NE]\n' + updated;
}
if (updated !== original) {
  await upload(app, 'htaccess-backup-' + Date.now() + '.txt', original);
  await upload(root, '.htaccess', updated, true);
  console.log('Updated Bingo HTTPS and Passenger routing; saved private backup');
}
await upload(app + '/tmp', 'restart.txt', String(Date.now()), true);
for (let i = 0; i < 6; i++) {
  try {
    await checkHealth();
    process.exit(0);
  } catch {
    if (i < 5) await new Promise(resolve => setTimeout(resolve, 10000));
  }
}
throw new Error('Routing updated; HTTPS health check failed');
