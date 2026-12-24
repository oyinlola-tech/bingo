import { mkdir, open, stat, unlink } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import React from 'react';
import { render } from '@react-email/render';
import { StartupHealthMessage } from '../emails/startup-health.js';
import { checkRegistration } from './registration-check.js';
import { checkSmtp } from './smtp-check.js';
import { sendTransactional } from './transport.js';
import { diagnostic, diagnosticCode } from './diagnostics.js';

// Passenger can start multiple workers. Share a cooldown across them.
export async function claimHealthNotice(directory, now = Date.now()) {
  await mkdir(directory, { recursive:true, mode:0o700 });
  const marker = join(directory, 'startup-health-notice');
  for (let attempt = 0; attempt < 2; attempt++) {
    try {
      const file = await open(marker, 'wx', 0o600);
      await file.close();
      return async () => { await unlink(marker).catch(() => {}); };
    } catch (error) {
      if (error.code !== 'EEXIST') throw error;
      try {
        if (now - (await stat(marker)).mtimeMs < 60 * 60 * 1000) return null;
        await unlink(marker);
      } catch (race) { if (race.code !== 'ENOENT') throw race; }
    }
  }
  return null;
}

export async function startupHealth(publicRoot) {
  const [registration, smtp, assets] = await Promise.all([
    checkRegistration().catch(() => false), checkSmtp().catch(() => false),
    Promise.all(['index.html','index.js','index.pck','index.wasm'].map(async file => {
      try { return (await stat(new URL(file, publicRoot))).size > 0; } catch { return false; }
    })).then(results => results.every(Boolean))
  ]);
  const checks = [
    { name:'Database and registration', ok:registration },
    { name:'SMTP connection', ok:smtp },
    { name:'Godot web assets', ok:assets }
  ];
  const recipient = process.env.HEALTH_EMAIL_TO;
  if (!recipient || !process.env.BINGO_LOG_FILE || !process.env.EMAIL_FROM) return;
  const release = await claimHealthNotice(dirname(process.env.BINGO_LOG_FILE));
  if (!release) return;
  try {
    const origin = new URL(process.env.APP_URL).origin;
    const startedAt = new Date().toISOString().slice(0,19).replace('T',' ');
    const html = await render(React.createElement(StartupHealthMessage,{ checks, startedAt, origin }));
    await sendTransactional({ from:process.env.EMAIL_FROM, to:recipient,
      subject:checks.every(c => c.ok) ? 'Bingo server startup — healthy' : 'Bingo server startup — needs attention', html });
    diagnostic('startup_health_mail_submitted');
  } catch (error) {
    await release();
    diagnostic('startup_health_mail_failed',{ code:diagnosticCode(error) });
  }
}
