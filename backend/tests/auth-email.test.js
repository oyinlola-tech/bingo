import test from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { Webhook } from 'standardwebhooks';
import { authDeliveries } from '../lib/auth-email.js';

test('signup and recovery use codes without exposing token hashes', () => {
  for (const action of ['signup','recovery']) {
    const deliveries=authDeliveries({user:{email:'player@example.com',user_metadata:{username:'Player'}},
      email_data:{email_action_type:action,token:'123456',token_hash:'private'}});
    assert.deepEqual(deliveries,[{to:'player@example.com',code:'123456',action,username:'Player'}]);
  }
});
test('reject malformed or unknown email events', () => {
  assert.throws(()=>authDeliveries({user:{email:'x'},email_data:{email_action_type:'signup',token:'123456'}}));
  assert.throws(()=>authDeliveries({user:{email:'a@example.com'},email_data:{email_action_type:'signup',token:'bad'}}));
  assert.throws(()=>authDeliveries({user:{email:'a@example.com'},email_data:{email_action_type:'unknown'}}));
});
test('secure email changes send distinct codes to both addresses', () => {
  const list=authDeliveries({user:{email:'old@example.com',new_email:'new@example.com'},
    email_data:{email_action_type:'email_change',token:'123456',token_new:'654321'}});
  assert.equal(list[0].to,'old@example.com'); assert.equal(list[1].to,'new@example.com');
  assert.equal(list[1].code,'654321');
});
test('hook signatures authenticate the exact raw payload', () => {
  const hook=new Webhook(randomBytes(32).toString('base64'));
  const raw='{"test":true}', now=new Date(), id='msg_test';
  const headers={'webhook-id':id,'webhook-timestamp':String(Math.floor(now.getTime()/1000)),
    'webhook-signature':hook.sign(id,now,raw)};
  assert.deepEqual(hook.verify(raw,headers),{test:true});
  assert.throws(()=>hook.verify(raw+' ',headers));
});
