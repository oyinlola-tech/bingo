import { spawn } from 'node:child_process';
import { createServer } from 'node:net';
import { randomBytes } from 'node:crypto';

const database = process.env.BINGO_TEST_POSTGRES_URL;
if (!database) throw new Error('A disposable BINGO_TEST_POSTGRES_URL is required');
const listener = createServer();
await new Promise(resolve => listener.listen(0,'127.0.0.1',resolve));
const port = listener.address().port;
await new Promise(resolve => listener.close(resolve));
const child = spawn(process.execPath,['deploy/.cpanel-build/server.mjs'],{
  env:{ ...process.env, DATABASE_URL:database, BINGO_DATABASE_MODE:'postgres', PORT:String(port),
    SESSION_SECRET:randomBytes(32).toString('base64'), ABUSE_HASH_SECRET:randomBytes(32).toString('base64'),
    BINGO_TURNSTILE_ENABLED:'true', TURNSTILE_SITE_KEY:'test-site-key', TURNSTILE_SECRET_KEY:'test-secret-key' }, stdio:['ignore','pipe','pipe'],
});
let failed = false;
child.on('exit', () => { failed = true; });
child.stdout.resume();
child.stderr.resume();
try {
  let ready = false;
  for (let i=0; i<60 && !failed; i++) {
    try {
      const health = await fetch('http://127.0.0.1:' + port + '/api/challenge',{signal:AbortSignal.timeout(1000)});
      const page = await fetch('http://127.0.0.1:' + port + '/', {signal:AbortSignal.timeout(1000)});
      ready = health.ok && page.ok && (await health.json()).enabled === false;
      await page.body?.cancel();
      if (ready) break;
    } catch {}
    await new Promise(resolve => setTimeout(resolve,1000));
  }
  if (!ready) throw new Error('Bundled server failed its startup smoke test');
  console.log('Bundled server health and landing page passed');
} finally { child.kill(); }
