import { validOrigin } from './security.js';

export function allowedOrigin(origin) {
  return [process.env.APP_URL, ...(process.env.CORS_ALLOWED_ORIGINS || '').split(',')]
    .map(value => value?.trim()).filter(Boolean)
    .some(value => validOrigin(origin, value));
}

export function applyCors(req, res) {
  const origin = req.headers.origin;
  const allowed = !!origin && allowedOrigin(origin);
  res.setHeader('Vary', 'Origin');
  if (allowed) {
    res.setHeader('Access-Control-Allow-Origin', origin);
    res.setHeader('Access-Control-Allow-Credentials', 'true');
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
    res.setHeader('Access-Control-Max-Age', '600');
  }
  if (req.method === 'OPTIONS') {
    res.status(allowed ? 204 : 403);
    res.end();
    return true;
  }
  return false;
}
