import { build } from '../backend/node_modules/esbuild/lib/main.js';
await build({
  entryPoints: ['backend/scripts/passenger-probe.js'],
  outfile: 'deploy/.passenger-probe.mjs',
  bundle: true, platform: 'node', format: 'esm', target: 'node22',
  banner: { js: 'import { createRequire } from "node:module"; const require = createRequire(import.meta.url);' },
});
