import { pool } from './postgres.js';
import { sendMessage } from './mail.js';

export async function deliverLocalMail(target = null) {
  const { rows } = await pool().query('select * from public.claim_mail($1)',[target]);
  for (const item of rows) {
    let success = false;
    try {
      await sendMessage(item.kind,item.email,item.username,process.env.APP_URL,item.id);
      success = true;
    } catch { console.error('Mail delivery failed',item.id); }
    await pool().query('select public.finish_mail($1,$2)',[item.id,success]);
  }
}
