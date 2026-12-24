// Reads only our redacted application diagnostics through the cPanel API.
const { CPANEL_API_URL, CPANEL_USER, CPANEL_TOKEN } = process.env;
const origin = new URL(CPANEL_API_URL);
if (origin.protocol !== 'https:' || origin.username || origin.password || origin.pathname !== '/' ||
    !/^[a-zA-Z0-9_]+$/.test(CPANEL_USER || '') || !CPANEL_TOKEN) throw new Error('Invalid cPanel configuration');
const url = new URL('/execute/Fileman/get_file_content',origin);
url.searchParams.set('dir','/home/' + CPANEL_USER + '/bingo-private-logs');
url.searchParams.set('file','application.jsonl');
const response = await fetch(url,{ headers:{ Authorization:'cpanel ' + CPANEL_USER + ':' + CPANEL_TOKEN },
  redirect:'error',signal:AbortSignal.timeout(45000) });
const result = await response.json();
if (!response.ok || result.status !== 1 || typeof result.data?.content !== 'string')
  throw new Error('Could not read private diagnostics');
for (const line of result.data.content.trim().split('\n').slice(-50)) {
  try {
    const entry = JSON.parse(line);
    const safe = {};
    for (const key of ['time','event','requestId','stage','code','action']) {
      if (typeof entry[key] === 'string' && /^[A-Za-z0-9_.:-]{1,80}$/.test(entry[key])) safe[key] = entry[key];
    }
    console.log(JSON.stringify(safe));
  } catch { /* Ignore incomplete records. */ }
}
