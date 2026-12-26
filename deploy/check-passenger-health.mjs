import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { pathToFileURL } from 'node:url';

const run = promisify(execFile);
async function request(path, body) {
  const args = ['--ipv4','--silent','--show-error','--connect-timeout','10','--max-time','25',
    '--write-out','\n%{http_code}'];
  if (body) args.push('-H','Origin: https://bingo.telente.site','-H','Content-Type: application/json','--data',JSON.stringify(body));
  args.push('https://bingo.telente.site' + path);
  const { stdout } = await run('curl',args,{maxBuffer:1024*1024,timeout:30000});
  const split = stdout.lastIndexOf('\n');
  return { status:Number(stdout.slice(split+1)), body:stdout.slice(0,split) };
}
export async function checkHealth() {
  const page = await request('/');
  const challenge = await request('/api/challenge');
  const session = await request('/api/index',{action:'session'});
  let keyPresent = false;
  try { const data = JSON.parse(challenge.body); keyPresent = data.enabled === false || typeof data.site_key === 'string'; } catch {}
  console.log('Passenger HTTPS checks', JSON.stringify({
    landing:page.status, challenge:challenge.status, session:session.status, keyPresent
  }));
  if (page.status !== 200 || challenge.status !== 200 || !keyPresent || session.status !== 401)
    throw new Error('Passenger HTTPS health check failed');
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await checkHealth();
