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

test('remote provider URLs cannot disable certificate verification', async () => {
  const { default: pg } = await import('pg');
  const config = postgresConfig({
    DATABASE_URL:'postgresql://u:p@db.example/game?sslmode=disable&uselibpqcompat=true',
  });
  const client = new pg.Client(config);
  assert.notEqual(client.connectionParameters.ssl, false);
  assert.notEqual(client.connectionParameters.ssl.rejectUnauthorized, false);
  assert.equal(client.connectionParameters.ssl.checkServerIdentity, undefined);
  assert.throws(() => postgresConfig({
    DATABASE_URL:'postgresql://u:p@localhost/game?host=db.example',
  }), /authority/);
});
