// Local static host and Vercel handler adapter for the Godot export.
import { createServer } from 'node:http';
import { createReadStream, existsSync, statSync } from 'node:fs';
import { resolve, extname, sep } from 'node:path';
import handler from './api/index.js';
import challenge from './api/challenge.js';
const root = resolve('public');
const types = { '.html':'text/html', '.js':'text/javascript', '.wasm':'application/wasm',
  '.pck':'application/octet-stream', '.png':'image/png' };
process.env.APP_URL ||= 'http://localhost:3000';
createServer(async (req,res) => {
  const url = new URL(req.url,process.env.APP_URL);
  if (['/api/index','/api/challenge'].includes(url.pathname)) {
    let body = '';
    for await (const part of req) {
      body += part;
      if (body.length > 16384) { res.writeHead(413).end(); return; }
    }
    try { req.body = body ? JSON.parse(body) : {}; }
    catch { res.writeHead(400).end(); return; }
    res.status = n => { res.statusCode = n; return res; };
    res.json = data => { res.setHeader('Content-Type','application/json'); res.end(JSON.stringify(data)); };
    res.redirect = (n,path) => { res.writeHead(n,{Location:path}).end(); };
    await (url.pathname === '/api/challenge' ? challenge : handler)(req,res);
    return;
  }
  const path = resolve(root, '.' + decodeURIComponent(url.pathname === '/' ? '/index.html' : url.pathname));
  if (!path.startsWith(root + sep) || !existsSync(path) || !statSync(path).isFile()) {
    res.writeHead(404).end(); return;
  }
  res.setHeader('Content-Type',types[extname(path)] || 'application/octet-stream');
  createReadStream(path).pipe(res);
}).listen(3000,'127.0.0.1', () => console.log('Bingo at http://localhost:3000'));
