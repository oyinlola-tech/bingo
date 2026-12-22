import { createClient } from '@supabase/supabase-js';
export const client = (key = process.env.SUPABASE_PUBLISHABLE_KEY, token) =>
  createClient(process.env.SUPABASE_URL, key, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
    ...(token ? { global: { headers: { Authorization: 'Bearer ' + token } } } : {}),
  });
export const admin = () => client(process.env.SUPABASE_SERVICE_ROLE_KEY);
