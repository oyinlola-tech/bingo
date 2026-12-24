import test from 'node:test';
import assert from 'node:assert/strict';
import { allowedOrigin, applyCors } from '../lib/cors.js';

test('CORS only permits explicitly configured origins', () => {
  const previous = [process.env.APP_URL, process.env.CORS_ALLOWED_ORIGINS];
  process.env.APP_URL = 'https://bingo.oluwayemi.me';
  process.env.CORS_ALLOWED_ORIGINS = 'https://preview.example.com';
  try {
    assert.equal(allowedOrigin('https://bingo.oluwayemi.me'), true);
    assert.equal(allowedOrigin('https://preview.example.com'), true);
    assert.equal(allowedOrigin('https://bingo.oluwayemi.me.evil.example'), false);
    assert.equal(allowedOrigin(undefined), false);
    const headers = {};
    let status, ended = false;
    const res = {
      setHeader: (key, value) => { headers[key] = value; },
      status: value => { status = value; },
      end: () => { ended = true; },
    };
    assert.equal(applyCors({ method: 'OPTIONS', headers: { origin: 'https://bingo.oluwayemi.me' } }, res), true);
    assert.equal(status, 204);
    assert.equal(ended, true);
    assert.equal(headers['Access-Control-Allow-Origin'], 'https://bingo.oluwayemi.me');
    assert.equal(headers['Access-Control-Allow-Credentials'], 'true');
    delete headers['Access-Control-Allow-Origin'];
    applyCors({ method: 'OPTIONS', headers: { origin: 'https://evil.example' } }, res);
    assert.equal(status, 403);
    assert.equal(headers['Access-Control-Allow-Origin'], undefined);
  } finally {
    for (const [index, key] of ['APP_URL', 'CORS_ALLOWED_ORIGINS'].entries()) {
      if (previous[index] === undefined) delete process.env[key];
      else process.env[key] = previous[index];
    }
  }
});
