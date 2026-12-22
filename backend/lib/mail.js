import { sendTransactional } from './transport.js';
import React from 'react';
import { render } from '@react-email/render';
import { Message } from '../emails/message.js';
import { admin } from './supabase.js';
export async function sendMessage(kind, email, username, url, id) {
  if (!process.env.EMAIL_FROM) throw new Error('Email delivery is not configured');
  const html = await render(React.createElement(Message, { kind, username, url, assetBase: process.env.APP_URL }));
  await sendTransactional({
    from: process.env.EMAIL_FROM, to: email,
    subject: kind === 'welcome' ? 'Welcome to Bingo Grid Duel' : 'Your Bingo Grid Duel password changed', html,
  }, id);
}

export async function deliverMail(target = null) {
  const db = admin();
  const { data, error } = await db.rpc('claim_mail',{ target });
  if (error) throw new Error('Could not claim mail');
  for (const item of data) {
    let success = false;
    try {
      await sendMessage(item.kind,item.email,item.username,process.env.APP_URL,item.id);
      success = true;
    } catch { console.error('Mail delivery failed',item.id); }
    const result = await db.rpc('finish_mail',{ target: item.id, success });
    if (result.error) console.error('Could not update mail status',item.id);
  }
}
export async function queueMail(key, kind, email, username = '') {
  const { data, error } = await admin().rpc('enqueue_mail',{ k:key, kind_value:kind, address:email, name_value:username });
  if (error) throw new Error('Could not queue mail');
  await deliverMail(data);
}
