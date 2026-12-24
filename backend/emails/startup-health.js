import React from 'react';
const h = React.createElement;

// Keep the health report free of credentials, account data and internal errors.
export function StartupHealthMessage({ checks, startedAt, origin }) {
  const healthy = checks.every(check => check.ok);
  const rows = checks.map(check => h('tr', { key:check.name },
    h('td', { style:{ padding:'10px 0', borderBottom:'1px solid #555d89', color:'#faf5e8' } }, check.name),
    h('td', { align:'right', style:{ padding:'10px 0', borderBottom:'1px solid #555d89',
      color:check.ok ? '#86e6b2' : '#ffb49b', fontWeight:'bold' } }, check.ok ? 'Passed' : 'Needs attention')));
  return h('html', { lang:'en' }, h('body', { style:{ margin:0, backgroundColor:'#141629',
    color:'#faf5e8', fontFamily:'Arial,sans-serif' } },
    h('table', { role:'presentation', width:'100%', cellPadding:0, cellSpacing:0 }, h('tbody', null,
      h('tr', null, h('td', { align:'center', style:{ padding:'24px 12px' } },
        h('table', { role:'presentation', width:'100%', cellPadding:24, cellSpacing:0,
          style:{ maxWidth:'540px', backgroundColor:'#292e50', border:'2px solid #555d89', borderRadius:'18px' } },
          h('tbody', null, h('tr', null, h('td', null,
            h('img', { src:origin + '/brand-star.png', alt:'Bingo star', width:48, height:48 }),
            h('div', { style:{ color:'#ffcc3d', fontWeight:'bold', letterSpacing:'4px', fontSize:'24px' } }, 'B I N G O'),
            h('h1', { style:{ color:'#ffcc3d', fontSize:'26px' } }, 'Server startup report'),
            h('p', null, healthy ? 'Bingo startup checks passed.' : 'Some startup checks need attention.'),
            h('p', { style:{ color:'#c4c8e5', fontSize:'13px' } }, startedAt + ' UTC'),
            h('table', { width:'100%', cellPadding:0, cellSpacing:0 }, h('tbody', null, ...rows)),
            h('p', { style:{ marginTop:'24px' } }, h('a', { href:origin,
              style:{ display:'inline-block', backgroundColor:'#ffcc3d', color:'#24263f', borderRadius:'14px',
                padding:'14px 22px', fontWeight:'bold', textDecoration:'none' } }, 'Open Bingo')),
            h('p', { style:{ borderTop:'1px solid #555d89', paddingTop:'16px', color:'#c4c8e5', fontSize:'12px' } },
              'Bingo Grid Duel · Automated server health notification')
          )))
        )
      ))
    ))
  ));
}
