import { readdir, readFile } from 'node:fs/promises';

const { CPANEL_API_URL, CPANEL_USER, CPANEL_TOKEN, GITHUB_SHA, GITHUB_RUN_ID, GITHUB_RUN_ATTEMPT } = process.env;
if (!CPANEL_API_URL || !CPANEL_TOKEN || !/^[a-zA-Z0-9_]+$/.test(CPANEL_USER || '') ||
    !/^[a-f0-9]{40}$/.test(GITHUB_SHA || '') || !/^\d+$/.test(GITHUB_RUN_ID || '') ||
    !/^\d+$/.test(GITHUB_RUN_ATTEMPT || '')) throw new Error('Invalid deployment configuration');
const origin = new URL(CPANEL_API_URL);
if (origin.protocol !== 'https:' || origin.username || origin.password ||
    origin.pathname !== '/' || origin.search || origin.hash) throw new Error('Expected HTTPS cPanel origin');
const auth = { Authorization: 'cpanel ' + CPANEL_USER + ':' + CPANEL_TOKEN };
const home = '/home/' + CPANEL_USER;
const app = home + '/bingo-passenger';
const name = 'bingo-passenger';
const domain = 'bingo.telente.site';
const release = GITHUB_SHA + '-' + GITHUB_RUN_ID + '-' + GITHUB_RUN_ATTEMPT;

async function uapi(module, fn, params = {}) {
  const url = new URL('/execute/' + module + '/' + fn, origin);
  for (const [key, value] of Object.entries(params)) url.searchParams.set(key, value);
  const response = await fetch(url, { headers: auth, redirect: 'error', signal: AbortSignal.timeout(45000) });
  if (!response.ok) throw new Error(module + '/' + fn + ' HTTP ' + response.status);
  const result = await response.json();
  if (result.status !== 1) throw new Error(module + '/' + fn + ' rejected');
  return result.data;
}
function list(data) {
  if (Array.isArray(data)) return data;
  if (!data || typeof data !== 'object') throw new Error('Unexpected cPanel response');
  for (const key of ['files', 'applications']) if (Array.isArray(data[key])) return data[key];
  return Object.values(data).filter(item => item && typeof item === 'object');
}
function filename(item) { return String(item.file || item.filename || item.name || item.basename || '').split('/').pop(); }
async function upload(dir, files, overwrite = false) {
  const form = new FormData();
  form.set('dir', dir);
  form.set('overwrite', overwrite ? '1' : '0');
  for (const [i, [file, data]] of files.entries()) form.append('file-' + i, new Blob([data]), file);
  const response = await fetch(new URL('/execute/Fileman/upload_files', origin), {
    method: 'POST', headers: auth, body: form, redirect: 'error', signal: AbortSignal.timeout(300000),
  });
  if (!response.ok) throw new Error('Upload HTTP ' + response.status);
  const result = await response.json();
  if (result.status !== 1 || result.data?.failed || result.data?.succeeded !== files.length)
    throw new Error('Upload rejected for ' + dir);
}
async function uploadTree(source, destination) {
  for (const entry of await readdir(source, { withFileTypes: true })) {
    const child = new URL(entry.name + (entry.isDirectory() ? '/' : ''), source);
    if (entry.isDirectory()) await uploadTree(child, destination + '/' + entry.name);
    else if (entry.isFile()) await upload(destination, [[entry.name, await readFile(child)]]);
    else throw new Error('Unsupported release entry');
  }
}

const apps = list(await uapi('PassengerApps', 'list_applications'));
const existing = apps.find(item => (item.name || item.app_name) === name);
if (existing && (existing.path !== app || existing.domain !== domain || existing.base_uri !== '/'))
  throw new Error('Existing application differs from the requested route');
if (apps.some(item => item.domain === domain && item.base_uri === '/' && item !== existing))
  throw new Error('Requested route is already occupied');
const homeFiles = list(await uapi('Fileman', 'list_files', { dir: home, show_hidden: '1' }));
if (!homeFiles.some(item => filename(item) === '.bingo.env')) throw new Error('Private .bingo.env is missing');
if (!existing && homeFiles.some(item => filename(item) === 'bingo-passenger'))
  throw new Error('Unregistered application directory already exists');
const domains = list(await uapi('DomainInfo', 'domains_data', { format: 'list' }));
if (!domains.some(item => (item.domain || item.servername) === domain)) {
  if (!domains.some(item => (item.domain || item.servername) === 'telente.site'))
    throw new Error('Parent domain is not owned by this account');
  await uapi('SubDomain', 'addsubdomain', {
    domain: 'bingo', rootdomain: 'telente.site', dir: 'public_html/bingo', disallowdot: '1',
  });
  console.log('Created Bingo subdomain');
}
await uploadTree(new URL('./.cpanel-build/', import.meta.url), app + '/releases/' + release);
const entry = (await readFile(new URL('./passenger-entry.cjs', import.meta.url), 'utf8')).replace('__RELEASE__', release);
await upload(app, [['app.js', entry]], Boolean(existing));
if (!existing) {
  await uapi('PassengerApps', 'register_application', {
    name, path: app, domain, base_uri: '/', deployment_mode: 'production', enabled: '1',
  });
}
await upload(app + '/tmp', [['restart.txt', String(Date.now())]], true);
console.log('Published Passenger release ' + release);
let healthy = false;
for (let attempt = 0; attempt < 12; attempt++) {
  try {
    const response = await fetch('https://' + domain + '/api/challenge', {
      redirect: 'manual', signal: AbortSignal.timeout(15000),
    });
    healthy = response.status === 200 && (response.headers.get('content-type') || '').includes('application/json');
    console.log('Health check HTTP', response.status);
    await response.body?.cancel();
    if (healthy) break;
  } catch (error) { console.log('Health check network error', error.cause?.code || error.name); }
  await new Promise(resolve => setTimeout(resolve, 10000));
}
if (!healthy) throw new Error('Release uploaded but HTTPS health check failed');
