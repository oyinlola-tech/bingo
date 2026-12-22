import { EventEmitter } from 'node:events';
import { pool } from './postgres.js';

const events = new EventEmitter();
events.setMaxListeners(0);
let waiting = 0;
let connection;
let connecting;
export function closeRoomListener() {
  if (connection) {
    const db = connection;
    connection = null;
    db.release(true);
  }
}
async function listen() {
  if (connection) return true;
  if (connecting) return connecting;
  connecting = (async () => {
    let db;
    try {
      db = await pool().connect();
      db.on('notification', n => { if (n.channel === 'bingo_room') events.emit(n.payload); });
      db.on('error', () => {
        if (connection === db) connection = null;
        db.release(true);
      });
      await db.query('listen bingo_room');
      connection = db;
      return true;
    } catch {
      if (db) db.release(true);
      return false;
    } finally { connecting = null; }
  })();
  return connecting;
}
export async function waitForRoom(id,res) {
  if (waiting >= 1000 || !await listen()) {
    await new Promise(resolve => setTimeout(resolve,2000));
    return;
  }
  waiting++;
  try {
  await new Promise(resolve => {
    const done = () => {
      clearTimeout(timer);
      events.off(id,done);
      res.off('close',done);
      resolve();
    };
    const timer = setTimeout(done,12000);
    events.once(id,done);
    res.once('close',done);
  });
  } finally { waiting--; }
}
