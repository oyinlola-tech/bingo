// One-time, read-only source snapshot. The destination must be a fresh Bingo database.
import pg from 'pg';
import { pool } from '../lib/postgres.js';
import { postgresConfig, databaseEndpoint } from '../lib/postgres-config.js';
import { migrate } from '../migrate.js';
import { migrationLock } from '../lib/postgres-legacy.js';
import { identityKey } from '../lib/abuse.js';

if (process.env.BINGO_ENV_FILE) process.loadEnvFile(process.env.BINGO_ENV_FILE);
if (!process.env.SOURCE_DATABASE_URL) throw new Error('SOURCE_DATABASE_URL is required');
const sourceUrl = new URL(process.env.SOURCE_DATABASE_URL);
const sourceEndpoint = databaseEndpoint({ connectionString: process.env.SOURCE_DATABASE_URL });
if (JSON.stringify(sourceEndpoint) === JSON.stringify(databaseEndpoint(postgresConfig())))
  throw new Error('Source and destination must differ');
const source = new pg.Client({
  connectionString:process.env.SOURCE_DATABASE_URL,
  ...(!['localhost','127.0.0.1','::1'].includes(sourceUrl.hostname) ? { ssl:{ rejectUnauthorized:true } } : {})
});
const tables = [
  ['profiles','id'], ['player_statistics','user_id'], ['game_rooms','id'],
  ['game_room_players',null], ['game_boards',null], ['game_moves',null],
  ['game_results',null], ['account_trust',null], ['security_events',null], ['abuse_signals',null]
];
const quote = s => '"' + s.replaceAll('"','""') + '"';
let dest;
try {
  await source.connect();
  await source.query('begin isolation level repeatable read read only');
  dest = await pool().connect();
  const counts = {};
  for (const [table] of tables) {
    const r = await source.query('select count(*)::text as n from public.' + quote(table));
    counts[table] = Number(r.rows[0].n);
  }
  const users = await source.query('select count(*)::text as n from auth.users');
  counts.users = Number(users.rows[0].n);
  console.log('Source row counts:',JSON.stringify(counts));
  if (!process.argv.includes('--apply')) {
    console.log('Dry run only. Use --apply after reviewing backups and destination.');
  } else {
    // Migrations are independently transactional and never reset existing tables.
    dest.release(); dest = null;
    await migrate();
    dest = await pool().connect();
    await dest.query('begin');
    await dest.query('select pg_advisory_xact_lock($1::bigint)', [migrationLock]);
    const occupied = await dest.query('select exists(select 1 from auth.users) or exists(select 1 from public.game_rooms) as occupied');
    if (occupied.rows[0].occupied) throw new Error('Destination is not empty; import refused');
    const bad = await source.query(
      "select count(*)::int as n from auth.users u left join public.profiles p on p.id=u.id " +
      "where p.id is null or u.email is null or u.encrypted_password is null or u.encrypted_password !~ '^\\$2[aby]\\$'");
    if (bad.rows[0].n) throw new Error('Source contains unsupported accounts; review before importing');
    await source.query(
      "declare import_users cursor for select u.id,lower(u.email) as email,u.encrypted_password,u.email_confirmed_at," +
      "coalesce(u.raw_user_meta_data,'{}'::jsonb)||jsonb_build_object('username',p.username) as raw_user_meta_data,u.created_at " +
      "from auth.users u join public.profiles p on p.id=u.id");
    while (true) {
      const batch = await source.query('fetch 500 from import_users');
      if (!batch.rowCount) break;
      for (const u of batch.rows) await dest.query(
        'insert into auth.users(id,email,encrypted_password,email_confirmed_at,raw_user_meta_data,created_at) values($1,$2,$3,$4,$5,$6)',
        [u.id,u.email,u.encrypted_password,u.email_confirmed_at,u.raw_user_meta_data,u.created_at]);
    }
    await source.query('close import_users');
    for (const [table,primary] of tables) {
      const colResult = await dest.query(
        'select column_name from information_schema.columns where table_schema=$1 and table_name=$2 order by ordinal_position',
        ['public',table]);
      const cols = colResult.rows.map(r => r.column_name);
      if (!cols.length) throw new Error('Missing destination table: ' + table);
      const names = cols.map(quote).join(',');
      await source.query('declare import_rows cursor for select ' + names + ' from public.' + quote(table));
      while (true) {
        const batch = await source.query('fetch 500 from import_rows');
        if (!batch.rowCount) break;
        for (const row of batch.rows) {
          const values = cols.map(c => table === 'game_rooms' && c === 'next_room_id' ? null : row[c]);
          const placeholders = cols.map((_,i) => '$' + (i+1)).join(',');
          const update = primary ? ' on conflict (' + quote(primary) + ') do update set ' +
            cols.filter(c => c !== primary).map(c => quote(c) + '=excluded.' + quote(c)).join(',') : '';
          await dest.query('insert into public.' + quote(table) + '(' + names + ') values(' + placeholders + ')' + update,values);
        }
      }
      await source.query('close import_rows');
      if (table === 'game_rooms') {
        const links = await source.query('select id,next_room_id from public.game_rooms where next_room_id is not null');
        for (const row of links.rows) await dest.query('update public.game_rooms set next_room_id=$1 where id=$2',[row.next_room_id,row.id]);
      }
    }
    const trusted = await dest.query('select t.user_id,u.email from public.account_trust t join auth.users u on u.id=t.user_id');
    for (const row of trusted.rows)
      await dest.query('update public.account_trust set email_hash=$1 where user_id=$2',[identityKey(row.email),row.user_id]);
    await dest.query('commit');
    console.log('Import committed. Existing sessions were not copied; users must sign in again.');
  }
} catch (error) {
  if (dest) await dest.query('rollback').catch(() => {});
  console.error('Import failed. No account or game rows were committed.',error.code || error.message);
  process.exitCode = 1;
} finally {
  if (dest) dest.release();
  await source.end().catch(() => {});
  await pool().end();
}
