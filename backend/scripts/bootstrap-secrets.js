import { readFile, writeFile, rename, chmod } from 'node:fs/promises';
import { randomBytes } from 'node:crypto';

const path = process.env.BINGO_ENV_FILE;
if (!path) throw new Error('BINGO_ENV_FILE is required');
let content = await readFile(path,'utf8');
for (const key of ['SESSION_SECRET','ABUSE_HASH_SECRET','CRON_SECRET']) {
  const line = new RegExp('^' + key + '=(.*)$','m');
  const match = content.match(line);
  if (match && match[1].trim() && !['""',"''"].includes(match[1].trim())) continue;
  const value = key + '=' + randomBytes(32).toString('base64');
  content = match ? content.replace(line,value) : content + '\n' + value + '\n';
}
const temporary = path + '.' + randomBytes(8).toString('hex');
await writeFile(temporary,content,{ mode:0o600,flag:'wx' });
await rename(temporary,path);
await chmod(path,0o600);
console.log('Private configuration secrets are ready.');
