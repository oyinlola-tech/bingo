import test from 'node:test';
import assert from 'node:assert/strict';
import { turnstileEnabled } from '../lib/turnstile.js';
import challenge from '../api/challenge.js';

test('paused challenge returns a usable response in PostgreSQL production', () => {
  const mode = process.env.BINGO_DATABASE_MODE;
  try {
    process.env.BINGO_DATABASE_MODE = 'postgres';
    assert.equal(turnstileEnabled(),false);
    let result;
    const res = { setHeader() {}, status(code) { this.code = code; return this; },
      json(body) { result = body; return this; } };
    challenge({ method:'GET', headers:{} },res);
    assert.equal(res.code,200);
    assert.deepEqual(result,{ enabled:false });
  } finally {
    if (mode === undefined) delete process.env.BINGO_DATABASE_MODE;
    else process.env.BINGO_DATABASE_MODE = mode;
  }
});
