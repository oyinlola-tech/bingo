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
  if (!response.ok || result.status !== 1)
    throw new Error(module + '/' + method + ' failed (' + (result.metadata?.error_category || response.status) + ')');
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
const source = JSON.stringify(app.source || {});
if (!source.includes('oyinlola-tech/bingo') || !source.includes('main')) {
  console.log('Source diagnostics:', JSON.stringify({
    type: typeof app.source, keys: Object.keys(app.source || {}),
    repoMatch: source.includes('oyinlola-tech/bingo'), mainMatch: source.includes('main')
  }));
  throw new Error('Bingo source must be the GitHub repository on main');
}
if (app.deployed || app.status !== 'created' || Object.keys(app.env || {}).length)
  throw new Error('Refusing to replace an already deployed or configured application');

const file = await call('Fileman', 'get_file_content', { dir: '/home/' + CPANEL_USER, file: '.bingo.env' });
const privateEnv = parseEnv(String(file?.content || ''));
const keys = ['DATABASE_URL','SMTP_HOST','SMTP_PORT','SMTP_USER','SMTP_PASSWORD','EMAIL_FROM',
  'SESSION_SECRET','ABUSE_HASH_SECRET','CRON_SECRET','TURNSTILE_SITE_KEY','TURNSTILE_SECRET_KEY','TRUSTED_PROXY_IPS'];
const env = Object.fromEntries(keys.filter(k => privateEnv[k]).map(k => [k, privateEnv[k]]));
for (const key of ['DATABASE_URL','SMTP_HOST','SMTP_USER','SMTP_PASSWORD','EMAIL_FROM','TURNSTILE_SITE_KEY','TURNSTILE_SECRET_KEY'])
  if (!env[key]) throw new Error('Private configuration missing ' + key);
const db = new URL(env.DATABASE_URL);
if (!['postgres:', 'postgresql:'].includes(db.protocol) ||
    ['localhost','127.0.0.1','[::1]'].includes(db.hostname))
  throw new Error('A reachable PostgreSQL URL is required inside the container');
db.searchParams.delete('uselibpqcompat');
db.searchParams.set('sslmode','verify-full');
env.DATABASE_URL = db.toString();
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
  name:'bingo', runtime_tag:'22', package_manager:'npm', mode:'production',
  build_command:'npm run build', startup_command:'npm start', output_dir:'',
  env:JSON.stringify(env),
}, true);
console.log('Bingo environment configured; deploying existing application');
await call('WebApp','deploy',{ name:'bingo' });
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
