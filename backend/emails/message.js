import React from 'react';
import { EmailFrame } from './email-frame.js';
const h = React.createElement;
export function Message({ kind, username = '', url = '', assetBase = '', code = '' }) {
  const copy = {
    verify:['Verify your email','Enter this code in Bingo Grid Duel to verify your email address.'],
    reset:['Reset your password','Enter this code in Bingo Grid Duel to choose a new password. If you did not request it, ignore this email.'],
    welcome:['Welcome to Bingo Grid Duel','Your account is ready. Invite a friend and complete five lines to spell BINGO!'],
    security:['Password changed','Your password was changed. If this was not you, reset your password immediately.']
  }[kind];
  const origin = (assetBase || url).replace(/\/$/,'');
  return h(EmailFrame,{ origin,title:copy[0],eyebrow:kind === 'welcome' ? 'WELCOME' : 'ACCOUNT SECURITY' },
    username ? h('p',null,'Hi '+username+',') : null,
    h('p',null,copy[1]),
    code ? h('p',{ style:{ backgroundColor:'#171b30',color:'#ffcc3d',padding:'16px',fontSize:'28px',
      fontWeight:'bold',letterSpacing:'4px',textAlign:'center' } },code) : null,
    h('p',null,h('a',{ href:url,style:{ display:'inline-block',backgroundColor:'#ffcc3d',color:'#20243a',
      padding:'13px 20px',borderRadius:'12px',fontWeight:'bold',textDecoration:'none' } },'Open Bingo')));
}
