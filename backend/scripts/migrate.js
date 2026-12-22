import { migrate } from '../migrate.js';
import { pool } from '../lib/postgres.js';
if (process.env.BINGO_ENV_FILE) process.loadEnvFile(process.env.BINGO_ENV_FILE);
try { await migrate(); } finally { await pool().end(); }
