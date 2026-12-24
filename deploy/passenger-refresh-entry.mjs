import { readFile } from 'node:fs/promises';
const { CPANEL_API_URL, CPANEL_USER, CPANEL_TOKEN } = process.env;
const origin = new URL(CPANEL_API_URL);
if (origin.protocol !== 'https:' || origin.username || origin.password || origin.pathname !== '/' ||
    !/^[a-zA-Z0-9_]+$/.test(CPANEL_USER || '') || !CPANEL_TOKEN) throw new Error('Invalid cPanel configuration');
const auth = { Authorization: 'cpanel ' + CPANEL_USER + ':' + CPANEL_TOKEN };
const app = '/home/' + CPANEL_USER + '/bingo-passenger';
async function read(module, fn, params) {
  const url = new URL('/execute/' + module + '/' + fn, origin);
  for (const [key,value] of Object.entries(params || {})) url.searchParams.set(key,value);
  const response = await fetch(url,{headers:auth,redirect:'error',signal:AbortSignal.timeout(45000)});
  const result = await response.json();
  if (!response.ok || result.status !== 1) throw new Error(module + '/' + fn + ' rejected');
  return result.data;
}
async function upload(dir, file, content) {
  const form = new FormData();
  form.set('dir',dir); form.set('overwrite','1');
  form.append('file-0',new Blob([content]),file);
  const response = await fetch(new URL('/execute/Fileman/upload_files',origin),{
    method:'POST',headers:auth,body:form,redirect:'error',signal:AbortSignal.timeout(60000)
  });
  const result = await response.json();
  if (!response.ok || result.status !== 1 || result.data?.succeeded !== 1 || result.data?.failed)
    throw new Error('Upload rejected');
}
const apps = await read('PassengerApps','list_applications');
const list = Array.isArray(apps) ? apps : apps?.applications || Object.values(apps || {});
if (!list.some(a => (a.name || a.app_name) === 'bingo-passenger' && a.path === app &&
  a.domain === 'bingo.telente.site' && a.base_uri === '/')) throw new Error('Passenger registration mismatch');
const current = await read('Fileman','get_file_content',{dir:app,file:'app.js'});
const release = /\.\/releases\/([a-f0-9]{40}-\d+-\d+)\/server\.mjs/.exec(current.content || '')?.[1];
if (!release) throw new Error('Cannot identify current release');
const entry = (await readFile(new URL('./passenger-entry.cjs',import.meta.url),'utf8')).replace('__RELEASE__',release);
const probe = await readFile(new URL('./.passenger-probe.mjs',import.meta.url));
await upload(app,'probe.mjs',probe);
await upload(app,'app.js',entry);
await upload(app + '/tmp','restart.txt',String(Date.now()));
console.log('Refreshed Passenger startup diagnostics');
