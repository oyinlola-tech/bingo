import { appendFileSync, mkdirSync, renameSync, statSync } from 'node:fs';
import { dirname } from 'node:path';

// Only fixed event names and allowlisted diagnostic codes may enter the log.
export function diagnostic(event, fields = {}) {
  const safe = value => typeof value === 'string' && /^[A-Za-z0-9_:-]{1,80}$/.test(value);
  const record = { time:new Date().toISOString(), event:safe(event) ? event : 'unknown' };
  for (const key of ['requestId','stage','code','action']) if (safe(fields[key])) record[key] = fields[key];
  const line = JSON.stringify(record) + '\n';
  const file = process.env.BINGO_LOG_FILE;
  if (file) {
    try {
      mkdirSync(dirname(file), { recursive:true, mode:0o700 });
      try {
        if (statSync(file).size >= 5 * 1024 * 1024) renameSync(file, file + '.previous');
      } catch (error) { if (error.code !== 'ENOENT') throw error; }
      appendFileSync(file,line,{ mode:0o600 });
      return;
    } catch { console.error('Bingo file logging failed'); }
  }
  console.error(line.trimEnd());
}
export function diagnosticCode(error) {
  const code = error?.code;
  return typeof code === 'string' && /^[A-Z0-9_]{2,40}$/.test(code) ? code : 'UNCLASSIFIED';
}
