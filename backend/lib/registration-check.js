import { turnstileEnabled } from './turnstile.js';
import { randomBytes } from 'node:crypto';
import React from 'react';
import { render } from '@react-email/render';
import { AuthMessage } from '../emails/auth-message.js';
import { pool } from './postgres.js';
import { abuseKey } from './abuse.js';
import { diagnostic, diagnosticCode } from './diagnostics.js';

// Exercise the same inserts and template as registration, then always roll back.
export async function checkRegistration() {
  let stage = 'configuration';
  let db;
  try {
    abuseKey('registration-check');
    if (!process.env.EMAIL_FROM || (turnstileEnabled() && (!process.env.TURNSTILE_SECRET_KEY || !process.env.TURNSTILE_SITE_KEY)) || !process.env.APP_URL)
      throw Object.assign(new Error('Missing configuration'),{ code:'AUTH_CONFIG' });
    stage = 'account_insert';
    db = await pool().connect();
    await db.query('begin');
    const suffix = randomBytes(8).toString('hex');
    const result = await db.query(
      'insert into auth.users(email,encrypted_password,raw_user_meta_data) values($1,$2,$3) returning id',
      ['check-' + suffix + '@example.invalid','diagnostic-only',{ username:'t' + suffix.slice(0,15) }]);
    stage = 'code_store';
    await db.query(
      "insert into auth.email_codes(user_id,purpose,code_hash,expires_at) values($1,'signup',$2,now()+interval '10 minutes')",
      [result.rows[0].id,abuseKey('registration-check-code')]);
    stage = 'email_render';
    await render(React.createElement(AuthMessage,{
      action:'signup',code:'00000000',username:'Diagnostic',origin:process.env.APP_URL
    }));
    diagnostic('registration_check_ok');
    return true;
  } catch (error) {
    diagnostic('registration_check_failed',{ stage,code:diagnosticCode(error) });
    return false;
  } finally {
    if (db) {
      try { await db.query('rollback'); } catch { db.release(true); return; }
      db.release();
    }
  }
}
