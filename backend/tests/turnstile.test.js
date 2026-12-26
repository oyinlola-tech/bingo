import test from 'node:test';
import assert from 'node:assert/strict';
import { turnstileEnabled } from '../lib/turnstile.js';
import challenge from '../api/challenge.js';

test('challenge is enabled by default and fails closed without keys', () => {
  const old = process.env.BINGO_TURNSTILE_ENABLED;
  const site = process.env.TURNSTILE_SITE_KEY;
  const secret = process.env.TURNSTILE_SECRET_KEY;
  try {
    delete process.env.BINGO_TURNSTILE_ENABLED;
    assert.equal(turnstileEnabled(),true);
    process.env.BINGO_TURNSTILE_ENABLED = 'false';
    assert.equal(turnstileEnabled(),false);
    let result;
    const res = { setHeader() {}, status(code) { this.code = code; return this; },
      json(body) { result = body; return this; } };
    challenge({ method:'GET', headers:{} },res);
    assert.equal(res.code,200);
    assert.deepEqual(result,{ enabled:false });
    process.env.BINGO_TURNSTILE_ENABLED = 'true';
    delete process.env.TURNSTILE_SITE_KEY;
    delete process.env.TURNSTILE_SECRET_KEY;
    challenge({ method:'GET', headers:{} },res);
    assert.equal(res.code,503);
  } finally {
    for (const [key,value] of Object.entries({ BINGO_TURNSTILE_ENABLED:old,
      TURNSTILE_SITE_KEY:site, TURNSTILE_SECRET_KEY:secret })) {
      if (value === undefined) delete process.env[key]; else process.env[key] = value;
    }
  }
});

test('PostgreSQL deployment cannot bypass the challenge through the pause flag', () => {
  const mode = process.env.BINGO_DATABASE_MODE;
  const enabled = process.env.BINGO_TURNSTILE_ENABLED;
  try {
    process.env.BINGO_DATABASE_MODE = 'postgres';
    process.env.BINGO_TURNSTILE_ENABLED = 'false';
    assert.equal(turnstileEnabled(),true);
  } finally {
    for (const [key,value] of Object.entries({ BINGO_DATABASE_MODE:mode, BINGO_TURNSTILE_ENABLED:enabled })) {
      if (value === undefined) delete process.env[key]; else process.env[key] = value;
    }
  }
});
