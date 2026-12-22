const http = require('http');
const fs = require('fs');
const path = require('path');
const { WebSocketServer, WebSocket } = require('ws');

const PORT = parseInt(process.env.PORT || '8080', 10);
const LEADERBOARD_FILE = path.join(__dirname, 'leaderboard.json');

// All 12 possible winning lines on a 5x5 grid (indices 0..24)
const WINNING_LINES = [
  // 5 Horizontal rows
  [0, 1, 2, 3, 4],
  [5, 6, 7, 8, 9],
  [10, 11, 12, 13, 14],
  [15, 16, 17, 18, 19],
  [20, 21, 22, 23, 24],
  // 5 Vertical columns
  [0, 5, 10, 15, 20],
  [1, 6, 11, 16, 21],
  [2, 7, 12, 17, 22],
  [3, 8, 13, 18, 23],
  [4, 9, 14, 19, 24],
  // 2 Diagonals
  [0, 6, 12, 18, 24],
  [4, 8, 12, 16, 20],
];

const ALLOWED_TIMERS = new Set([0, 10, 15, 20, 30]);
const ROOM_CHARS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

// Active rooms: Map<code, Room>
const rooms = new Map();

// Leaderboard: Map<normalizedName, Entry>
let leaderboard = loadLeaderboard();

function loadLeaderboard() {
  try {
    if (fs.existsSync(LEADERBOARD_FILE)) {
      const raw = fs.readFileSync(LEADERBOARD_FILE, 'utf8');
      const parsed = JSON.parse(raw);
      if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
        return parsed;
      }
    }
  } catch (err) {
    console.error('[Leaderboard] Failed to load leaderboard.json:', err.message);
  }
  return {};
}

function saveLeaderboard() {
  try {
    fs.writeFileSync(LEADERBOARD_FILE, JSON.stringify(leaderboard, null, 2), 'utf8');
  } catch (err) {
    console.error('[Leaderboard] Failed to save leaderboard.json:', err.message);
  }
}

function recordMatchToLeaderboard(room, winnerIdx) {
  for (let i = 0; i < 2; i++) {
    const p = room.players[i];
    if (!p) continue;
    const cleanName = sanitizeName(p.name, `Player ${i + 1}`);
    const key = cleanName.toLowerCase();
    if (!leaderboard[key]) {
      leaderboard[key] = {
        name: cleanName,
        avatar_idx: p.avatar_idx,
        wins: 0,
        games: 0,
        streak: 0,
        best_streak: 0,
        updated_at: Date.now(),
      };
    }
    const entry = leaderboard[key];
    entry.name = cleanName;
    entry.avatar_idx = p.avatar_idx;
    entry.games += 1;
    if (i === winnerIdx) {
      entry.wins += 1;
      entry.streak += 1;
      if (entry.streak > entry.best_streak) {
        entry.best_streak = entry.streak;
      }
    } else {
      entry.streak = 0;
    }
    entry.updated_at = Date.now();
  }
  saveLeaderboard();
}

function getSortedLeaderboard(limit = 50) {
  return Object.values(leaderboard)
    .sort((a, b) => {
      if (b.wins !== a.wins) return b.wins - a.wins;
      if (b.best_streak !== a.best_streak) return b.best_streak - a.best_streak;
      if (b.streak !== a.streak) return b.streak - a.streak;
      return a.games - b.games;
    })
    .slice(0, limit);
}

function sanitizeName(name, fallback) {
  if (typeof name !== 'string') return fallback;
  const trimmed = name.trim().slice(0, 16);
  return trimmed.length > 0 ? trimmed : fallback;
}

function sanitizeAvatar(avatarIdx) {
  const n = Number(avatarIdx);
  if (!Number.isInteger(n) || n < 0 || n > 5) return 0;
  return n;
}

function isBoardValid(board) {
  if (!Array.isArray(board) || board.length !== 25) return false;
  const seen = new Set();
  for (const val of board) {
    if (!Number.isInteger(val) || val < 1 || val > 25 || seen.has(val)) {
      return false;
    }
    seen.add(val);
  }
  return seen.size === 25;
}

function generateRoomCode() {
  for (let attempt = 0; attempt < 50; attempt++) {
    let code = '';
    for (let i = 0; i < 4; i++) {
      code += ROOM_CHARS[Math.floor(Math.random() * ROOM_CHARS.length)];
    }
    if (!rooms.has(code)) return code;
  }
  return String(Math.floor(1000 + Math.random() * 9000));
}

function sendJSON(ws, payload) {
  if (ws && ws.readyState === WebSocket.OPEN) {
    ws.send(JSON.stringify(payload));
  }
}

function broadcastRoom(room, payloadBuilder) {
  for (let i = 0; i < room.players.length; i++) {
    const p = room.players[i];
    if (!p) continue;
    const msg = typeof payloadBuilder === 'function' ? payloadBuilder(i) : payloadBuilder;
    sendJSON(p.ws, msg);
  }
}

function clearTurnTimer(room) {
  if (room.turnTimerHandle) {
    clearTimeout(room.turnTimerHandle);
    room.turnTimerHandle = null;
  }
}

function scheduleTurnTimer(room) {
  clearTurnTimer(room);
  if (room.phase !== 'playing' || room.turn_timer_seconds <= 0) {
    return;
  }
  // Small grace buffer (+400ms) for network latency so client clicks near 0s still land
  const ms = room.turn_timer_seconds * 1000 + 400;
  room.turnTimerHandle = setTimeout(() => {
    if (room.phase !== 'playing') return;
    const uncalled = [];
    for (let n = 1; n <= 25; n++) {
      if (!room.called_numbers.includes(n)) uncalled.push(n);
    }
    if (uncalled.length === 0) return;
    const autoNum = uncalled[Math.floor(Math.random() * uncalled.length)];
    executeNumberCall(room, room.current_turn, autoNum, true);
  }, ms);
}

function computeCompletedLines(board, calledSet) {
  const completed = [];
  for (let lineIdx = 0; lineIdx < WINNING_LINES.length; lineIdx++) {
    const line = WINNING_LINES[lineIdx];
    let allMarked = true;
    for (const cellIdx of line) {
      if (!calledSet.has(board[cellIdx])) {
        allMarked = false;
        break;
      }
    }
    if (allMarked) {
      completed.push(lineIdx);
    }
  }
  return completed;
}

function serializePlayersPublic(room) {
  return room.players.map((p) => {
    if (!p) return null;
    return {
      name: p.name,
      avatar_idx: p.avatar_idx,
      ready: p.ready,
      connected: p.ws.readyState === WebSocket.OPEN,
      bingo_count: Math.min(5, p.completed_lines.length),
    };
  });
}

function executeNumberCall(room, callerIdx, num, wasAuto) {
  if (room.phase !== 'playing') return;
  if (callerIdx !== room.current_turn) return;
  if (!Number.isInteger(num) || num < 1 || num > 25) return;
  if (room.called_numbers.includes(num)) return;

  clearTurnTimer(room);

  room.called_numbers.push(num);
  room.called_by.push(callerIdx);
  const calledSet = new Set(room.called_numbers);

  const newLinesPerPlayer = [[], []];
  for (let i = 0; i < 2; i++) {
    const p = room.players[i];
    const prev = new Set(p.completed_lines);
    const updated = computeCompletedLines(p.board, calledSet);
    const newly = updated.filter((idx) => !prev.has(idx));
    p.completed_lines = updated;
    newLinesPerPlayer[i] = newly;
  }

  const pActiveCount = room.players[callerIdx].completed_lines.length;
  const otherIdx = 1 - callerIdx;
  const pOtherCount = room.players[otherIdx].completed_lines.length;

  let winnerIdx = -1;
  let winReason = '';

  if (pActiveCount >= 5 && pOtherCount >= 5) {
    winnerIdx = callerIdx;
    winReason = `Simultaneous BINGO! ${room.players[callerIdx].name} called the winning number!`;
  } else if (pActiveCount >= 5) {
    winnerIdx = callerIdx;
    winReason = `${room.players[callerIdx].name} completed 5 lines and spelled B-I-N-G-O!`;
  } else if (pOtherCount >= 5) {
    winnerIdx = otherIdx;
    winReason = `${room.players[otherIdx].name} completed B-I-N-G-O on #${num}!`;
  }

  if (winnerIdx < 0) {
    room.current_turn = otherIdx;
  } else {
    room.phase = 'finished';
    room.winner_idx = winnerIdx;
    room.win_reason = winReason;
    room.rematch_votes = [false, false];
  }

  const bingoCounts = [
    Math.min(5, room.players[0].completed_lines.length),
    Math.min(5, room.players[1].completed_lines.length),
  ];

  // Broadcast number_called (each player receives their own completed_lines, never opponent's secret board)
  broadcastRoom(room, (seatIdx) => ({
    type: 'number_called',
    number: num,
    caller: callerIdx,
    was_auto: wasAuto,
    next_turn: room.current_turn,
    called_numbers: room.called_numbers,
    called_by: room.called_by,
    your_completed_lines: room.players[seatIdx].completed_lines,
    your_new_lines: newLinesPerPlayer[seatIdx],
    bingo_counts: bingoCounts,
    winner: winnerIdx,
    win_reason: winReason,
  }));

  if (winnerIdx >= 0) {
    recordMatchToLeaderboard(room, winnerIdx);
    const topBoard = getSortedLeaderboard();

    // Send match_over with both full boards for the Victory reveal
    broadcastRoom(room, {
      type: 'match_over',
      winner: winnerIdx,
      win_reason: winReason,
      boards: [room.players[0].board, room.players[1].board],
      completed_lines: [
        room.players[0].completed_lines,
        room.players[1].completed_lines,
      ],
      bingo_counts: bingoCounts,
      leaderboard: topBoard,
    });
  } else {
    scheduleTurnTimer(room);
  }
}

function removeClientFromRoom(ws, notifyReason = 'left') {
  const code = ws.roomCode;
  if (!code) return;
  const room = rooms.get(code);
  ws.roomCode = null;
  if (!room) return;

  const seatIdx = room.players.findIndex((p) => p && p.ws === ws);
  if (seatIdx === -1) return;

  const leaverName = room.players[seatIdx].name;
  clearTurnTimer(room);
  room.players[seatIdx] = null;

  const otherIdx = 1 - seatIdx;
  const other = room.players[otherIdx];
  if (other && other.ws.readyState === WebSocket.OPEN) {
    sendJSON(other.ws, {
      type: 'opponent_disconnected',
      name: leaverName,
      reason: notifyReason,
      code: room.code,
    });
    other.ws.roomCode = null;
  }

  rooms.delete(code);
  console.log(`[Room ${code}] Closed (${leaverName} ${notifyReason}). Active rooms: ${rooms.size}`);
}

function handleMessage(ws, msg) {
  if (!msg || typeof msg.type !== 'string') return;

  switch (msg.type) {
    case 'ping': {
      sendJSON(ws, { type: 'pong', ts: Date.now() });
      break;
    }

    case 'get_leaderboard': {
      sendJSON(ws, {
        type: 'leaderboard_data',
        entries: getSortedLeaderboard(),
      });
      break;
    }

    case 'create_room': {
      removeClientFromRoom(ws, 'left');
      const code = generateRoomCode();
      const name = sanitizeName(msg.name, 'Player 1');
      const avatarIdx = sanitizeAvatar(msg.avatar_idx);
      const timerSecs = ALLOWED_TIMERS.has(Number(msg.turn_timer_seconds))
        ? Number(msg.turn_timer_seconds)
        : 0;

      const room = {
        code,
        phase: 'waiting', // waiting | setup | playing | finished
        turn_timer_seconds: timerSecs,
        starting_player: 0,
        current_turn: 0,
        called_numbers: [],
        called_by: [],
        winner_idx: -1,
        win_reason: '',
        rematch_votes: [false, false],
        turnTimerHandle: null,
        players: [
          {
            ws,
            name,
            avatar_idx: avatarIdx,
            board: [],
            completed_lines: [],
            ready: false,
          },
          null,
        ],
      };

      rooms.set(code, room);
      ws.roomCode = code;
      console.log(`[Room ${code}] Created by ${name} (timer=${timerSecs}s). Active rooms: ${rooms.size}`);

      sendJSON(ws, {
        type: 'room_created',
        code,
        seat_idx: 0,
        turn_timer_seconds: timerSecs,
        players: serializePlayersPublic(room),
      });
      break;
    }

    case 'join_room': {
      removeClientFromRoom(ws, 'left');
      const rawCode = typeof msg.code === 'string' ? msg.code.trim().toUpperCase() : '';
      const room = rooms.get(rawCode);
      if (!room) {
        sendJSON(ws, { type: 'error', message: `Room "${rawCode}" not found. Check the code and try again.` });
        return;
      }
      if (room.phase !== 'waiting' || room.players[1] !== null) {
        sendJSON(ws, { type: 'error', message: `Room "${rawCode}" is already full.` });
        return;
      }

      const name = sanitizeName(msg.name, 'Player 2');
      const avatarIdx = sanitizeAvatar(msg.avatar_idx);
      room.players[1] = {
        ws,
        name,
        avatar_idx: avatarIdx,
        board: [],
        completed_lines: [],
        ready: false,
      };
      room.phase = 'setup';
      ws.roomCode = rawCode;
      console.log(`[Room ${rawCode}] ${name} joined! Entering setup.`);

      broadcastRoom(room, (seatIdx) => ({
        type: 'room_state',
        code: room.code,
        phase: room.phase,
        seat_idx: seatIdx,
        turn_timer_seconds: room.turn_timer_seconds,
        starting_player: room.starting_player,
        players: serializePlayersPublic(room),
      }));
      break;
    }

    case 'submit_board': {
      const code = ws.roomCode;
      const room = code ? rooms.get(code) : null;
      if (!room || room.phase !== 'setup') {
        sendJSON(ws, { type: 'error', message: 'Not currently in board setup.' });
        return;
      }
      const seatIdx = room.players.findIndex((p) => p && p.ws === ws);
      if (seatIdx === -1) return;

      if (!isBoardValid(msg.board)) {
        sendJSON(ws, { type: 'error', message: 'Invalid 5x5 board. Must contain numbers 1-25 exactly once.' });
        return;
      }

      room.players[seatIdx].board = msg.board.map((n) => Number(n));
      room.players[seatIdx].ready = true;
      room.players[seatIdx].completed_lines = [];

      broadcastRoom(room, {
        type: 'player_ready',
        seat_idx: seatIdx,
        ready_flags: [
          Boolean(room.players[0] && room.players[0].ready),
          Boolean(room.players[1] && room.players[1].ready),
        ],
      });

      if (room.players[0] && room.players[1] && room.players[0].ready && room.players[1].ready) {
        room.phase = 'playing';
        room.called_numbers = [];
        room.called_by = [];
        room.current_turn = room.starting_player;
        room.winner_idx = -1;
        room.win_reason = '';
        room.players[0].completed_lines = [];
        room.players[1].completed_lines = [];

        console.log(`[Room ${code}] Both players ready! Starting match.`);
        broadcastRoom(room, (idx) => ({
          type: 'match_start',
          code: room.code,
          seat_idx: idx,
          starting_player: room.starting_player,
          current_turn: room.current_turn,
          turn_timer_seconds: room.turn_timer_seconds,
          players: serializePlayersPublic(room),
        }));

        // Delay turn timer slightly to account for the 3-2-1-GO countdown (~2.4s)
        if (room.turn_timer_seconds > 0) {
          clearTurnTimer(room);
          room.turnTimerHandle = setTimeout(() => {
            if (room.phase === 'playing' && room.called_numbers.length === 0) {
              scheduleTurnTimer(room);
            }
          }, 2400);
        }
      }
      break;
    }

    case 'call_number': {
      const code = ws.roomCode;
      const room = code ? rooms.get(code) : null;
      if (!room || room.phase !== 'playing') {
        sendJSON(ws, { type: 'error', message: 'Match is not active.' });
        return;
      }
      const seatIdx = room.players.findIndex((p) => p && p.ws === ws);
      if (seatIdx === -1) return;
      if (seatIdx !== room.current_turn) {
        sendJSON(ws, { type: 'error', message: "It is not your turn." });
        return;
      }
      const num = Number(msg.number);
      if (!Number.isInteger(num) || num < 1 || num > 25) {
        sendJSON(ws, { type: 'error', message: 'Number must be between 1 and 25.' });
        return;
      }
      if (room.called_numbers.includes(num)) {
        sendJSON(ws, { type: 'error', message: `Number #${num} was already called.` });
        return;
      }
      executeNumberCall(room, seatIdx, num, false);
      break;
    }

    case 'request_rematch': {
      const code = ws.roomCode;
      const room = code ? rooms.get(code) : null;
      if (!room || room.phase !== 'finished') return;
      const seatIdx = room.players.findIndex((p) => p && p.ws === ws);
      if (seatIdx === -1) return;

      room.rematch_votes[seatIdx] = true;
      broadcastRoom(room, {
        type: 'rematch_status',
        votes: room.rematch_votes,
        requester: seatIdx,
      });

      if (room.rematch_votes[0] && room.rematch_votes[1]) {
        room.phase = 'setup';
        room.starting_player = 1 - room.starting_player;
        room.current_turn = room.starting_player;
        room.called_numbers = [];
        room.called_by = [];
        room.winner_idx = -1;
        room.win_reason = '';
        room.rematch_votes = [false, false];
        for (const p of room.players) {
          if (p) {
            p.board = [];
            p.completed_lines = [];
            p.ready = false;
          }
        }
        console.log(`[Room ${code}] Rematch accepted! Returning to setup.`);
        broadcastRoom(room, (idx) => ({
          type: 'rematch_start',
          code: room.code,
          seat_idx: idx,
          starting_player: room.starting_player,
          turn_timer_seconds: room.turn_timer_seconds,
          players: serializePlayersPublic(room),
        }));
      }
      break;
    }

    case 'leave_room': {
      removeClientFromRoom(ws, 'left');
      break;
    }

    default:
      break;
  }
}

// HTTP server (health check + JSON leaderboard endpoint) + WebSocket upgrade
const server = http.createServer((req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  if (req.url === '/health') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ status: 'ok', active_rooms: rooms.size }));
    return;
  }
  if (req.url === '/leaderboard') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ entries: getSortedLeaderboard() }));
    return;
  }
  res.writeHead(200, { 'Content-Type': 'text/plain' });
  res.end('Bingo Grid Duel Multiplayer Server is running.\n');
});

const wss = new WebSocketServer({ server });

wss.on('connection', (ws) => {
  ws.roomCode = null;
  ws.isAlive = true;

  ws.on('pong', () => {
    ws.isAlive = true;
  });

  ws.on('message', (raw) => {
    let parsed;
    try {
      parsed = JSON.parse(raw.toString());
    } catch (_err) {
      sendJSON(ws, { type: 'error', message: 'Invalid JSON payload.' });
      return;
    }
    handleMessage(ws, parsed);
  });

  ws.on('close', () => {
    removeClientFromRoom(ws, 'disconnected');
  });

  ws.on('error', () => {
    removeClientFromRoom(ws, 'disconnected');
  });
});

// Keepalive sweep every 30s
const heartbeatInterval = setInterval(() => {
  wss.clients.forEach((ws) => {
    if (ws.isAlive === false) {
      removeClientFromRoom(ws, 'disconnected');
      return ws.terminate();
    }
    ws.isAlive = false;
    ws.ping();
  });
}, 30000);

wss.on('close', () => {
  clearInterval(heartbeatInterval);
});

server.listen(PORT, () => {
  console.log(`Bingo Grid Duel server listening on port ${PORT}`);
  console.log(`WebSocket URL: ws://localhost:${PORT}`);
  console.log(`Health check:  http://localhost:${PORT}/health`);
});
