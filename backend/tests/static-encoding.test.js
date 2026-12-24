import test from 'node:test';
import assert from 'node:assert/strict';
import { acceptsGzip } from '../lib/static-encoding.js';

test('gzip negotiation respects explicit exclusions and wildcards', () => {
  for (const header of ['gzip', 'br, gzip;q=0.8', '*;q=0.5']) assert.equal(acceptsGzip(header), true);
  for (const header of ['', 'br', 'gzip;q=0', '*;q=1, gzip;q=0', 'gzip;q=invalid']) {
    assert.equal(acceptsGzip(header), false);
  }
});
