import pg from 'pg';
import { postgresConfig } from '../lib/postgres-config.js';

try {
  if (process.env.BINGO_ENV_FILE) process.loadEnvFile(process.env.BINGO_ENV_FILE);
  const client = new pg.Client(postgresConfig());
  await client.connect();
  try {
    const { rows } = await client.query(`select current_setting('server_version_num') as version,
      to_regprocedure('pg_catalog.hashtextextended(text,bigint)') is not null as extended_hash,
      to_regprocedure('pg_catalog.gen_random_uuid()') is not null as builtin_uuid,
      exists(select 1 from pg_available_extensions where name='pgcrypto') as pgcrypto_available`);
    console.error('Bingo PostgreSQL capabilities:', JSON.stringify(rows[0]));
  } finally { await client.end(); }
} catch (error) {
  console.error('Bingo PostgreSQL probe failed:', error.code || error.name);
}
