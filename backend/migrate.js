import { readdir, readFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { pool } from './lib/postgres.js';
import { legacySql, legacyHelpers, migrationLock } from './lib/postgres-legacy.js';

export async function migrate() {
  const db = await pool().connect();
  try {
    await db.query('begin');
    await db.query('select pg_advisory_xact_lock($1::bigint)', [migrationLock]);
    if (db.bingoLegacy) {
      const helpers = await db.query("select to_regprocedure('public.bingo_uuid()') as helper");
      if (!helpers.rows[0].helper) await db.query(legacyHelpers);
    }
    const ledger = await db.query("select to_regclass('public.bingo_schema_migrations') as name");
    if (!ledger.rows[0].name) {
      const existing = await db.query("select to_regclass('public.profiles') as profiles, to_regclass('auth.users') as users");
      if (existing.rows[0].profiles || existing.rows[0].users)
        throw new Error('Existing untracked Bingo schema. Review and baseline it manually.');
      await db.query('create table public.bingo_schema_migrations (name text primary key, checksum text not null, applied_at timestamptz not null default now())');
      await db.query('revoke all on public.bingo_schema_migrations from public');
    }
    const dir = new URL('./postgres/migrations/', import.meta.url);
    const files = (await readdir(dir)).filter(f => /^\d+_.*\.sql$/.test(f)).sort();
    for (const name of files) {
      const sql = await readFile(new URL(name, dir), 'utf8');
      const checksum = createHash('sha256').update(sql).digest('hex');
      const previous = await db.query('select checksum from public.bingo_schema_migrations where name=$1',[name]);
      if (previous.rowCount) {
        if (previous.rows[0].checksum !== checksum) throw new Error('Applied migration changed: ' + name);
        continue;
      }
      await db.query(db.bingoLegacy ? legacySql(sql) : sql);
      await db.query('revoke execute on all functions in schema public from public');
      await db.query('insert into public.bingo_schema_migrations(name,checksum) values($1,$2)',[name,checksum]);
      console.log('Applied migration', name);
    }
    await db.query('commit');
  } catch (error) {
    await db.query('rollback');
    throw error;
  } finally { db.release(); }
}

