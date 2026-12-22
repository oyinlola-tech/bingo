import { readdir, readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

const { CPANEL_API_URL, CPANEL_USER, CPANEL_TOKEN, GITHUB_SHA, GITHUB_RUN_ID, GITHUB_RUN_ATTEMPT } = process.env;
if (!CPANEL_API_URL || !CPANEL_USER || !CPANEL_TOKEN ||
    !/^[a-zA-Z0-9_]+$/.test(CPANEL_USER) || !/^[a-f0-9]{40}$/.test(GITHUB_SHA || '') ||
    !/^\d+$/.test(GITHUB_RUN_ID || '') || !/^\d+$/.test(GITHUB_RUN_ATTEMPT || '')) {
  throw new Error('Missing or invalid deployment configuration');
}
const origin = new URL(CPANEL_API_URL);
if (origin.protocol !== 'https:' || origin.username || origin.password ||
    origin.pathname !== '/' || origin.search || origin.hash) {
  throw new Error('CPANEL_API_URL must be an HTTPS origin');
}
const app = '/home/' + CPANEL_USER + '/bingo-app';
const release = GITHUB_SHA + '-' + GITHUB_RUN_ID + '-' + GITHUB_RUN_ATTEMPT;
const build = new URL('./.cpanel-build/', import.meta.url);

async function upload(dir, files) {
  const form = new FormData();
  form.set('dir', dir);
  form.set('overwrite', '1');
  for (const [index, [name, data]] of files.entries()) {
    form.append('file-' + index, new Blob([data]), name);
  }
  const response = await fetch(new URL('/execute/Fileman/upload_files', origin), {
    method: 'POST', redirect: 'error',
    headers: { Authorization: 'cpanel ' + CPANEL_USER + ':' + CPANEL_TOKEN },
    body: form, signal: AbortSignal.timeout(300000),
  });
  if (!response.ok) throw new Error('cPanel upload HTTP ' + response.status);
  const result = await response.json();
  if (result.status !== 1 || result.data?.failed || result.data?.succeeded !== files.length) {
    throw new Error('cPanel rejected an upload to ' + dir);
  }
}

async function uploadDirectory(source, destination) {
  const entries = await readdir(source, { withFileTypes: true });
  for (const entry of entries) {
    const child = new URL(entry.name + (entry.isDirectory() ? '/' : ''), source);
    if (entry.isDirectory()) await uploadDirectory(child, destination + '/' + entry.name);
    else if (entry.isFile()) await upload(destination, [[entry.name, await readFile(child)]]);
    else throw new Error('Unsupported build entry');
  }
}

async function uapi(module, fn, parameters = {}) {
  const url = new URL('/execute/' + module + '/' + fn, origin);
  for (const [key, value] of Object.entries(parameters)) url.searchParams.set(key, value);
  const response = await fetch(url, {
    method: 'GET', redirect: 'error',
    headers: { Authorization: 'cpanel ' + CPANEL_USER + ':' + CPANEL_TOKEN },
    signal: AbortSignal.timeout(30000),
  });
  if (!response.ok) throw new Error('cPanel ' + module + ' API HTTP ' + response.status);
  const result = await response.json();
  if (result.status !== 1) {
    const errors = Array.isArray(result.errors) ? result.errors.join('; ') : 'request rejected';
    throw new Error('cPanel ' + module + ' API failed: ' + errors);
  }
  return result.data;
}

async function ensurePassengerApp() {
  const data = await uapi('PassengerApps', 'list_applications');
  const applications = Array.isArray(data) ? data :
    data && typeof data === 'object' ? Object.values(data) : null;
  if (!applications) throw new Error('cPanel did not return its Passenger applications');
  const existing = applications.find(item => item && (item.name === 'bingo' || item.app_name === 'bingo'));
  if (!existing) {
    await uapi('PassengerApps', 'register_application', {
      name: 'bingo', path: app, domain: 'bingo.oluwayemi.me', base_uri: '/',
      deployment_mode: 'production', enabled: '1',
    });
  } else if ((existing.path && existing.path !== app) ||
      (existing.domain && existing.domain !== 'bingo.oluwayemi.me')) {
    throw new Error('A Passenger app named bingo exists with a different path or domain; refusing to change it');
  }
}

// Upload an isolated release before switching the startup files.
await uploadDirectory(build, app + '/releases/' + release);
const init = 'import("node:os").then(({homedir}) => { process.env.BINGO_ENV_FILE ||= homedir() + "/.bingo.env"; process.env.BINGO_DATABASE_MODE ||= "postgres"; return import("./releases/' + release + '/';
await upload(app, [
  ['app.js', init + 'server.mjs"); }).catch(error => { console.error("Startup failed", error); process.exitCode = 1; });\n'],
  ['mail-cron.mjs', init + 'mail-cron.mjs"); }).catch(error => { console.error("Mail job failed", error); process.exitCode = 1; });\n'],
  ['import-supabase.mjs', init + 'import-supabase.mjs"); }).catch(error => { console.error("Import failed", error); process.exitCode = 1; });\n'],
  ['bootstrap-secrets.mjs', init + 'bootstrap-secrets.mjs"); }).catch(error => { console.error("Configuration failed", error); process.exitCode = 1; });\n'],
]);
await upload(app + '/tmp', [['restart.txt', String(Date.now())]]);
await ensurePassengerApp();
console.log('Published release ' + release + ' and verified the Passenger app registration');
