import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { diagnostic, diagnosticCode } from '../lib/diagnostics.js';

test('private diagnostics exclude arbitrary request data and error messages', () => {
  const dir = mkdtempSync(join(tmpdir(),'bingo-logs-'));
  const previous = process.env.BINGO_LOG_FILE;
  process.env.BINGO_LOG_FILE = join(dir,'app.jsonl');
  try {
    diagnostic('api_failure',{ requestId:'abc-123',stage:'email_transport',code:'EAUTH',
      email:'private@example.com',password:'secret',action:'bad value' });
    const record = JSON.parse(readFileSync(process.env.BINGO_LOG_FILE,'utf8'));
    assert.equal(record.code,'EAUTH');
    assert.equal(record.stage,'email_transport');
    assert.equal(record.email,undefined);
    assert.equal(record.password,undefined);
    assert.equal(record.action,undefined);
    assert.equal(diagnosticCode(new Error('secret')),'UNCLASSIFIED');
    assert.equal(diagnosticCode({code:'23505'}),'23505');
  } finally {
    if (previous === undefined) delete process.env.BINGO_LOG_FILE;
    else process.env.BINGO_LOG_FILE = previous;
    rmSync(dir,{recursive:true,force:true});
  }
});
