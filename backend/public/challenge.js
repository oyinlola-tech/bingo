// A browser-only security challenge. All game and account screens remain in Godot.
window.bingoChallenge = function(siteKey, complete) {
  if (document.getElementById('bingo-security-check')) { complete(''); return; }
  const overlay = document.createElement('div');
  overlay.id = 'bingo-security-check';
  overlay.setAttribute('role','dialog');
  overlay.setAttribute('aria-modal','true');
  overlay.setAttribute('aria-label','Security check');
  overlay.style.cssText = 'position:fixed;inset:0;z-index:9999;display:grid;place-items:center;background:#101322cc;padding:12px';
  const card = document.createElement('div');
  card.style.cssText = 'background:#24283f;color:#faf5e8;border:2px solid #59617f;border-radius:16px;padding:20px;max-width:100%;font:16px system-ui';
  const title = document.createElement('p');
  title.textContent = 'Security check';
  const widget = document.createElement('div');
  const cancel = document.createElement('button');
  cancel.textContent = 'Cancel';
  cancel.style.cssText = 'margin-top:16px;padding:10px 16px;border:1px solid #747d9d;border-radius:8px;background:#303650;color:#fff;cursor:pointer';
  card.append(title,widget,cancel); overlay.append(card); document.body.append(overlay);
  let widgetId, done = false;
  const finish = token => {
    if (done) return;
    done = true;
    clearTimeout(timer);
    if (widgetId !== undefined && window.turnstile) window.turnstile.remove(widgetId);
    overlay.remove();
    complete(token || '');
  };
  const timer = setTimeout(() => finish(''),120000);
  cancel.onclick = () => finish('');
  const render = () => {
    if (done) return;
    try {
      widgetId = window.turnstile.render(widget,{ sitekey:siteKey, theme:'dark',
        callback:token => finish(token), 'error-callback':() => finish(''),
        'expired-callback':() => finish('') });
    } catch { finish(''); }
  };
  if (window.turnstile) { render(); return; }
  const script = document.createElement('script');
  script.src = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';
  script.onload = render;
  script.onerror = () => finish('');
  document.head.append(script);
};
