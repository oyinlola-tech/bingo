import { EmailFrame } from './email-frame.js';
import React from 'react';
const h = React.createElement;
const copy = {
  signup: ['Welcome to Bingo Grid Duel', 'Thank you for joining us. Enter this code in Bingo to verify your email and start playing.'],
  recovery: ['Reset your password', 'Enter this code in Bingo to choose a new password. If you did not request a reset, ignore this email.'],
  magiclink: ['Your sign-in code', 'Enter this code to continue signing in.'],
  invite: ['You are invited', 'Enter this code to accept your invitation.'],
  email_change: ['Confirm your email change', 'Use this code to confirm the email change. If you did not request it, ignore this email.'],
  reauthentication: ['Confirm your identity', 'Enter this code to continue your account request.'],
  password_changed_notification: ['Password changed', 'Your password was changed. If this was not you, reset your password immediately.'],
  email_changed_notification: ['Email address changed', 'Your account email changed. Contact support if you did not make this change.'],
  phone_changed_notification: ['Phone number changed', 'Your account phone number changed. Contact support if this was not you.'],
  identity_linked_notification: ['Sign-in method linked', 'A sign-in method was linked to your account. Secure your account if this was not you.'],
  identity_unlinked_notification: ['Sign-in method removed', 'A sign-in method was removed from your account. Secure your account if this was not you.'],
  mfa_factor_enrolled_notification: ['Security factor added', 'A security factor was added to your account. Secure your account if this was not you.'],
  mfa_factor_unenrolled_notification: ['Security factor removed', 'A security factor was removed from your account. Secure your account if this was not you.'],
};
export function authCopy(action) { return Object.hasOwn(copy,action) ? copy[action] : null; }
export function AuthMessage({ action, code, username = '', origin }) {
  const [title, intro] = authCopy(action);
  const body = [
    username ? h('p',{ key:'hello' },'Hi '+username+',') : null,
    h('p',{ key:'intro',style:{ margin:'14px 0',lineHeight:'1.6' } },intro),
    code ? h('p',{ key:'code',style:{ backgroundColor:'#171b30',border:'1px solid #59617e',borderRadius:'12px',
      color:'#ffcc3d',padding:'16px 8px',fontSize:'28px',fontWeight:'bold',letterSpacing:'4px',textAlign:'center' } },code) : null,
    code ? h('p',{ key:'note',style:{ fontSize:'13px',color:'#b8bfd3',lineHeight:'1.5' } },
      'This code is single-use. Never share it with anyone.') : null,
    h('p',{ key:'button' },h('a',{ href:origin,style:{ display:'inline-block',backgroundColor:'#ffcc3d',
      color:'#20243a',padding:'13px 20px',borderRadius:'12px',fontWeight:'bold',textDecoration:'none' } },'Open Bingo'))
  ];
  return h(EmailFrame,{ origin,title,eyebrow:action === 'signup' ? 'EMAIL VERIFICATION' : 'ACCOUNT SECURITY' },body);
}
