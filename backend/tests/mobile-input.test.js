import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const source = readFileSync(new URL('../public/mobile-input.js', import.meta.url), 'utf8');
function browser(touch) {
  const elements = [];
  const canvas = { style:{}, getBoundingClientRect:() => ({ left:10, top:20, width:400, height:800 }) };
  const document = {
    activeElement:null, body:{ append:el => elements.push(el) },
    getElementById:() => canvas,
    createElement:() => ({
      style:{}, listeners:{}, setAttribute(k,v) { this[k] = v; },
      addEventListener(k,v) { this.listeners[k] = v; },
      remove() { elements.splice(elements.indexOf(this),1); }
    })
  };
  const window = {};
  vm.runInNewContext(source, { window, document, navigator:{ maxTouchPoints:touch ? 1 : 0 },
    matchMedia:() => ({ matches:touch }), setTimeout });
  return { bridge:window.bingoInputs, elements, canvas };
}
test('touch inputs relay edits and follow the Godot canvas', () => {
  const { bridge, elements } = browser(true);
  let value;
  bridge.create('otp','Code',false,'one-time-code',v => { value = v; });
  const input = elements[0];
  input.value = '12345678';
  input.listeners.input();
  assert.equal(value,'12345678');
  assert.equal(input.inputMode,'numeric');
  bridge.place('otp',20,40,100,50,400,800,value,true);
  assert.equal(input.style.left,'30px');
  assert.equal(input.style.top,'60px');
  bridge.clear();
  assert.equal(elements.length,0);
});
test('non-touch browsers retain Godot input', () => {
  const { bridge, elements } = browser(false);
  bridge.create('password','Password',true,'current-password',() => {});
  assert.equal(elements.length,0);
});
