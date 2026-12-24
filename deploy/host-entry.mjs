import { existsSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';

// Hosting environment variables take precedence over the optional private file.
const envFile = process.env.BINGO_ENV_FILE || join(homedir(), '.bingo.env');
if (existsSync(envFile)) process.loadEnvFile(envFile);
else if (process.env.BINGO_ENV_FILE) throw new Error('Configured private environment file is missing');

process.env.BINGO_DATABASE_MODE ||= 'postgres';
process.env.APP_URL ||= 'https://bingo.telente.site';
if (process.env.BINGO_DATABASE_MODE !== 'postgres') {
  throw new Error('Production hosting requires PostgreSQL');
}
await import('./server.mjs');
