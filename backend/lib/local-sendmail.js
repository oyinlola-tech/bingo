import { access } from 'node:fs/promises';
import { constants } from 'node:fs';
import { execFile } from 'node:child_process';
import nodemailer from 'nodemailer';
import { diagnostic } from './diagnostics.js';

export async function localMailAvailable() {
  const from = String(process.env.EMAIL_FROM || '').match(/<?([A-Za-z0-9._+-]+@telente\.site)>?$/i)?.[1];
  if (process.env.SMTP_HOST?.toLowerCase() !== 'mail.telente.site' ||
      !from || from.toLowerCase() !== process.env.SMTP_USER?.toLowerCase()) return false;
  try { await access('/usr/sbin/sendmail',constants.X_OK); return true; } catch { return false; }
}
export async function sendLocalMail(message) {
  if (!await localMailAvailable()) throw Object.assign(new Error('Local mail unavailable'),{ code:'MAIL_LOCAL_UNAVAILABLE' });
  const sender = process.env.SMTP_USER;
  const renderer = nodemailer.createTransport({ streamTransport:true,buffer:true,newline:'unix' });
  const { message:body } = await renderer.sendMail(message);
  await new Promise((resolve,reject) => {
    const child = execFile('/usr/sbin/sendmail',['-i','-t','-f',sender],{ timeout:8000,maxBuffer:65536 },error => {
      if (error) reject(Object.assign(new Error('Local mail submission failed'),{ code:'MAIL_LOCAL_FAILED' }));
      else resolve();
    });
    child.stdin.on('error',() => {});
    child.stdin.end(body);
  });
  diagnostic('local_mail_submitted');
}
