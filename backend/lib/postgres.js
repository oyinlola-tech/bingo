import pg from 'pg';
import { postgresConfig } from './postgres-config.js';

let instance;
export function pool() {
  if (!instance) {
    instance = new pg.Pool(postgresConfig());
    instance.on('error', () => console.error('PostgreSQL idle connection failed'));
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
