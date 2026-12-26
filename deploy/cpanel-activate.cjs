const fs = require('node:fs');
const path = require('node:path');
const [app, release] = process.argv.slice(2);
if (!app || !/^[a-f0-9]{40}-git$/.test(release || '')) throw new Error('Invalid release');
const entry = path.join(app,'app.js');
const current = fs.readFileSync(entry,'utf8');
const pattern = /\.\/releases\/[a-zA-Z0-9_-]+\/server\.mjs/g;
if ([...current.matchAll(pattern)].length !== 1) throw new Error('Unexpected Passenger entry');
for (const file of ['server.mjs','public/index.pck','public/index.wasm']) {
  if (!fs.statSync(path.join(app,'releases',release,file)).size) throw new Error('Incomplete release');
}
const next = current.replace(pattern,'./releases/' + release + '/server.mjs');
fs.copyFileSync(entry,entry + '.previous');
fs.writeFileSync(entry + '.next',next,{ mode:0o644 });
fs.renameSync(entry + '.next',entry);
fs.writeFileSync(path.join(app,'tmp','restart.txt'),String(Date.now()));
