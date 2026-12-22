import React from 'react';
const h = React.createElement;
export function Message({ kind, username = '', url = '', assetBase = '', code = '' }) {
  const copy = {
    verify: ['Verify your email', 'Enter this code in Bingo Grid Duel to verify your email address.', 'Open Bingo'],
    reset: ['Reset your password', 'Enter this code in Bingo Grid Duel to choose a new password. If you did not request it, ignore this email.', 'Open Bingo'],
    welcome: ['Welcome to Bingo Grid Duel', 'Your account is ready. Invite a friend and complete five lines to spell BINGO!', 'Start playing'],
    security: ['Password changed', 'Your account password was changed. If this was not you, reset your password immediately.', 'Open Bingo'],
  }[kind];
  const otp = kind === 'verify' || kind === 'reset';
  const content = [
    assetBase ? h('img', { key: 'logo', src: assetBase.replace(/\/$/, '') + '/brand-star.png', alt: 'Bingo star', width: 48, height: 48, style: { display: 'block' } }) : null,
    h('div', { key: 'brand', style: { fontWeight: 'bold', letterSpacing: '4px', color: '#ffcc3d', fontSize: '24px' } }, 'B I N G O'),
    h('h1', { key: 'title', style: { color: '#ffcc3d', fontSize: '28px' } }, copy[0]),
    username ? h('p', { key: 'hello' }, 'Hi ' + username + ',') : null,
    h('p', { key: 'copy', style: { lineHeight: '1.6', color: '#faf5e8' } }, copy[1]),
    otp ? h('p', { key: 'code', style: { backgroundColor: '#1c2036', borderRadius: '12px', padding: '18px', color: '#ffcc3d', fontSize: '30px', fontWeight: 'bold', letterSpacing: '5px', textAlign: 'center' } }, code) : null,
    otp ? h('p', { key: 'expiry', style: { fontSize: '13px', color: '#c4c8e5' } }, 'This single-use code expires after 60 minutes.') : null,
    h('p', { key: 'button' }, h('a', { href: url, style: { display: 'inline-block', backgroundColor: '#ffcc3d', color: '#24263f', borderRadius: '14px', padding: '14px 22px', fontWeight: 'bold', textDecoration: 'none' } }, copy[2])),
    h('p', { key: 'footer', style: { borderTop: '1px solid #555d89', paddingTop: '16px', color: '#c4c8e5', fontSize: '12px' } }, 'Bingo Grid Duel · Account notifications')
  ];
  const card = h('table', { role: 'presentation', width: '100%', style: { maxWidth: '540px', backgroundColor: '#292e50', border: '2px solid #555d89', borderRadius: '18px' }, cellPadding: 24 }, h('tbody', null, h('tr', null, h('td', null, ...content))));
  return h('html', { lang: 'en' }, h('body', { style: { margin: 0, backgroundColor: '#141629', color: '#faf5e8', fontFamily: 'Arial,sans-serif' } },
    h('table', { role: 'presentation', width: '100%', cellPadding: 0, cellSpacing: 0 }, h('tbody', null, h('tr', null, h('td', { align: 'center', style: { padding: '24px 12px' } }, card))))));
}
