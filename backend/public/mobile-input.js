// Native inputs provide a trusted tap target for mobile browser keyboards.
// Godot owns the form layout and receives every edit through JavaScriptBridge.
window.bingoInputs = (() => {
  const inputs = new Map();
  const enabled = () => navigator.maxTouchPoints > 0 ||
    /Android|iPhone|iPad|iPod/i.test(navigator.userAgent);
  let shift = 0;
  function keepFocusedVisible() {
    const canvas = document.getElementById('canvas');
    const active = document.activeElement;
    if (!canvas) return;
    const vv = window.visualViewport;
    let next = 0;
    if (vv && [...inputs.values()].includes(active)) {
      const bottom = active.getBoundingClientRect().bottom + shift;
      next = Math.max(0, bottom + 12 - (vv.offsetTop + vv.height));
    }
    if (Math.abs(next - shift) < 1) return;
    shift = next;
    canvas.style.transform = shift ? 'translateY(-' + shift + 'px)' : '';
    // Position inputs immediately while the canvas catches up on the next frame.
    for (const input of inputs.values()) input.style.transform = 'translateY(-' + shift + 'px)';
  }
  window.addEventListener?.('resize', keepFocusedVisible);
  window.visualViewport?.addEventListener('resize', keepFocusedVisible);
  window.visualViewport?.addEventListener('scroll', keepFocusedVisible);
  function clear() {
    for (const input of inputs.values()) input.remove();
    inputs.clear();
    keepFocusedVisible();
  }
  function create(key, hint, secret, autocomplete, changed, maxLength = 0) {
    if (!enabled()) return;
    const input = document.createElement('input');
    input.type = secret ? 'password' : key === 'email' ? 'email' : 'text';
    input.placeholder = hint;
    input.setAttribute('aria-label', hint);
    input.autocomplete = autocomplete;
    if (maxLength > 0) input.maxLength = maxLength;
    input.spellcheck = false;
    input.autocapitalize = 'none';
    if (key === 'otp') {
      input.inputMode = 'numeric';
      input.autocomplete = 'one-time-code';
    }
    input.style.cssText = 'position:fixed;z-index:20;box-sizing:border-box;display:none;' +
      'background:#1a1c33;color:#f7f7ff;border:2px solid #515979;border-radius:12px;' +
      'padding:0 12px;font:16px system-ui;touch-action:manipulation;outline:none;';
    input.addEventListener('focus', () => { input.style.borderColor = '#ffcc3d'; });
    input.addEventListener('blur', () => {
      input.style.borderColor = '#515979';
      setTimeout(keepFocusedVisible, 0);
    });
    input.addEventListener('input', () => changed(input.value));
    input.addEventListener('keydown', event => {
      if (event.key !== 'Enter') return;
      event.preventDefault();
      const list = [...inputs.values()];
      const next = list[list.indexOf(input) + 1];
      if (next) next.focus();
      else input.blur();
    });
    document.body.append(input);
    inputs.set(key, input);
  }
  function place(key, x, y, w, h, viewportW, viewportH, value, visible, left = 0, top = 0, right = 0, bottom = 0) {
    const input = inputs.get(key);
    const canvas = document.getElementById('canvas');
    if (!input || !canvas || !visible || !viewportW || !viewportH) {
      if (input) input.style.display = 'none';
      return;
    }
    const r = canvas.getBoundingClientRect();
    input.style.transform = '';
    input.style.left = (r.left + x * r.width / viewportW) + 'px';
    input.style.top = (r.top + y * r.height / viewportH) + 'px';
    input.style.width = (w * r.width / viewportW) + 'px';
    input.style.height = (h * r.height / viewportH) + 'px';
    const percent = n => Math.max(0, Math.min(1, n)) * 100 + '%';
    input.style.clipPath = 'inset(' + [top, right, bottom, left].map(percent).join(' ') + ')';
    input.style.display = 'block';
    if (document.activeElement !== input && input.value !== value) input.value = value;
  }
  return { enabled, clear, create, place };
})();
