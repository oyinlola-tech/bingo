import test from 'node:test';
import assert from 'node:assert/strict';
import { legacySql, legacyHelpers } from '../lib/postgres-legacy.js';

test('legacy SQL uses server-supplied randomness and PostgreSQL 10 trigger syntax', () => {
  const sql = legacySql(`create extension if not exists pgcrypto with schema extensions;
create table t(id uuid default gen_random_uuid());
create trigger t after insert on t execute function f();
select extensions.gen_random_bytes(6),hashtextextended('a',42);`);
  assert.doesNotMatch(sql,/pgcrypto|gen_random_uuid|gen_random_bytes|hashtextextended|execute function/);
  assert.match(sql,/public\.bingo_uuid/);
  assert.match(sql,/public\.bingo_lock_key/);
  assert.match(sql,/execute procedure/);
  assert.match(legacyHelpers,/Secure random IDs unavailable/);
});
