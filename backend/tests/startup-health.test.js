import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, rm, utimes } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import React from 'react';
import { render } from '@react-email/render';
import { claimHealthNotice } from '../lib/startup-health.js';
import { StartupHealthMessage } from '../emails/startup-health.js';

test('startup notices are shared across workers and can retry after failure', async () => {
  const dir = await mkdtemp(join(tmpdir(),'bingo-health-'));
  try {
    const claims = await Promise.all(Array.from({ length:8 }, () => claimHealthNotice(dir)));
    assert.equal(claims.filter(Boolean).length, 1);
    await claims.find(Boolean)();
    assert.ok(await claimHealthNotice(dir));
    await utimes(join(dir,'startup-health-notice'),new Date(0),new Date(0));
    assert.ok(await claimHealthNotice(dir));
  } finally { await rm(dir,{ recursive:true, force:true }); }
});

test('startup report renders both health states without internal diagnostics', async () => {
  const html = await render(React.createElement(StartupHealthMessage,{
    checks:[{ name:'Database and registration', ok:true },{ name:'SMTP connection', ok:false }],
    startedAt:'2026-12-24 18:00:00', origin:'https://bingo.telente.site'
  }));
  assert.match(html,/Server startup report/);
  assert.match(html,/Passed/);
  assert.match(html,/Needs attention/);
  assert.match(html,/https:\/\/bingo.telente.site/);
});
