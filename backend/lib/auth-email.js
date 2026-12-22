import { z } from 'zod';
import { authCopy } from '../emails/auth-message.js';

const address = z.email().max(254);
const code = z.string().regex(/^\d{6,10}$/);
const codeActions = new Set(['signup','recovery','magiclink','invite','email_change','reauthentication']);

// Only signed Supabase events reach this function. Never use a supplied URL as a destination.
export function authDeliveries(payload) {
  const user = payload?.user;
  const data = payload?.email_data;
  const action = data?.email_action_type;
  if (!user || !data || !authCopy(action)) throw new Error('Unsupported email event');
  const username = typeof user.user_metadata?.username === 'string'
    ? user.user_metadata.username.slice(0,32) : '';
  const make = (to, otp) => {
    if (!address.safeParse(to).success || (codeActions.has(action) && !code.safeParse(otp).success))
      throw new Error('Invalid email event');
    return { to, code:codeActions.has(action) ? otp : '', action, username };
  };
  if (action === 'email_change') {
    // Secure email change sends a separate code to each address.
    if (data.token_new && data.token)
      return [make(user.email,data.token),make(user.new_email,data.token_new)];
    return [make(user.new_email,data.token_new || data.token)];
  }
  return [make(user.email,data.token)];
}
