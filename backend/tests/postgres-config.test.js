import test from 'node:test';
import assert from 'node:assert/strict';
import { postgresConfig, databaseEndpoint } from '../lib/postgres-config.js';

test('separate PostgreSQL fields preserve special password characters', () => {
  const config = postgresConfig({
    PGHOST:'127.0.0.1', PGPORT:'5432', PGDATABASE:'account_bingo',
    PGUSER:'account_user', PGPASSWORD:'a#b@c:/%',
  });
  assert.equal(config.password,'a#b@c:/%');
  assert.deepEqual(databaseEndpoint(config),['127.0.0.1',5432,'account_bingo']);
  assert.equal(config.ssl,undefined);
});

test('remote connections require verified TLS and URL mode remains supported', () => {
  const config = postgresConfig({ DATABASE_URL:'postgresql://u:p@db.example:5433/game', PGPASSWORD:'p' });
  assert.deepEqual(config.ssl,{ rejectUnauthorized:true });
  assert.deepEqual(databaseEndpoint(config),['db.example',5433,'game']);
});

test('incomplete, conflicting and invalid settings fail closed', () => {
  assert.throws(() => postgresConfig({ PGHOST:'localhost' }), /PGDATABASE/);
  assert.throws(() => postgresConfig({ PGHOST:'localhost', DATABASE_URL:'postgresql://u:p@localhost/db' }), /not both/);
  assert.throws(() => postgresConfig({ PGHOST:'localhost', PGDATABASE:'db', PGUSER:'u', PGPASSWORD:'p', PGPORT:'0' }), /PGPORT/);
  assert.throws(() => postgresConfig({ DATABASE_URL:'https://example.com/db' }), /PostgreSQL URL/);
});

test('Meridian managed PostgreSQL uses the mounted Unix socket', () => {
  const config = postgresConfig({
    DB_HOST:'/var/run/postgresql', DB_PORT:'5432', DB_NAME:'game',
    DB_USER:'game_user', DB_PASSWORD:'p#@', DATABASE_URL:'postgresql://ignored',
  });
  assert.equal(config.host,'/var/run/postgresql');
  assert.equal(config.password,'p#@');
  assert.equal(config.ssl,false);
  assert.deepEqual(databaseEndpoint(config),['/var/run/postgresql',5432,'game']);
  assert.throws(() => postgresConfig({ DB_HOST:'/var/run/postgresql' }), /DB_NAME/);
});
