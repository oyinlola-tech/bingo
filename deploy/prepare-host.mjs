import { cp, rm, writeFile } from 'node:fs/promises';

const output = new URL('../bingo-server/', import.meta.url);
await rm(output, { recursive: true, force: true });
await cp(new URL('./.cpanel-build/', import.meta.url), output, { recursive: true });
await cp(new URL('./host-entry.mjs', import.meta.url), new URL('entry.mjs', output));
await writeFile(new URL('package.json', output), JSON.stringify({
  name: 'bingo-host', private: true, type: 'module',
  engines: { node: '>=22' }, scripts: { start: 'node entry.mjs' },
}, null, 2) + '\n');
