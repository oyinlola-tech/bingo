// Installed as app.js in the private Passenger application directory.
const fs = require('node:fs/promises');
const os = require('node:os');
const path = require('node:path');
const { randomBytes } = require('node:crypto');
const { parseEnv } = require('node:util');

async function start() {
  if (Number(process.versions.node.split('.')[0]) < 22) {
    throw new Error('Bingo requires Node.js 22 or newer');
  }
  const home = os.homedir();
  const target = path.join(home, '.bingo-passenger.env');
  try {
    await fs.access(target);
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    let content = await fs.readFile(path.join(home, '.bingo.env'), 'utf8');
    const values = parseEnv(content);
    for (const key of ['SESSION_SECRET', 'ABUSE_HASH_SECRET', 'CRON_SECRET']) {
      if (!values[key]) content += '\n' + key + '=' + randomBytes(32).toString('base64') + '\n';
    }
    const temporary = target + '.' + randomBytes(12).toString('hex');
    try {
      await fs.writeFile(temporary, content, { mode: 0o600, flag: 'wx' });
      // Publish once without replacing another process's newly created file.
      try { await fs.link(temporary, target); }
      catch (error) { if (error.code !== 'EEXIST') throw error; }
    } finally { await fs.unlink(temporary).catch(() => {}); }
  }
  const config = parseEnv(await fs.readFile(target, 'utf8'));
  const database = config.DATABASE_URL ? new URL(config.DATABASE_URL) : null;
  if (database
    ? !['postgres:', 'postgresql:'].includes(database.protocol) ||
      !['localhost', '127.0.0.1', '[::1]'].includes(database.hostname) ||
      decodeURIComponent(database.pathname.slice(1)) !== 'telente_bingo' ||
      decodeURIComponent(database.username) !== 'telente_bingo_app'
    : config.PGHOST !== 'localhost' || config.PGDATABASE !== 'telente_bingo' ||
      config.PGUSER !== 'telente_bingo_app') {
    throw new Error('Private configuration does not match the expected local Bingo database');
  }
  process.env.BINGO_LOG_FILE = path.join(home, 'bingo-private-logs', 'application.jsonl');
  process.env.BINGO_ENV_FILE = target;
  process.env.BINGO_DATABASE_MODE = 'postgres';
  process.env.HEALTH_EMAIL_TO = '__HEALTH_EMAIL_TO__';
  process.env.APP_URL = 'https://bingo.telente.site';
  await import('./releases/__RELEASE__/server.mjs');
}
start().catch(error => {
  // Avoid logging connection strings or credentials from dependency errors.
  const missingFunction = /function ([a-zA-Z0-9_.]+)\(/.exec(error.message || '')?.[1];
  console.error('Bingo startup failed:', error.code || error.name,
    missingFunction ? 'missing function ' + missingFunction : '');
  process.exitCode = 1;
});
