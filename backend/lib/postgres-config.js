const localHosts = new Set(['localhost', '127.0.0.1', '::1', '[::1]']);

export function postgresConfig(env = process.env) {
  // Meridian mounts the PostgreSQL Unix socket into the application container.
  // Its injected DB_* fields describe that socket without exposing a TCP port.
  if (env.DB_HOST === '/var/run/postgresql') {
    if (['PGHOST', 'PGDATABASE', 'PGUSER'].some(key => env[key]))
      throw new Error('Remove separate PG settings when using the managed database');
    for (const key of ['DB_NAME', 'DB_USER', 'DB_PASSWORD'])
      if (!env[key]) throw new Error(key + ' is required');
    const port = Number(env.DB_PORT || 5432);
    if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error('DB_PORT must be a valid port');
    return {
      host: env.DB_HOST, port, database: env.DB_NAME, user: env.DB_USER,
      password: env.DB_PASSWORD, ssl: false,
      max: 5, connectionTimeoutMillis: 10000, idleTimeoutMillis: 30000,
    };
  }
  // PGPASSWORD and PGPORT may be set by tools even when a URL is used.
  const fields = ['PGHOST', 'PGDATABASE', 'PGUSER'];
  const hasFields = fields.some(key => Boolean(env[key]));
  if (hasFields && env.DATABASE_URL)
    throw new Error('Set either separate PostgreSQL settings or DATABASE_URL, not both');

  let config;
  let host;
  if (env.DATABASE_URL) {
    const url = new URL(env.DATABASE_URL);
    if (!['postgres:', 'postgresql:'].includes(url.protocol))
      throw new Error('DATABASE_URL must be a PostgreSQL URL');
    host = url.hostname;
    config = { connectionString: env.DATABASE_URL };
  } else {
    for (const key of ['PGHOST', 'PGDATABASE', 'PGUSER', 'PGPASSWORD']) {
      if (!env[key]) throw new Error(key + ' is required');
    }
    const port = Number(env.PGPORT || 5432);
    if (!Number.isInteger(port) || port < 1 || port > 65535)
      throw new Error('PGPORT must be a valid port');
    host = env.PGHOST;
    config = { host, port, database: env.PGDATABASE, user: env.PGUSER, password: env.PGPASSWORD };
  }
  return {
    ...config,
    ...(!localHosts.has(host) ? { ssl: { rejectUnauthorized: true } } : {}),
    max: 5, connectionTimeoutMillis: 10000, idleTimeoutMillis: 30000,
  };
}

export function databaseEndpoint(config) {
  if (config.connectionString) {
    const url = new URL(config.connectionString);
    return [url.hostname.toLowerCase(), Number(url.port || 5432), decodeURIComponent(url.pathname.slice(1))];
  }
  return [config.host.toLowerCase(), config.port, config.database];
}
