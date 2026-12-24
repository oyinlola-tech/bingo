// Node/Passenger entry point. The Godot export and API share one origin.
import { createServer } from 'node:http';
import { randomUUID } from 'node:crypto';
import { acceptsGzip } from './lib/static-encoding.js';
import { diagnostic, diagnosticCode } from './lib/diagnostics.js';
import { checkSmtp } from './lib/smtp-check.js';
import { checkRegistration } from './lib/registration-check.js';
import { createReadStream, statSync, existsSync } from 'node:fs';
import { readFile } from 'node:fs/promises';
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
const errorPage = await readFile(new URL('./public/error.html', import.meta.url), 'utf8');
const errorCopy = {
  400: ['That move needs a second look', 'Something in the request did not quite line up. Check it and try again.', 'Check and retry'],
  401: ['Your seat is waiting', 'Sign in to pick up where your game left off.', 'Go to the game'],
  403: ['This room is private', 'You do not have permission to open this page.', 'Back to safety'],
  404: ['That number is not on the board', 'We could not find the page you were looking for.', 'Return to the game'],
  405: ['That button has no move here', 'This page does not accept that kind of request.', 'Return to the game'],
  408: ['The turn took too long', 'The connection timed out before we could finish. Please try again.', 'Try again'],
  413: ['That request is a little too big', 'Please shorten it and send it again.', 'Return to the game'],
  429: ['Let’s take turns', 'There have been too many requests. Wait a moment, then try again.', 'Try again shortly'],
  500: ['A tile slipped out of place', 'Something went wrong on our side. Your game data is still protected.', 'Try again'],
  502: ['The other side missed a call', 'Our game service did not answer. Give it a moment and try again.', 'Try again'],
  503: ['We are tidying the game room', 'The service is temporarily unavailable. Please come back in a moment.', 'Try again soon'],
  504: ['The call took too long', 'The game service did not answer in time. Please try again.', 'Try again'],
};
function sendError(res, status) {
  const [title, detail, action] = errorCopy[status] || errorCopy[500];
  const markup = errorPage.replaceAll('{{STATUS}}', String(status))
    .replaceAll('{{TITLE}}', title).replaceAll('{{DETAIL}}', detail).replaceAll('{{ACTION}}', action);
  res.writeHead(status, { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' });
  res.end(markup);
}
const types = { '.html':'text/html; charset=utf-8', '.js':'text/javascript; charset=utf-8',
  '.wasm':'application/wasm', '.pck':'application/octet-stream', '.png':'image/png',
  '.ico':'image/x-icon', '.json':'application/json', '.ttf':'font/ttf' };
const routes = { '/api/index':api, '/api/challenge':challenge,
  '/api/send-auth-email':emailHook, '/api/mail-worker':mailWorker };

const server = createServer(async (req,res) => {
  let apiRequest = false;
  req.bingoRequestId = randomUUID();
  res.setHeader('X-Content-Type-Options','nosniff');
  res.setHeader('Referrer-Policy','no-referrer');
  if (process.env.APP_URL?.startsWith('https://')) res.setHeader('Strict-Transport-Security','max-age=31536000');
  res.status = n => { res.statusCode = n; return res; };
  res.json = data => {
    res.setHeader('Content-Type','application/json');
    res.end(JSON.stringify(data));
  };
  res.redirect = (n,path) => { res.writeHead(n,{ Location:path }).end(); };
  try {
    const base = process.env.BINGO_BASE_PATH;
    if (base && (req.url === base || req.url.startsWith(base + '/'))) {
      req.url = req.url.slice(base.length) || '/';
    }
    const url = new URL(req.url,'http://localhost');
    const route = routes[url.pathname];
    if (route) {
      apiRequest = true;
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
    if (!['GET','HEAD'].includes(req.method)) { sendError(res,405); return; }
    const pathname = decodeURIComponent(url.pathname);
    const path = resolve(root, '.' + (pathname === '/' ? '/index.html' : pathname));
    if (!path.startsWith(root + sep) || !existsSync(path) || !statSync(path).isFile()) {
      sendError(res,404); return;
    }
    res.setHeader('Content-Type',types[extname(path)] || 'application/octet-stream');
    res.setHeader('Cache-Control','no-cache');
    let source = path;
    if (['.pck','.wasm'].includes(extname(path))) {
      res.setHeader('Vary','Accept-Encoding');
      if (acceptsGzip(req.headers['accept-encoding']) && existsSync(path + '.gz')) {
        source = path + '.gz';
        res.setHeader('Content-Encoding','gzip');
      }
    }
    res.setHeader('Content-Length',statSync(source).size);
    if (req.method === 'HEAD') { res.end(); return; }
    createReadStream(source).on('error',() => res.destroy()).pipe(res);
  } catch (error) {
    if (!res.headersSent && error instanceof URIError) sendError(res,400);
    else if (!res.headersSent && apiRequest) {
      diagnostic('api_failure',{ requestId:req.bingoRequestId,stage:req.bingoStage || 'request',code:diagnosticCode(error) });
      res.status(503).json({ error:'Service unavailable. Please try again.',reference:req.bingoRequestId });
    }
    else if (!res.headersSent) sendError(res,500);
    else res.destroy();
  }
});
const port = process.env.PORT || 3000;
server.listen(/^\d+$/.test(String(port)) ? Number(port) : port, () => {
  diagnostic('server_started');
  if (process.env.BINGO_LOG_FILE && process.env.BINGO_DATABASE_MODE === 'postgres') {
    const report = stage => error => diagnostic('startup_check_failed',{ stage,code:diagnosticCode(error) });
    void checkSmtp().catch(report('smtp_check'));
    void checkRegistration().catch(report('registration_check'));
  }
});
