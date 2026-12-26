import React from 'react';
import { EmailFrame } from './email-frame.js';
const h = React.createElement;
export function StartupHealthMessage({ checks, startedAt, origin }) {
  const healthy = checks.every(check => check.ok);
  return h(EmailFrame,{ origin,title:'Server startup report',eyebrow:'SYSTEM HEALTH' },
    h('p',null,healthy ? 'Bingo startup checks passed.' : 'Some startup checks need attention.'),
    h('p',{ style:{ color:'#b8bfd3',fontSize:'13px' } },startedAt+' UTC'),
    h('table',{ role:'presentation',width:'100%',cellPadding:0,cellSpacing:0 },h('tbody',null,
      ...checks.map(check => h('tr',{ key:check.name },
        h('td',{ style:{ padding:'10px 0',borderBottom:'1px solid #555d89' } },check.name),
        h('td',{ align:'right',style:{ padding:'10px 0',borderBottom:'1px solid #555d89',
          color:check.ok ? '#86e6b2' : '#ffb49b',fontWeight:'bold' } },check.ok ? 'Passed' : 'Needs attention'))))),
    h('p',null,h('a',{ href:origin,style:{ display:'inline-block',backgroundColor:'#ffcc3d',color:'#20243a',
      padding:'13px 20px',borderRadius:'12px',fontWeight:'bold',textDecoration:'none' } },'Open Bingo')));
}
