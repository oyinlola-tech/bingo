# Bingo Grid Duel — Multiplayer & Leaderboard Server

A lightweight, authoritative Node.js WebSocket server for **Bingo Grid Duel**. It handles:

- **Room Management**: 4-character room codes (`AB12`), Create / Join / Leave / Rematch.
- **Authoritative Match Logic**: Validates 5×5 boards (1–25), enforces turn order, tracks called numbers, detects all 12 BINGO lines (5 rows, 5 columns, 2 diagonals), runs optional server-side turn timers, and determines winners.
- **Persistent Leaderboard**: Stores player wins, games played, current win streak, and best win streak in `leaderboard.json`.

---

## Quick Start (Local)

Requires **Node.js 18+**.

```bash
cd server
npm install
npm start
```

The server listens on port `8080` by default (`ws://localhost:8080`).

### Testing on Two Phones (Same Wi-Fi)

1. Run `npm start` on your computer.
2. Find your computer's local LAN IP address (e.g., `192.168.1.42`).
3. On both phones, open the game, go to **Online Duel → Server Settings**, and enter:
   ```
   ws://192.168.1.42:8080
   ```
   *(Note: If the game is loaded over `https://`, browsers require a `wss://` server — see Hosting below.)*

---

## Hosting Online (Render, Railway, Fly.io, or VPS)

1. Upload or deploy the `server/` directory to any Node.js host that supports WebSockets (such as **Render**, **Railway**, **Fly.io**, or a VPS with Nginx/Caddy).
2. Set the start command to `npm start`. The server automatically reads `process.env.PORT` (default `8080`).
3. Your host will give you a secure WebSocket URL like:
   ```
   wss://your-bingo-server.onrender.com
   ```
4. If you host the Godot Web export and this WebSocket server on the **same domain**, the game automatically detects `wss://<your-host>`! Otherwise, players can enter your `wss://` URL in **Online Duel → Server Settings**.

### HTTP Endpoints

- `GET /health` — Returns `{ "status": "ok", "active_rooms": <count> }`
- `GET /leaderboard` — Returns `{ "entries": [...] }`

---

## WebSocket Message Protocol (JSON)

**Client → Server**
- `create_room`: `{ type, name, avatar_idx, turn_timer_seconds }`
- `join_room`: `{ type, code, name, avatar_idx }`
- `submit_board`: `{ type, board: [1..25] }`
- `call_number`: `{ type, number }`
- `request_rematch`: `{ type }`
- `leave_room`: `{ type }`
- `get_leaderboard`: `{ type }`
- `ping`: `{ type }`

**Server → Client**
- `room_created`, `room_state`, `player_ready`, `match_start`, `number_called`, `match_over`, `rematch_status`, `rematch_start`, `opponent_disconnected`, `leaderboard_data`, `error`, `pong`.
