import pg from 'pg';
import { postgresConfig } from './postgres-config.js';
import { prepareClient } from './postgres-legacy.js';

let instance;
const prepared = new WeakSet();
export function pool() {
  if (!instance) {
    const raw = new pg.Pool(postgresConfig());
    raw.on('error', () => console.error('PostgreSQL idle connection failed'));
    async function connect() {
      const client = await raw.connect();
      try {
        if (!prepared.has(client)) {
          const result = await client.query("select current_setting('server_version_num')::int as version");
          await prepareClient(client,result.rows[0].version);
          client.bingoLegacy = result.rows[0].version < 130000;
          prepared.add(client);
        }
        if (client.bingoLegacy) {
          const release = client.release.bind(client);
          client.release = destroy => {
            if (destroy) { release(true); return; }
            client.clearBingoRandom().then(() => release(), () => release(true));
          };
        }
        return client;
      } catch (error) { client.release(true); throw error; }
    }
    instance = {
      connect,
      async query(sql, values) {
        const client = await connect();
        try { return await client.query(sql, values); }
        finally { client.release(); }
      },
      end: () => raw.end(),
    };
  }
  return instance;
}

// Bind identity inside the transaction. Never accept it from a request body.
export async function queryAs(userId, sql, values = []) {
  const db = await pool().connect();
  try {
    await db.query('begin');
    await db.query("select set_config('bingo.user_id',$1,true)",[userId || '']);
    const result = await db.query(sql,values);
    await db.query('commit');
    return result;
  } catch (error) {
    await db.query('rollback');
    throw error;
  } finally { db.release(); }
}

const signatures = {
  limit_request: ['k','max_count','seconds'], lookup_email: ['username_input'],
  log_abuse: ['f','r'], establish_trust: ['u','fingerprint'],
  create_app_session: ['u','h'], check_app_session: ['u','h'],
  revoke_app_session: ['u','h','all_sessions'], issue_recovery: ['u'],
  consume_recovery: ['n','u'], secure_room_action: ['action','payload','actor','network'],
  my_profile: [], set_avatar: ['idx'], leaderboard_page: ['offset_n','limit_n'],
  my_history: ['offset_n'], enqueue_mail: ['k','kind_value','address','name_value'],
  claim_mail: ['target'], finish_mail: ['target','success'], prune_security: [],
};
export async function rpc(name, args = {}, userId = '') {
  if (!Object.hasOwn(signatures,name)) throw new Error('Unknown database operation');
  const values = signatures[name].map(key => args[key] ?? null);
  const placeholders = values.map((_,i) => '$' + (i+1)).join(',');
  const result = await queryAs(userId, 'select public.' + name + '(' + placeholders + ') as value',values);
  return result.rows[0]?.value;
}
