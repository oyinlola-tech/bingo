import React from 'react';
const h = React.createElement;
const gold = '#ffcc3d';
const muted = '#b8bfd3';

// Table-based layout keeps the brand readable in Outlook as well as web mail.
export function EmailFrame({ origin, title, eyebrow, children }) {
  const row = (key, style, ...content) => h('tr',{ key },h('td',{ style },...content));
  const header = row('header',{ padding:'18px 24px',backgroundColor:'#11131d',borderBottom:'1px solid #333747' },
    h('table',{ role:'presentation',width:'100%',cellPadding:0,cellSpacing:0 },h('tbody',null,h('tr',null,
      h('td',{ width:40 },h('img',{ src:origin+'/brand-star.png',width:32,height:32,alt:'Bingo',style:{ display:'block',border:0 } })),
      h('td',{ style:{ fontSize:'15px',fontWeight:'bold',letterSpacing:'2px',color:'#fff7e4' } },'BINGO GRID DUEL'),
      h('td',{ align:'right',style:{ color:muted,fontSize:'11px' } },'ACCOUNT')
    )))
  );
  const hero = row('hero',{ backgroundColor:'#1b1e2d',padding:'28px 24px 20px' },
    h('table',{ role:'presentation',width:'100%',cellPadding:0,cellSpacing:0 },h('tbody',null,h('tr',null,
      h('td',{ style:{ verticalAlign:'middle' } },
        h('p',{ style:{ margin:'0 0 10px',fontSize:'11px',fontWeight:'bold',letterSpacing:'2px',color:gold } },eyebrow),
        h('h1',{ style:{ margin:0,fontSize:'28px',lineHeight:'1.2',color:'#fff7e4',fontWeight:'bold' } },title)),
      h('td',{ width:64,align:'right',style:{ verticalAlign:'middle' } },
        h('img',{ src:origin+'/brand-star.png',width:56,height:56,alt:'',style:{ display:'block',border:0 } }))
    )))
  );
  const footer = row('footer',{ padding:'20px 24px',backgroundColor:'#11131d',borderTop:'1px solid #333747' },
    h('p',{ style:{ margin:'0 0 8px',fontSize:'19px',fontWeight:'bold',letterSpacing:'3px',color:gold } },'BINGO'),
    h('p',{ style:{ margin:0,fontSize:'12px',lineHeight:'1.6',color:muted } },
      'Thank you for playing Bingo Grid Duel. This is an automated account email.'));
  const card = h('table',{ role:'presentation',width:'100%',cellPadding:0,cellSpacing:0,
    style:{ maxWidth:'540px',backgroundColor:'#24283f',border:'1px solid #414960',borderRadius:'16px',overflow:'hidden' } },
    h('tbody',null,header,hero,row('body',{ padding:'8px 24px 24px',color:'#f5f2e9',fontSize:'16px',lineHeight:'1.6' },children),footer));
  return h('html',{ lang:'en' },h('body',{ style:{ margin:0,backgroundColor:'#141629',fontFamily:'Arial,sans-serif' } },
    h('table',{ role:'presentation',width:'100%',cellPadding:0,cellSpacing:0 },h('tbody',null,
      h('tr',null,h('td',{ align:'center',style:{ padding:'24px 12px' } },card))))));
}
