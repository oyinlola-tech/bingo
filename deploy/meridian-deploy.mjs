import { randomBytes } from 'node:crypto';
import { parseEnv } from 'node:util';

const { CPANEL_API_URL, CPANEL_USER, CPANEL_TOKEN } = process.env;
if (!CPANEL_API_URL || !CPANEL_USER || !CPANEL_TOKEN) throw new Error('Missing cPanel configuration');
const origin = new URL(CPANEL_API_URL);
if (origin.protocol !== 'https:' || origin.username || origin.password || origin.pathname !== '/')
  throw new Error('Expected a secure cPanel origin');

async function call(module, method, params = {}, post = false) {
  const url = new URL('/execute/' + module + '/' + method, origin);
  const form = new URLSearchParams(params);
  if (!post) url.search = form.toString();
  const response = await fetch(url, {
    method: post ? 'POST' : 'GET', redirect: 'error',
    headers: { Authorization: 'cpanel ' + CPANEL_USER + ':' + CPANEL_TOKEN },
    ...(post ? { body: form } : {}), signal: AbortSignal.timeout(30000),
  });
  const raw = await response.json();
  const result = raw.result || raw;
  if (!response.ok || result.status !== 1) {
    const detail = JSON.stringify(result.errors || []);
    const categories = ['env_not_editable','database_exists','database_error','database_unavailable',
      'db_error','feature_disabled','invalid_parameter','permission_denied','internal_error',
      'domain_unavailable','requires_build','concurrent_update'];
    const words = new Set(('the a an is are was not does exist database databases postgresql postgres mysql engine ' +
      'user users account name named specified requested linked link create created system could cannot can be found ' +
      'on this server for to of with and or existing already owned by cpanel application app feature enabled ' +
      'permission denied requires required connection access privileges grant role socket missing unavailable ' +
      'available running installed invalid valid must failed failure error environment variables file source ' +
      'only supported configured configuration password').split(' '));
    const safeMessages = (Array.isArray(result.errors) ? result.errors : []).map(message =>
      String(message).replace(/[A-Za-z_][A-Za-z_0-9]*|[0-9]+/g, word =>
        words.has(word.toLowerCase()) ? word : '[redacted]').slice(0, 400));
    console.log('Failure diagnostics:', JSON.stringify({
      messages: safeMessages,
      category: result.metadata?.error_category || raw.metadata?.error_category || null,
      matches: categories.filter(x => detail.includes(x)),
      mentions: ['postgresql','postgres','socket','database','environment','permission','parameter',
        'user','feature','password','could not find','does not exist','not found','not owned',
        'already exists','already linked','failed to create','failed to link','unable to',
        'not available','not enabled','not installed','not running','not supported','invalid',
        'cannot','must','grant','privileges','disabled','link','create']
        .filter(x => detail.toLowerCase().includes(x))
    }));
    throw new Error(module + '/' + method + ' failed');
  }
  return result.data;
}
async function appState() {
  const data = await call('WebApp', 'list');
  const apps = Array.isArray(data) ? data : data?.apps || data?.applications || Object.values(data || {});
  const app = apps.find(a => a?.name === 'bingo');
  if (!app || app.domain !== 'bingo.telente.site' || app.category !== 'server' || app.runtime !== 'nodejs')
    throw new Error('Expected the existing Bingo Node.js server application');
  return app;
}

const app = await appState();
const source = app.source || {};
if (!String(source.url || '').includes('oyinlola-tech/bingo') ||
    (source.branch && source.branch !== 'main'))
  throw new Error('Bingo source must be the GitHub repository on main');
if (app.deployed || app.status !== 'created' || Object.keys(app.env || {}).length || app.db)
  throw new Error('Refusing to replace an already configured application');

const file = await call('Fileman', 'get_file_content', { dir: '/home/' + CPANEL_USER, file: '.bingo.env' });
const privateEnv = parseEnv(String(file?.content || ''));
const keys = ['DATABASE_URL','SMTP_HOST','SMTP_PORT','SMTP_USER','SMTP_PASSWORD','EMAIL_FROM',
  'SESSION_SECRET','ABUSE_HASH_SECRET','CRON_SECRET','TURNSTILE_SITE_KEY','TURNSTILE_SECRET_KEY','TRUSTED_PROXY_IPS'];
const env = Object.fromEntries(keys.filter(k => privateEnv[k]).map(k => [k, privateEnv[k]]));
for (const key of ['DATABASE_URL','SMTP_HOST','SMTP_USER','SMTP_PASSWORD','EMAIL_FROM','TURNSTILE_SITE_KEY','TURNSTILE_SECRET_KEY'])
  if (!env[key]) throw new Error('Private configuration missing ' + key);
const db = new URL(env.DATABASE_URL);
if (!['postgres:', 'postgresql:'].includes(db.protocol) ||
    !['localhost','127.0.0.1','[::1]'].includes(db.hostname))
  throw new Error('Expected the existing local cPanel PostgreSQL database');
const dbName = decodeURIComponent(db.pathname.slice(1));
if (!dbName || !dbName.startsWith(CPANEL_USER + '_') || !/^[a-zA-Z0-9_]+$/.test(dbName))
  throw new Error('Unexpected cPanel database name');
const databases = await call('Postgresql','list_databases');
if (!JSON.stringify(databases).includes(JSON.stringify(dbName)))
  throw new Error('The configured database is not owned by this cPanel account');
// Meridian injects its own DATABASE_URL and DB_* values after linking.
delete env.DATABASE_URL;
env.APP_URL = 'https://bingo.telente.site';
env.BINGO_DATABASE_MODE = 'postgres';
env.CORS_ALLOWED_ORIGINS = '';
env.SESSION_SECRET ||= randomBytes(32).toString('base64');
env.ABUSE_HASH_SECRET ||= randomBytes(32).toString('base64');
env.CRON_SECRET ||= randomBytes(32).toString('hex');
if (Buffer.from(env.SESSION_SECRET,'base64').length !== 32 ||
    Buffer.from(env.ABUSE_HASH_SECRET,'base64').length < 32)
  throw new Error('Existing session or abuse secret has invalid length');

await call('WebApp','configure', {
  name:'bingo', db:'link', db_engine:'postgresql', db_name:dbName,
});
await call('WebApp','configure', {
  name:'bingo', runtime_tag:'22', package_manager:'npm', mode:'production',
  build_command:'npm run build', startup_command:'npm start', output_dir:'',
  env:JSON.stringify(env),
}, true);
console.log('Bingo environment configured and existing database linked');
await call('WebApp','redeploy',{ name:'bingo' });
for (let i = 0; i < 60; i++) {
  await new Promise(resolve => setTimeout(resolve,10000));
  const current = await appState();
  if (current.status === 'errored' || current.last_deploy?.status === 'failed')
    throw new Error('Deployment failed: ' + (current.last_deploy?.error_category || 'check cPanel App Logs'));
  if (current.status === 'running') {
    const response = await fetch('https://bingo.telente.site/api/challenge', {
      redirect:'manual', signal:AbortSignal.timeout(15000),
    }).catch(() => null);
    if (response?.status === 200 && response.headers.get('content-type')?.includes('application/json')) {
      await response.body?.cancel();
      console.log('Bingo is running and the API returned JSON');
      process.exit(0);
    }
    await response?.body?.cancel();
  }
}
throw new Error('Deployment or HTTPS health check did not complete; inspect cPanel App Logs');
