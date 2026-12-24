const { CPANEL_API_URL, CPANEL_USER, CPANEL_TOKEN } = process.env;
if (!CPANEL_API_URL || !CPANEL_USER || !CPANEL_TOKEN) throw new Error('Missing cPanel configuration');
const base = new URL(CPANEL_API_URL);
if (base.protocol !== 'https:' || base.pathname !== '/' || base.username || base.password)
  throw new Error('Expected an HTTPS cPanel origin');

async function read(module, method, params = {}) {
  const url = new URL('/execute/' + module + '/' + method, base);
  for (const [key, value] of Object.entries(params)) url.searchParams.set(key, value);
  const response = await fetch(url, {
    headers: { Authorization: 'cpanel ' + CPANEL_USER + ':' + CPANEL_TOKEN },
    redirect: 'error', signal: AbortSignal.timeout(30000),
  });
  const result = await response.json();
  if (!response.ok || result.status !== 1) throw new Error(module + '/' + method + ' failed');
  return result.data;
}
const domains = await read('DomainInfo', 'domains_data', { format: 'list' });
const list = Array.isArray(domains) ? domains : Object.values(domains || {});
const target = list.find(d => (d.domain || d.servername) === 'bingo.telente.site');
console.log('Bingo telente domain:', JSON.stringify({ owned: !!target,
  documentRootPresent: !!(target?.documentroot || target?.docroot || target?.document_root) }));
const apps = await read('PassengerApps', 'list_applications');
for (const app of Array.isArray(apps) ? apps : Object.values(apps || {})) {
  if (String(app.name || app.app_name || '').includes('bingo')) {
    console.log('Bingo application:', JSON.stringify({
      name: app.name || app.app_name, domain: app.domain, path: app.path,
      base_uri: app.base_uri, enabled: app.enabled,
    }));
  }
}
for (const dir of ['bingo-api', 'bingo-api/releases', 'bingo-api/tmp', 'bingo-node', 'bingo-node/tmp']) {
  try {
    const entries = await read('Fileman', 'list_files', { dir: '/home/' + CPANEL_USER + '/' + dir });
    const files = Array.isArray(entries) ? entries : entries?.files || [];
    console.log('Directory', dir, files.map(f => f.file || f.name || f.filename).filter(Boolean).join(', '));
  } catch { console.log('Directory', dir, 'unavailable'); }
}
if (target) {
  const dir = target.documentroot || target.docroot || target.document_root;
  if (dir) {
    try {
      const data = await read('Fileman', 'list_files', { dir, show_hidden: '1' });
      const files = Array.isArray(data) ? data : data?.files || [];
      console.log('Bingo web root files:', files.map(f => f.file || f.name || f.filename).filter(Boolean).join(', '));
    } catch { console.log('Bingo web root unavailable'); }
  }
}
const primary = list.find(d => (d.domain || d.servername) === 'telente.site');
const root = primary?.documentroot || primary?.docroot || primary?.document_root;
if (root) {
  try {
    const data = await read('Fileman', 'get_file_content', { dir: root, file: '.htaccess' });
    console.log('Primary routing:', JSON.stringify({
      hasBingo: String(data?.content || '').includes('bingo-api'),
      hasPassenger: String(data?.content || '').includes('Passenger'),
    }));
  } catch { console.log('Primary routing unavailable'); }
}
for (const host of ['bingo.telente.site']) {
  try {
    const response = await fetch('https://' + host + '/api/challenge', {
      redirect: 'manual', signal: AbortSignal.timeout(15000),
    });
    console.log(host, response.status, response.headers.get('content-type'));
    await response.body?.cancel();
  } catch { console.log(host, 'unreachable'); }
}
try {
  const data = await read('Fileman', 'list_files', { dir: '/home/' + CPANEL_USER + '/.cpanel/logs', show_hidden: '1' });
  const files = Array.isArray(data) ? data : data?.files || [];
  const matches = files.map(f => f.file || f.name || f.filename).filter(f => typeof f === 'string' && /deploy.*bingo|bingo.*deploy/i.test(f));
  console.log('Bingo Meridian deployment logs:', matches.length);
  if (matches.length) {
    const file = matches.sort().at(-1);
    const log = await read('Fileman', 'get_file_content', { dir: '/home/' + CPANEL_USER + '/.cpanel/logs', file });
    const content = String(log?.content || '');
    console.log('Bingo latest deploy log indicators:', JSON.stringify({
      staticCategory: /category: static/i.test(content),
      provisioning: /provisioning/i.test(content),
      buildFailure: /build failed|build error|npm ERR!/i.test(content),
      startFailure: /startup failed|start command failed|failed to start/i.test(content),
      databaseError: /ECONNREFUSED|ENOTFOUND|DATABASE_URL is required|PGHOST is required/i.test(content),
      completed: /deployment successful|deployed successfully|app is running/i.test(content),
      permissionError: /permission denied|EACCES/i.test(content),
    }));
  }
} catch { console.log('Bingo Meridian deployment logs unavailable through Fileman'); }
for (const method of ['has_feature', 'list', 'get_owned_domains']) {
  try {
    const url = new URL('/execute/WebApp/' + method, base);
    const response = await fetch(url, {
      headers: { Authorization: 'cpanel ' + CPANEL_USER + ':' + CPANEL_TOKEN },
      redirect: 'error', signal: AbortSignal.timeout(30000),
    });
    const raw = await response.json();
    const result = raw.result || raw;
    if (result.status !== 1) {
      console.log('WebApp', method, 'unavailable'); continue;
    }
    const data = result.data;
    if (method === 'list') {
      const apps = Array.isArray(data) ? data : Array.isArray(data?.apps) ? data.apps :
        Array.isArray(data?.applications) ? data.applications : Object.values(data || {});
      for (const app of apps) if (app && String(app.name || '').includes('bingo')) {
        const safe = {};
        for (const key of ['name','domain','status','category','framework','runtime','runtime_tag',
          'appdir','build_command','startup_command','output_dir','package_manager','source_type','branch','git_branch','mode'])
          if (app[key] !== undefined) safe[key] = app[key];
        safe.availableFields = Object.keys(app);
        safe.envKeys = app.env && typeof app.env === 'object' ? Object.keys(app.env) : null;
        safe.envTextPresent = typeof app.env_text === 'string' && app.env_text.length > 0;
        safe.last_deploy = app.last_deploy ? {
          status: app.last_deploy.status, error_category: app.last_deploy.error_category
        } : null;
        console.log('Bingo WebApp:', JSON.stringify(safe));
      }
      console.log('WebApp list count:', apps.length);
    } else if (method === 'has_feature') {
      console.log('WebApp feature response type:', typeof data);
    } else {
      console.log('WebApp target domain owned:', JSON.stringify(data).includes('bingo.telente.site'));
    }
  } catch { console.log('WebApp', method, 'unavailable'); }
}
try {
  const file = await read('Fileman', 'get_file_content', { dir: '/home/' + CPANEL_USER, file: '.bingo.env' });
  const values = {};
  for (const line of String(file?.content || '').split(/\r?\n/)) {
    const match = line.match(/^([A-Z_][A-Z_0-9]*)=(.*)$/);
    if (match) values[match[1]] = match[2].trim().replace(/^["']|["']$/g, '');
  }
  console.log('Private config readiness:', JSON.stringify({
    presentKeys: Object.keys(values).filter(k => !!values[k]),
    localPgHost: ['localhost','127.0.0.1','::1'].includes(values.PGHOST),
    hasDatabaseUrl: !!values.DATABASE_URL
  }));
} catch { console.log('Private config readiness: unavailable'); }
try {
  const file = await read('Fileman','get_file_content',{ dir:'/home/' + CPANEL_USER, file:'.bingo.env' });
  const { parseEnv } = await import('node:util');
  const url = new URL(parseEnv(file.content).DATABASE_URL);
  const name = decodeURIComponent(url.pathname.slice(1));
  const data = await read('Postgresql','list_databases');
  const entries = Array.isArray(data) ? data : Object.values(data || {});
  console.log('PostgreSQL database match shape:', JSON.stringify({
    count:entries.length, fieldMatches:entries.map(entry => typeof entry === 'object' && entry ?
      Object.keys(entry).filter(key => entry[key] === name) : entry === name ? ['value'] : [])
  }));
  const available = await read('WebApp','get_available');
  console.log('WebApp capability fields:', JSON.stringify(Object.keys(available || {})));
} catch { console.log('Database capability inspection unavailable'); }
for (const type of ['build','app']) {
  try {
    const data = await read('WebApp','fetch_logs',{ name:'bingo', log_type:type, lines:'150' });
    const lines = Array.isArray(data?.lines) ? data.lines : [];
    const text = lines.join('\n');
    const flags = ['EUSAGE','ENOENT','EACCES','ENOMEM','ENOSPC','EAI_AGAIN','ENOTFOUND',
      'ECONNREFUSED','ETIMEDOUT','ERR_MODULE_NOT_FOUND','ERR_INVALID_ARG_TYPE',
      'DATABASE_URL is required','PGHOST is required','DB_NAME is required','socket',
      'package-lock','npm ci','npm error','npm ERR!','permission denied',
      'unsupported engine','EBADENGINE','requires_build','build failed','Cannot find module',
      'migration','does not exist','SSL','certificate','Killed'];
    console.log('Bingo ' + type + ' log indicators:', JSON.stringify({
      lines:lines.length, matches:flags.filter(flag => text.toLowerCase().includes(flag.toLowerCase()))
    }));
  } catch { console.log('Bingo ' + type + ' logs unavailable'); }
}
try {
  const dir = '/home/' + CPANEL_USER + '/.cpanel/logs';
  const data = await read('Fileman','list_files',{ dir, show_hidden:'1' });
  const files = Array.isArray(data) ? data : data?.files || [];
  const matches = files.map(f => f.file || f.name || f.filename)
    .filter(f => typeof f === 'string' && /deploy.*bingo|bingo.*deploy/i.test(f)).sort();
  const file = await read('Fileman','get_file_content',{ dir, file:matches.at(-1) });
  const text = String(file?.content || '');
  const flags = ['EUSAGE','ENOENT','EACCES','ENOMEM','ENOSPC','EAI_AGAIN','ENOTFOUND',
    'ECONNREFUSED','ETIMEDOUT','ERR_MODULE_NOT_FOUND','EBADENGINE','npm error','npm ERR!',
    'package-lock','npm ci','npm install','npm run build','node_modules','permission denied',
    'unsupported engine','build failed','build error','Cannot find module','Killed','out of memory',
    'exit code','not found','podman','container','esbuild','lockfile','ENOTDIR','manifest','pull','denied','authentication','rate limit',
    'toomanyrequests','no space','storage','cgroup','overlay','network','tls','certificate',
    'image','registry','timeout','failed','permission','mount','invalid','exec','not supported',
    'connection refused','unauthorized','short-name','architecture','platform'];
  console.log('Bingo deploy log detail flags:', JSON.stringify({
    bytes:text.length, matches:flags.filter(flag => text.toLowerCase().includes(flag.toLowerCase())),
    exitCodes:[...text.matchAll(/exit code[: ]+(\d+)/gi)].map(match => Number(match[1]))
  }));
} catch { console.log('Bingo deploy log detail unavailable'); }
try {
  const dir = '/home/' + CPANEL_USER + '/.cpanel/logs';
  const data = await read('Fileman','list_files',{ dir, show_hidden:'1' });
  const files = Array.isArray(data) ? data : data?.files || [];
  const names = files.map(f => f.file || f.name || f.filename)
    .filter(f => typeof f === 'string' && /deploy.*bingo|bingo.*deploy/i.test(f)).sort();
  const file = await read('Fileman','get_file_content',{ dir, file:names.at(-1) });
  const words = new Set(('deploying category server static image docker io library node provisioning the container ' +
    'error failed failure exit code with from to at on in of for a an and or not no such file directory ' +
    'podman build run start starting initialize initializing source reading manifest pull pulling access denied ' +
    'cannot could unable create creating storage overlay mount mounting operation permitted permission ' +
    'network connection refused timeout timed out invalid argument executable found executable format ' +
    'unsupported architecture platform system resource temporarily unavailable name already exists ' +
    'container runtime crun runc seccomp cgroup namespace rootless policy registry TLS certificate ' +
    'process exited status code output stderr stdout warning connect connecting bus dbus d bus systemd ' +
    'user users session login linger lingering loginctl system service services root userns subuid subgid ' +
    'uid gid mapping mappings is are was were does exist exists does not medium found available ' +
    'daemon socket sockets command commands failed returned reason internal unexpected response ' +
    'scope unit units dbus-daemon xdg runtime directory missing requires required configured ' +
    'configuration enabled disabled enable host supervisor no such file empty volume volumes ' +
    'address already in use listening listen proxy registry authentication credentials unauthorized ' +
    'unshare clone chown chmod permissions chowning chownat fuse fuse-overlayfs slirp4netns ' +
    'netavark pasta iptables network database storage driver graphroot runroot ' +
    'read write read-only filesystem feature flags argument parsing invalid name container ' +
    'OCI runtime attempted exit error running command session manager access denied forbidden').toLowerCase().split(' '));
  const lines = String(file?.content || '').split('\n').filter(Boolean).map(line =>
    (line.match(/[A-Za-z_]+|[0-9]+|[^A-Za-z_0-9]+/g) || []).map(token =>
      /^[0-9]+$/.test(token) && Number(token) < 1000 ? token :
      /^[A-Za-z_]+$/.test(token) ? (words.has(token.toLowerCase()) ? token : '[redacted]') : token
    ).join('').slice(0,350)).slice(-10);
  console.log('Sanitized provisioning log:', JSON.stringify(lines));
} catch { console.log('Sanitized provisioning log unavailable'); }
try {
  const dir = '/home/' + CPANEL_USER + '/.cpanel/logs';
  const data = await read('Fileman','list_files',{ dir, show_hidden:'1' });
  const files = Array.isArray(data) ? data : data?.files || [];
  const names = files.map(f => f.file || f.name || f.filename)
    .filter(f => typeof f === 'string' && /deploy.*bingo|bingo.*deploy/i.test(f)).sort();
  const file = await read('Fileman','get_file_content',{ dir, file:names.at(-1) });
  const text = String(file?.content || '').toLowerCase();
  const terms = ['user.max_user_namespaces','kernel.unprivileged_userns_clone',
    'user namespaces','user namespace','userns','is 0','subuid','subgid',
    'rootless','podman','cloudlinux','disabled','not enabled','cannot create',
    'operation not permitted'];
  console.log('Podman host indicators:', JSON.stringify(terms.filter(t => text.includes(t))));
} catch { console.log('Podman host indicators unavailable'); }
