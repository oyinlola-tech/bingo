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
if (original.includes('# Bingo Passenger routing')) {
  console.log('Bingo routing block already present');
} else {
  if (/^\s*Passenger/im.test(original)) throw new Error('Existing Passenger directives require review');
  await upload(app, 'htaccess-backup-' + Date.now() + '.txt', original);
  const block = '# Bingo Passenger routing\n' +
    'PassengerAppRoot "' + app + '"\n' +
    'PassengerBaseURI /\nPassengerAppType node\nPassengerStartupFile app.js\n' +
    'PassengerNodejs /opt/cpanel/ea-nodejs22/bin/node\nPassengerAppEnv production\n' +
    '# End Bingo Passenger routing\n';
  await upload(root, '.htaccess', block + original, true);
  console.log('Installed domain-specific Passenger routing and saved private backup');
}
await upload(app + '/tmp', 'restart.txt', String(Date.now()), true);
for (let i = 0; i < 6; i++) {
  try {
    const response = await fetch('https://bingo.telente.site/api/challenge', {
      redirect:'manual', signal:AbortSignal.timeout(15000),
    });
    console.log('HTTPS health', response.status, response.headers.get('content-type'));
    const healthy = response.status === 200 && response.headers.get('content-type')?.includes('application/json');
    await response.body?.cancel();
    if (healthy) process.exit(0);
  } catch { console.log('HTTPS request unavailable'); }
  await new Promise(resolve => setTimeout(resolve, 10000));
}
throw new Error('Routing updated; HTTPS health check failed');
