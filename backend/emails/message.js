import React from 'react';
const h = React.createElement;
export function Message({ kind, username = '', url = '', assetBase = '' }) {
  const copy = {
    verify: ['Verify your email', 'Confirm your email address to join the duel.', 'Verify email'],
    reset: ['Reset your password', 'Use this single-use link to choose a new password. If you did not request it, ignore this email.', 'Reset password'],
    welcome: ['Welcome to Bingo Grid Duel', 'Your account is ready. Invite a friend and complete five lines to spell BINGO!', 'Start playing'],
    security: ['Password changed', 'Your account password was changed. If this was not you, reset your password immediately.', 'Open Bingo'],
  }[kind];
  const content = [
    assetBase ? h('img', { key: 'logo', src: assetBase.replace(/\/$/, '') + '/brand-star.png', alt: 'Bingo star', width: 48, height: 48, style: { display: 'block' } }) : null,
    h('div', { key: 'brand', style: { fontWeight: 'bold', letterSpacing: '4px', color: '#ffcc3d', fontSize: '24px' } }, 'B I N G O'),
    h('h1', { key: 'title', style: { color: '#ffcc3d', fontSize: '28px' } }, copy[0]),
    username ? h('p', { key: 'hello' }, 'Hi ' + username + ',') : null,
    h('p', { key: 'copy', style: { lineHeight: '1.6', color: '#faf5e8' } }, copy[1]),
    h('p', { key: 'button' }, h('a', { href: url, style: { display: 'inline-block', backgroundColor: '#ffcc3d', color: '#24263f', borderRadius: '14px', padding: '14px 22px', fontWeight: 'bold', textDecoration: 'none' } }, copy[2])),
    kind === 'verify' || kind === 'reset' ? h('p', { key: 'url', style: { fontSize: '13px', overflowWrap: 'anywhere' } }, 'This link expires after 60 minutes. ', h('a', { href: url, style: { color: '#55d0e0' } }, url)) : null,
    h('p', { key: 'footer', style: { borderTop: '1px solid #555d89', paddingTop: '16px', color: '#c4c8e5', fontSize: '12px' } }, 'Bingo Grid Duel · Account notifications')
  ];
  const card = h('table', { role: 'presentation', width: '100%', style: { maxWidth: '540px', backgroundColor: '#292e50', border: '2px solid #555d89', borderRadius: '18px' }, cellPadding: 24 }, h('tbody', null, h('tr', null, h('td', null, ...content))));
  return h('html', { lang: 'en' }, h('body', { style: { margin: 0, backgroundColor: '#141629', color: '#faf5e8', fontFamily: 'Arial,sans-serif' } },
    h('table', { role: 'presentation', width: '100%', cellPadding: 0, cellSpacing: 0 }, h('tbody', null, h('tr', null, h('td', { align: 'center', style: { padding: '24px 12px' } }, card))))));
}
