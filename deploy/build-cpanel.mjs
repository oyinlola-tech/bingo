import { build } from '../backend/node_modules/esbuild/lib/main.js';
import { cp, mkdir, rm } from 'node:fs/promises';
import { createReadStream, createWriteStream } from 'node:fs';
import { createGzip, constants } from 'node:zlib';
import { pipeline } from 'node:stream/promises';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const output = new URL('./.cpanel-build/', import.meta.url);
await rm(output, { recursive: true, force: true });
await mkdir(output, { recursive: true });
await build({
  absWorkingDir: root,
  entryPoints: { server: 'backend/server.js', 'mail-cron': 'backend/scripts/mail-cron.js',
    'import-supabase': 'backend/scripts/import-supabase.js',
    'bootstrap-secrets': 'backend/scripts/bootstrap-secrets.js' },
  outdir: fileURLToPath(output),
  outExtension: { '.js': '.mjs' },
  bundle: true,
  platform: 'node',
  format: 'esm',
  target: 'node22',
  banner: { js: 'import { createRequire as __bingoCreateRequire } from "node:module"; const require = __bingoCreateRequire(import.meta.url);' },
});
if (process.env.BINGO_SPLIT_DEPLOY === 'true') {
  await mkdir(new URL('public/', output), { recursive: true });
  await cp(new URL('../backend/public/error.html', import.meta.url), new URL('public/error.html', output));
} else {
  await cp(new URL('../backend/public/', import.meta.url), new URL('public/', output), { recursive: true });
  for (const file of ['index.pck', 'index.wasm']) {
    const source = new URL('public/' + file, output);
    await pipeline(createReadStream(source), createGzip({ level: constants.Z_BEST_COMPRESSION }),
      createWriteStream(new URL('public/' + file + '.gz', output)));
  }
}
await cp(new URL('../backend/postgres/', import.meta.url), new URL('postgres/', output), { recursive: true });
