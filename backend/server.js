// Node/Passenger entry point. The Godot export and API share one origin.
import { createServer } from 'node:http';
import { createReadStream, statSync, existsSync } from 'node:fs';
import { resolve, extname, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import api from './api/index.js';
import challenge from './api/challenge.js';
import emailHook from './api/send-auth-email.js';
import mailWorker from './api/mail-worker.js';

if (process.env.BINGO_ENV_FILE) process.loadEnvFile(process.env.BINGO_ENV_FILE);
if (process.env.BINGO_DATABASE_MODE === 'postgres') {
  const { migrate } = await import('./migrate.js');
  await migrate();
}
const root = fileURLToPath(new URL('./public/', import.meta.url)).replace(/\/$/, '');
const types = { '.html':'text/html; charset=utf-8', '.js':'text/javascript; charset=utf-8',
  '.wasm':'application/wasm', '.pck':'application/octet-stream', '.png':'image/png',
  '.ico':'image/x-icon', '.json':'application/json' };
const routes = { '/api/index':api, '/api/challenge':challenge,
  '/api/send-auth-email':emailHook, '/api/mail-worker':mailWorker };

const server = createServer(async (req,res) => {
  res.setHeader('X-Content-Type-Options','nosniff');
  res.setHeader('Referrer-Policy','no-referrer');
  res.status = n => { res.statusCode = n; return res; };
  res.json = data => {
    res.setHeader('Content-Type','application/json');
    res.end(JSON.stringify(data));
  };
  res.redirect = (n,path) => { res.writeHead(n,{ Location:path }).end(); };
  try {
    const url = new URL(req.url,'http://localhost');
    const route = routes[url.pathname];
    if (route) {
      // The signed email hook must receive the original request stream.
      if (url.pathname === '/api/index' && req.method === 'POST') {
        let length = 0;
        const chunks = [];
        for await (const chunk of req) {
          length += chunk.length;
          if (length > 16384) { res.status(413).json({ error:'Request too large' }); return; }
          chunks.push(chunk);
        }
        try { req.body = JSON.parse(Buffer.concat(chunks).toString('utf8')); }
        catch { res.status(400).json({ error:'Invalid JSON' }); return; }
      }
      await route(req,res);
      return;
    }
    if (!['GET','HEAD'].includes(req.method)) { res.writeHead(405).end(); return; }
    const pathname = decodeURIComponent(url.pathname);
    const path = resolve(root, '.' + (pathname === '/' ? '/index.html' : pathname));
    if (!path.startsWith(root + sep) || !existsSync(path) || !statSync(path).isFile()) {
      res.writeHead(404).end(); return;
    }
    res.setHeader('Content-Type',types[extname(path)] || 'application/octet-stream');
    res.setHeader('Cache-Control','no-cache');
    if (req.method === 'HEAD') { res.end(); return; }
    createReadStream(path).on('error',() => res.destroy()).pipe(res);
  } catch {
    if (!res.headersSent) res.status(500).json({ error:'Service unavailable' });
    else res.destroy();
  }
});
const port = process.env.PORT || 3000;
server.listen(/^\d+$/.test(String(port)) ? Number(port) : port);
