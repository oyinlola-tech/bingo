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
const split = process.env.BINGO_SPLIT_DEPLOY === 'true';
const selector = process.env.BINGO_SELECTOR_DEPLOY === 'true';
if (selector && !split) throw new Error('Selector deployment requires split mode');
const appName = selector ? 'bingo-node' : split ? 'bingo-api' : 'bingo';
const domain = split ? 'telente.site' : 'bingo.oluwayemi.me';
const baseUri = selector ? '/bingo-node' : split ? '/bingo-api' : '/';
const app = '/home/' + CPANEL_USER + (selector ? '/bingo-node' : split ? '/bingo-api' : '/bingo-app');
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
  const occupied = applications.find(item => item && item.domain === domain && item.base_uri === baseUri &&
    (item.name || item.app_name) !== appName);
  if (occupied) throw new Error('The requested Passenger route is already occupied');
  const existing = applications.find(item => item && (item.name === appName || item.app_name === appName));
  if (!existing) {
    await uapi('PassengerApps', 'register_application', {
      name: appName, path: app, domain, base_uri: baseUri,
      deployment_mode: 'production', enabled: '1',
    });
  } else if ((existing.path && existing.path !== app) ||
      (existing.domain && existing.domain !== domain) ||
      (existing.base_uri && existing.base_uri !== baseUri)) {
    throw new Error('A Passenger app named bingo exists with a different path or domain; refusing to change it');
  }
  return existing || { name: appName, domain, path: app, base_uri: baseUri };
}

function records(data) {
  if (Array.isArray(data)) return data;
  if (!data || typeof data !== 'object') return [];
  for (const key of ['files','applications','data']) if (Array.isArray(data[key])) return data[key];
  return Object.values(data).filter(value => value && typeof value === 'object');
}

function field(record, names) {
  for (const name of names) if (typeof record?.[name] === 'string' || typeof record?.[name] === 'number') return record[name];
  return '';
}

async function reportHostingState(application) {
  const safeApp = {
    name: field(application, ['name','app_name']),
    domain: field(application, ['domain']),
    path: field(application, ['path']),
    base_uri: field(application, ['base_uri']),
    enabled: field(application, ['enabled']),
    deployment_mode: field(application, ['deployment_mode']),
  };
  console.log('cPanel Passenger app:', JSON.stringify(safeApp));
  try {
    const domains = await uapi('DomainInfo','list_domains');
    console.log('cPanel domain mapping:', JSON.stringify({
      bingo_domain_present: JSON.stringify(domains).includes('bingo.oluwayemi.me'),
    }));
  } catch {
    console.log('cPanel domain mapping: metadata lookup unavailable');
  }
  try {
    const domains = records(await uapi('DomainInfo','domains_data',{ format: 'list' }));
    const bingo = domains.find(item => field(item,['domain','servername']) === 'bingo.oluwayemi.me');
    const documentRoot = field(bingo,['documentroot','docroot','document_root']);
    console.log('cPanel web root:', bingo ? JSON.stringify({
      found: true, document_root: documentRoot,
    }) : JSON.stringify({ found: false }));
    if (documentRoot) {
      const entries = records(await uapi('Fileman','list_files',{ dir: documentRoot, show_hidden: '1' }));
      const htaccess = entries.some(item => field(item,['file','filename','name','basename']) === '.htaccess');
      console.log('cPanel domain routing file:', JSON.stringify({ htaccess_present: htaccess }));
      if (htaccess) {
        const fileData = await uapi('Fileman','get_file_content',{ dir: documentRoot, file: '.htaccess' });
        const contents = typeof fileData?.content === 'string' ? fileData.content : '';
        console.log('Passenger routing directives:', JSON.stringify({
          app_root: contents.includes('PassengerAppRoot'),
          base_uri: contents.includes('PassengerBaseURI'),
          startup_file: contents.includes('PassengerStartupFile'),
          node_runtime: contents.includes('PassengerNodejs'),
        }));
      }
    }
  } catch {
    console.log('cPanel web root: metadata lookup unavailable');
  }
  try {
    const entries = records(await uapi('Fileman','list_files',{ dir: '/home/' + CPANEL_USER, show_hidden: '1' }));
    const env = entries.find(item => field(item,['file','filename','name','basename']) === '.bingo.env');
    console.log('cPanel environment file:', env
      ? JSON.stringify({ exists: true, bytes: field(env,['size','filesize']) })
      : JSON.stringify({ exists: false }));
  } catch {
    console.log('cPanel environment file: metadata lookup unavailable');
  }
  try {
    const entries = records(await uapi('Fileman','list_files',{ dir: app }));
    const names = entries.map(item => String(field(item,['file','filename','name','basename'])).split('/').pop());
    console.log('cPanel app root files:', JSON.stringify({
      startup: names.includes('app.js'), release_directory: names.includes('releases'), restart_directory: names.includes('tmp'),
    }));
  } catch {
    console.log('cPanel app root files: metadata lookup unavailable');
  }
  try {
    const response = await fetch('https://bingo.oluwayemi.me/api/challenge', {
      redirect: 'manual', signal: AbortSignal.timeout(15000),
    });
    console.log('Public app route:', JSON.stringify({ status: response.status,
      content_type: response.headers.get('content-type') || '' }));
    await response.body?.cancel();
  } catch (error) {
    console.log('Public app route: request failed (' + (error?.cause?.code || error?.name || 'network') + ')');
  }
}

// Upload an isolated release before switching the startup files.
if (selector) {
  // CloudLinux Selector must create this environment in its UI first.
  const entries = records(await uapi('Fileman', 'list_files', { dir: app, show_hidden: '1' }));
  if (!entries.some(item => String(field(item, ['file','filename','name','basename'])).split('/').pop() === 'app.js'))
    throw new Error('Create the bingo-node Node.js Selector application with startup file app.js first');
} else if (split) {
  // Check the route before uploading or changing anything.
  const apps = await uapi('PassengerApps', 'list_applications');
  const list = Array.isArray(apps) ? apps : Object.values(apps || {});
  if (list.some(item => item.domain === domain && item.base_uri === baseUri &&
      (item.name || item.app_name) !== appName)) throw new Error('Passenger route is occupied');
}
await uploadDirectory(build, app + '/releases/' + release);
const init = 'import("node:os").then(({homedir}) => { process.env.BINGO_ENV_FILE ||= homedir() + "/.bingo.env"; process.env.BINGO_DATABASE_MODE ||= "postgres"; ' +
  (split ? 'process.env.BINGO_BASE_PATH = "' + baseUri + '"; ' : '') + 'return import("./releases/' + release + '/';
await upload(app, [
  ['app.js', init + 'server.mjs"); }).catch(error => { console.error("Startup failed", error); process.exitCode = 1; });\n'],
  ['mail-cron.mjs', init + 'mail-cron.mjs"); }).catch(error => { console.error("Mail job failed", error); process.exitCode = 1; });\n'],
  ['import-supabase.mjs', init + 'import-supabase.mjs"); }).catch(error => { console.error("Import failed", error); process.exitCode = 1; });\n'],
  ['bootstrap-secrets.mjs', init + 'bootstrap-secrets.mjs"); }).catch(error => { console.error("Configuration failed", error); process.exitCode = 1; });\n'],
]);
await upload(app + '/tmp', [['restart.txt', String(Date.now())]]);
const application = selector ? null : await ensurePassengerApp();
console.log('Published release ' + release + (selector ? ' to the existing Node.js Selector directory' :
  ' and verified the Passenger app registration'));
if (split) {
  try {
    const response = await fetch('https://telente.site' + baseUri + '/api/challenge', {
      redirect: 'manual', signal: AbortSignal.timeout(30000),
    });
    console.log('Split API challenge HTTP:', response.status, response.headers.get('content-type'));
    await response.body?.cancel();
    if (response.status !== 200) throw new Error('Split API health check did not return 200');
  } catch (error) {
    throw new Error('Release uploaded but API health check failed: ' + (error.cause?.code || error.message));
  }
} else await reportHostingState(application);
