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
  const cell = h('td',{style:{padding:'28px',color:'#f5f2e9',fontFamily:'Arial,sans-serif'}},
    h('img',{src:origin+'/brand-star.png',width:44,height:44,alt:'Bingo star',style:{display:'block'}}),
    h('p',{style:{color:'#ffcc3d',fontWeight:'bold',letterSpacing:'3px',fontSize:'17px'}},'BINGO GRID DUEL'),
    h('h1',{style:{fontSize:'27px',lineHeight:'1.25',color:'#fff5d7'}},title),
    username ? h('p',{style:{fontSize:'16px'}},'Hi '+username+',') : null,
    h('p',{style:{fontSize:'16px',lineHeight:'1.6'}},intro),
    code ? h('p',{style:{backgroundColor:'#171b30',border:'1px solid #59617e',borderRadius:'12px',
      color:'#ffcc3d',padding:'18px',fontSize:'30px',fontWeight:'bold',letterSpacing:'5px',textAlign:'center'}},code) : null,
    code ? h('p',{style:{fontSize:'13px',color:'#c4c8e5'}},'This code is single-use. Never share it with anyone.') : null,
    h('p',null,h('a',{href:origin,style:{display:'inline-block',backgroundColor:'#ffcc3d',color:'#20243a',
      padding:'13px 20px',borderRadius:'12px',fontWeight:'bold',textDecoration:'none'}},'Open Bingo')),
    h('p',{style:{borderTop:'1px solid #59617e',paddingTop:'18px',fontSize:'12px',lineHeight:'1.5',color:'#c4c8e5'}},
      'Thank you for playing Bingo Grid Duel. This is an automated account email.'));
  const card=h('table',{role:'presentation',width:'100%',cellPadding:0,cellSpacing:0,
    style:{maxWidth:'540px',backgroundColor:'#24283f',border:'1px solid #515a76',borderRadius:'16px'}},
    h('tbody',null,h('tr',null,cell)));
  return h('html',{lang:'en'},h('body',{style:{margin:0,backgroundColor:'#141629'}},
    h('table',{role:'presentation',width:'100%',cellPadding:0,cellSpacing:0},
      h('tbody',null,h('tr',null,h('td',{align:'center',style:{padding:'24px 12px'}},card))))));
}
