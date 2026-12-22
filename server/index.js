'use strict';

// Ludo Room game server.
//
// Authoritative, in-memory Socket.io server for private Ludo rooms.
//
// Security model (see ../SECURITY.md):
//   * every socket authenticates with a signed session token — the server mints
//     one on first contact and the client must present it from then on;
//   * with FIREBASE_PROJECT_ID configured, a Firebase ID token is required and
//     verified against Google's certificates instead;
//   * the client never sends dice, distances or winners — only "roll" and
//     "move token N, moveId X". The server rolls, validates and broadcasts;
//   * accepted rolls/moves/chat are rate limited per user;
//   * chat travels on a separate `/chat` namespace so it cannot queue ahead of
//     game events, and it is sanitised server-side;
//   * every accepted move is appended to an audit log.
//
// Client events (all acknowledged with { ok, state?, seat?, error? }):
//   session:hello { uid, name, token, idToken }
//   room:create { name, playerCount }   room:join { code, name }
//   room:ready / room:start / room:add-bot / room:state
//   game:roll { rollId }                game:move { token, moveId }
//   game:rematch                        room:leave
//   chat:send { text, type }            (legacy alias; /chat is preferred)
//
// Server pushes: session:ready, room:update, chat:message, server:error.

require('dotenv').config();

const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const express = require('express');
const http = require('http');
const { Server } = require('socket.io');
const { LudoEngine, seatsFor, kTokensPerPlayer } = require('./ludo-engine');
const {
  MAX_CHAT,
  issueSession,
  verifySession,
  cleanName,
  sanitizeChat,
  RateLimiter,
  verifyFirebaseIdToken,
} = require('./security');

const rawPort = process.env.PORT;
const PORT =
  rawPort === undefined || rawPort.trim() === '' ? 4000 : Number(rawPort);
const TURN_SECONDS = Number(process.env.TURN_SECONDS) || 60;
const MAX_SEATS = 4;
const MIN_PLAYERS = 2;
const ROOM_TTL_MS = 6 * 60 * 60 * 1000;
const DISCONNECT_GRACE_MS = 30 * 1000;
const CHAT_HISTORY = 120;
// Full snapshot re-broadcast interval. Configurable so the test can prove the
// mechanism without waiting five real seconds.
const SYNC_EVERY_MS = Number(process.env.SYNC_EVERY_MS) || 5000;
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const FIREBASE_PROJECT_ID = (process.env.FIREBASE_PROJECT_ID || '').trim();

// Anti-cheat rate limits (per user, not per socket, so reconnecting does not
// reset the budget). Tests shorten the windows through the environment.
const ROLL_WINDOW_MS = Number(process.env.ROLL_WINDOW_MS) || 2000;
const MOVE_WINDOW_MS = Number(process.env.MOVE_WINDOW_MS) || 2000;
const CHAT_LIMIT = 5;
const CHAT_WINDOW_MS = 10_000;

const DATA_DIR = path.join(__dirname, 'data');
const MOVES_DIR = path.join(DATA_DIR, 'moves');

const app = express();
app.use(express.json({ limit: '32kb' }));

const server = http.createServer(app);
const io = new Server(server, {
  cors: { origin: process.env.SOCKET_CORS_ORIGIN || '*', methods: ['GET', 'POST'] },
  maxHttpBufferSize: 20_000,
  pingInterval: 10000,
  pingTimeout: 10000,
});
// Chat lives on its own namespace *and* its own WebSocket (the client opens a
// second connection), so a chat flood can never delay a dice roll.
const chatNs = io.of('/chat');

/** @type {Map<string, object>} code -> room */
const rooms = new Map();
/** @type {Map<string, object>} code -> { code, hostId, playerCount, createdAt, lastActivity, leaderboard } */
const savedRooms = new Map();
const SAVED_ROOMS_FILE = path.join(DATA_DIR, 'saved-rooms.json');
/** uid -> issued session token; blocks uid impersonation after first contact. */
const knownUids = new Map();
const limiter = new RateLimiter();

function loadSavedRooms() {
  try {
    if (!fs.existsSync(SAVED_ROOMS_FILE)) return;
    const raw = JSON.parse(fs.readFileSync(SAVED_ROOMS_FILE, 'utf8'));
    if (raw && typeof raw === 'object') {
      for (const [code, entry] of Object.entries(raw)) {
        if (entry && entry.code) savedRooms.set(code, entry);
      }
    }
  } catch (err) {
    console.warn('Could not load saved rooms:', err.message);
  }
}

function persistSavedRooms() {
  try {
    fs.mkdirSync(DATA_DIR, { recursive: true });
    const obj = Object.fromEntries(savedRooms.entries());
    const tmp = `${SAVED_ROOMS_FILE}.tmp`;
    fs.writeFileSync(tmp, JSON.stringify(obj, null, 2), 'utf8');
    fs.renameSync(tmp, SAVED_ROOMS_FILE);
  } catch (err) {
    console.warn('Could not persist saved rooms:', err.message);
  }
}

function createRoomShell({ code, hostId, playerCount }) {
  return {
    code,
    hostId,
    status: 'lobby',
    playerCount,
    players: [],
    engine: new LudoEngine({ playerCount, unlockWithSixOnly: true }),
    turn: seatsFor(playerCount)[0],
    dice: null,
    awaitingMove: false,
    sixStreak: 0,
    sixStreakSeat: -1,
    winnerSeat: null,
    ranking: [],
    chat: [],
    log: [],
    moves: [],
    seenMoves: new Map(),
    seenRolls: new Set(),
    lastChat: new Map(),
    turnDeadline: 0,
    version: 1,
    createdAt: now(),
    lastActivity: now(),
    botTimer: null,
    actTimer: null,
  };
}

loadSavedRooms();

// --------------------------------------------------------------------- utils

function reply(cb, payload) {
  if (typeof cb === 'function') cb(payload);
}

function fail(cb, message) {
  reply(cb, { ok: false, error: message });
}

function makeCode() {
  for (let attempt = 0; attempt < 50; attempt += 1) {
    let code = '';
    for (let i = 0; i < 6; i += 1) {
      code += CODE_ALPHABET[Math.floor(Math.random() * CODE_ALPHABET.length)];
    }
    if (!rooms.has(code)) return code;
  }
  return `R${Date.now().toString(36).toUpperCase().slice(-5)}`;
}

function now() {
  return Date.now();
}

function deadline() {
  return now() + TURN_SECONDS * 1000;
}

function clampPlayerCount(value) {
  const n = Number(value);
  if (!Number.isFinite(n)) return MAX_SEATS;
  return Math.max(MIN_PLAYERS, Math.min(MAX_SEATS, Math.trunc(n)));
}

function seatOrder(room) {
  return room.players.map((p) => p.seat).sort((a, b) => a - b);
}

function playerBySeat(room, seat) {
  return room.players.find((p) => p.seat === seat) || null;
}

function playerByUid(room, uid) {
  return room.players.find((p) => p.uid === uid) || null;
}

function freeSeat(room) {
  const used = new Set(room.players.map((p) => p.seat));
  for (const seat of seatsFor(room.playerCount)) {
    if (!used.has(seat)) return seat;
  }
  return -1;
}

function touch(room) {
  room.version += 1;
  room.lastActivity = now();
}

function logLine(room, message) {
  room.log.push(message);
  if (room.log.length > 40) room.log.splice(0, room.log.length - 40);
}

function systemChat(room, text) {
  pushChat(room, {
    uid: 'system',
    name: 'Game',
    text,
    ts: now(),
    type: 'system',
  });
}

function publicState(room) {
  return {
    code: room.code,
    hostId: room.hostId,
    status: room.status,
    players: room.players
      .slice()
      .sort((a, b) => a.seat - b.seat)
      .map((p) => ({
        uid: p.uid,
        name: p.name,
        seat: p.seat,
        ready: p.ready,
        connected: p.connected,
        bot: p.bot,
      })),
    tokens: room.engine.copyTokens(),
    turn: room.turn,
    dice: room.dice,
    awaitingMove: room.awaitingMove,
    sixStreak: room.sixStreak,
    winnerSeat: room.winnerSeat,
    ranking: room.ranking,
    chat: room.chat.slice(-CHAT_HISTORY),
    log: room.log.slice(-40),
    turnDeadline: room.turnDeadline,
    version: room.version,
  };
}

function broadcast(room) {
  io.to(room.code).emit('room:update', publicState(room));
}

function changed(room) {
  touch(room);
  broadcast(room);
}

function pushChat(room, message) {
  room.chat.push(message);
  if (room.chat.length > CHAT_HISTORY) {
    room.chat.splice(0, room.chat.length - CHAT_HISTORY);
  }
  io.to(room.code).emit('chat:message', message);
  chatNs.to(room.code).emit('chat:message', message);
}

function clearTimers(room) {
  if (room.botTimer) {
    clearTimeout(room.botTimer);
    room.botTimer = null;
  }
  if (room.actTimer) {
    clearTimeout(room.actTimer);
    room.actTimer = null;
  }
}

function deleteRoom(room) {
  clearTimers(room);
  rooms.delete(room.code);
  io.to(room.code).emit('server:error', { message: 'This room was closed.' });
  io.in(room.code).socketsLeave(room.code);
  chatNs.in(room.code).socketsLeave(room.code);
}

// --------------------------------------------------------------- move audit

/**
 * Appends a move to the room's in-memory history and (best effort) to a JSONL
 * file on disk. The record shape matches the `games/{gameId}/moves` document
 * described in SECURITY.md, so it can be forwarded to Firestore unchanged.
 */
function logMove(room, entry) {
  room.moves.push(entry);
  if (room.moves.length > 500) room.moves.shift();
  try {
    fs.mkdirSync(MOVES_DIR, { recursive: true });
    fs.appendFileSync(
      path.join(MOVES_DIR, `${room.code}.jsonl`),
      `${JSON.stringify(entry)}\n`,
    );
  } catch (_) {
    /* auditing must never break the game */
  }
}

function readMoveLog(code) {
  const safe = String(code || '').toUpperCase().replace(/[^A-Z0-9]/g, '');
  const file = path.join(MOVES_DIR, `${safe}.jsonl`);
  try {
    return fs
      .readFileSync(file, 'utf8')
      .split('\n')
      .filter(Boolean)
      .map((line) => JSON.parse(line));
  } catch (_) {
    return [];
  }
}

// ----------------------------------------------------------------- bot brain

function bestMove(engine, seat, dice) {
  const moves = engine.legalMoves(seat, dice);
  if (moves.length === 0) return null;

  const score = (move) => {
    let value = 0;
    if (move.captures) value += 120;
    if (move.reachesHome) value += 70;
    if (move.opensToken) value += 35;
    if (move.to <= 50) {
      const ring = LudoEngine.ringIndexOf(seat, move.to);
      if (LudoEngine.isSafeRing(ring)) value += 14;
      for (const other of engine.seats) {
        if (other === seat) continue;
        for (const pos of engine.tokens[other]) {
          if (pos < 0 || pos > 50) continue;
          const gap = (ring - LudoEngine.ringIndexOf(other, pos) + 52 * 2) % 52;
          if (gap >= 1 && gap <= 6) value -= 10;
        }
      }
    }
    value += move.to * 0.15;
    return value;
  };

  return moves.slice().sort((a, b) => score(b) - score(a))[0];
}

// ------------------------------------------------------------- turn handling

function passTurn(room, message) {
  if (room.status !== 'playing') return;
  const engine = room.engine;
  const previous = room.turn;
  room.turn = engine.nextSeat(previous);
  room.dice = null;
  room.awaitingMove = false;
  room.sixStreak = 0;
  room.sixStreakSeat = -1;
  room.turnDeadline = deadline();
  if (message) logLine(room, message);
  changed(room);
  maybeBot(room);
}

function finishGame(room, winnerSeat) {
  clearTimers(room);
  room.status = 'finished';
  room.winnerSeat = winnerSeat;
  room.ranking = room.engine.ranking(winnerSeat);
  room.dice = null;
  room.awaitingMove = false;
  room.sixStreak = 0;
  room.sixStreakSeat = -1;
  room.turnDeadline = 0;
  const winner = playerBySeat(room, winnerSeat);
  const name = winner ? winner.name : 'A player';
  logLine(room, `${name} wins the game`);
  systemChat(room, `🏆 ${name} won the game!`);
  const saved = savedRooms.get(room.code) || {
    code: room.code,
    hostId: room.hostId,
    playerCount: room.playerCount,
    createdAt: room.createdAt || now(),
    lastActivity: now(),
    leaderboard: {},
  };
  saved.lastActivity = now();
  saved.leaderboard = saved.leaderboard || {};
  const isDraw = winnerSeat == null;
  for (const p of room.players) {
    const prev = saved.leaderboard[p.uid] || {
      uid: p.uid,
      name: p.name,
      games: 0,
      wins: 0,
      losses: 0,
      draws: 0,
    };
    prev.name = p.name;
    prev.games += 1;
    if (isDraw) prev.draws += 1;
    else if (p.seat === winnerSeat) prev.wins += 1;
    else prev.losses += 1;
    saved.leaderboard[p.uid] = prev;
  }
  savedRooms.set(room.code, saved);
  persistSavedRooms();
  changed(room);
}

function applyMove(room, seat, dice, tokenIndex, meta = {}) {
  if (room.status !== 'playing') return null;
  const engine = room.engine;
  let outcome;
  try {
    outcome = engine.apply({ seat, dice, tokenIndex });
  } catch (error) {
    return null;
  }

  room.dice = null;
  room.awaitingMove = false;

  const player = playerBySeat(room, seat);
  logMove(room, {
    gameId: room.code,
    moveId: meta.moveId || crypto.randomUUID(),
    ts: now(),
    playerId: player ? player.uid : `seat_${seat}`,
    seat,
    dice,
    tokenIndex,
    from: outcome.move.from,
    to: outcome.move.to,
    captures: outcome.move.captures,
    capturedSeat: outcome.move.capturedSeat,
    home: outcome.move.reachesHome,
  });

  if (outcome.move.captures) {
    const victim = playerBySeat(room, outcome.move.capturedSeat);
    logLine(
      room,
      `${player ? player.name : 'Player'} cut ${victim ? victim.name : 'a player'}`,
    );
    systemChat(
      room,
      `⚔️ ${player ? player.name : 'A player'} sent ${victim ? victim.name : 'a player'} home!`,
    );
  } else if (outcome.move.reachesHome) {
    systemChat(room, `🏠 ${player ? player.name : 'A player'} brought a token home`);
  }

  if (outcome.winnerSeat !== null && outcome.winnerSeat !== undefined) {
    finishGame(room, outcome.winnerSeat);
    return outcome;
  }

  if (outcome.extraTurn) {
    room.sixStreak = dice === 6 ? room.sixStreak : 0;
    room.sixStreakSeat = dice === 6 ? seat : -1;
    room.turnDeadline = deadline();
    changed(room);
    maybeBot(room);
    return outcome;
  }

  room.sixStreak = 0;
  room.sixStreakSeat = -1;
  room.turn = room.engine.nextSeat(seat);
  room.turnDeadline = deadline();
  changed(room);
  maybeBot(room);
  return outcome;
}

function rollFor(room, seat) {
  if (room.status !== 'playing' || room.turn !== seat) return false;
  if (room.dice !== null || room.awaitingMove) return false;

  const dice = crypto.randomInt(1, 7);
  const player = playerBySeat(room, seat);
  logLine(room, `${player ? player.name : 'Player'} rolled ${dice}`);

  if (dice === 6) {
    room.sixStreak = room.sixStreakSeat === seat ? room.sixStreak + 1 : 1;
    room.sixStreakSeat = seat;
  } else {
    room.sixStreak = 0;
    room.sixStreakSeat = -1;
  }

  if (room.sixStreak >= 3) {
    const name = player ? player.name : 'Player';
    room.dice = null;
    room.awaitingMove = false;
    room.sixStreak = 0;
    room.sixStreakSeat = -1;
    logLine(room, `${name} rolled a third six — turn cancelled`);
    systemChat(room, `🎲 Three sixes in a row — ${name}'s turn is cancelled.`);
    room.turnDeadline = deadline();
    changed(room);
    clearTimers(room);
    room.actTimer = setTimeout(() => {
      room.actTimer = null;
      passTurn(room);
    }, 900);
    return true;
  }

  const moves = room.engine.legalMoves(seat, dice);
  room.dice = dice;
  room.awaitingMove = moves.length > 0;
  room.turnDeadline = deadline();
  changed(room);

  if (moves.length === 0) {
    clearTimers(room);
    room.actTimer = setTimeout(() => {
      room.actTimer = null;
      if (room.status !== 'playing' || room.turn !== seat) return;
      passTurn(room, `${player ? player.name : 'Player'} had no legal move`);
    }, 900);
    return true;
  }

  const bot = isBotTurn(room);
  if (moves.length === 1) {
    clearTimers(room);
    room.actTimer = setTimeout(() => {
      room.actTimer = null;
      if (room.status !== 'playing' || room.turn !== seat) return;
      if (!room.awaitingMove || room.dice !== dice) return;
      applyMove(room, seat, dice, moves[0].tokenIndex);
    }, bot ? 900 : 1200);
  } else if (bot) {
    maybeBot(room);
  }
  return true;
}

function isBotTurn(room) {
  const player = playerBySeat(room, room.turn);
  return Boolean(player && player.bot);
}

function maybeBot(room) {
  if (room.status !== 'playing') return;
  if (!isBotTurn(room)) return;
  if (room.botTimer) return;

  if (room.dice !== null && room.awaitingMove) {
    room.botTimer = setTimeout(() => {
      room.botTimer = null;
      if (room.status !== 'playing' || !isBotTurn(room)) return;
      if (room.dice === null || !room.awaitingMove) return;
      const move = bestMove(room.engine, room.turn, room.dice);
      if (!move) {
        passTurn(room);
        return;
      }
      applyMove(room, room.turn, room.dice, move.tokenIndex);
    }, 850);
    return;
  }

  if (room.dice !== null || room.awaitingMove) return;

  room.botTimer = setTimeout(() => {
    room.botTimer = null;
    if (room.status !== 'playing') return;
    if (!isBotTurn(room)) return;
    if (room.dice !== null || room.awaitingMove) return;
    rollFor(room, room.turn);
  }, 900);
}

/** Auto-play for a player who ran out of time (or left the app). */
function autoAct(room) {
  if (room.status !== 'playing') return;
  const seat = room.turn;
  const player = playerBySeat(room, seat);
  if (!player) {
    room.turnDeadline = deadline();
    return;
  }

  if (room.dice !== null && room.awaitingMove) {
    const move = bestMove(room.engine, seat, room.dice);
    if (!move) {
      passTurn(room);
      return;
    }
    systemChat(room, `⏱️ Time up — ${player.name}'s move was auto-played.`);
    applyMove(room, seat, room.dice, move.tokenIndex);
    return;
  }

  if (room.dice !== null) {
    room.turnDeadline = deadline();
    return;
  }

  systemChat(room, `⏱️ Time up — the dice rolled for ${player.name}.`);
  if (!rollFor(room, seat)) {
    room.turnDeadline = deadline();
  }
}

// -------------------------------------------------------------- room helpers

function addPlayerToRoom(room, { uid, name, bot = false }) {
  const seat = freeSeat(room);
  if (seat < 0) return null;
  const player = {
    uid,
    name: cleanName(name, bot ? 'Bot' : 'Player'),
    seat,
    ready: bot,
    connected: !bot,
    bot,
    socketId: null,
    graceTimer: null,
  };
  room.players.push(player);
  room.players.sort((a, b) => a.seat - b.seat);
  return player;
}

function removePlayer(room, uid, { convertToBot = false } = {}) {
  const index = room.players.findIndex((p) => p.uid === uid);
  if (index === -1) return;
  const player = room.players[index];
  if (player.graceTimer) {
    clearTimeout(player.graceTimer);
    player.graceTimer = null;
  }

  if (convertToBot && room.status === 'playing') {
    player.bot = true;
    player.connected = false;
    player.socketId = null;
    logLine(room, `${player.name} left — bot takes over`);
    systemChat(room, `🤖 ${player.name} left, a bot takes over their tokens.`);
    changed(room);
    maybeBot(room);
    return;
  }

  room.players.splice(index, 1);
  systemChat(room, `👋 ${player.name} left the room.`);

  if (room.players.length === 0) {
    deleteRoom(room);
    return;
  }

  if (room.hostId === uid) {
    const nextHost =
      room.players.find((p) => !p.bot && p.connected) ||
      room.players.find((p) => !p.bot) ||
      room.players[0];
    room.hostId = nextHost ? nextHost.uid : room.players[0].uid;
    logLine(room, `${nextHost ? nextHost.name : 'A player'} is the new host`);
  }

  if (room.status === 'playing' && room.turn === player.seat) {
    room.turn = room.engine.nextSeat(player.seat);
    room.dice = null;
    room.awaitingMove = false;
    room.turnDeadline = deadline();
  }

  changed(room);
  maybeBot(room);
}

function markDisconnected(room, uid) {
  const player = playerByUid(room, uid);
  if (!player) return;
  player.connected = false;
  player.socketId = null;
  changed(room);

  if (player.graceTimer) clearTimeout(player.graceTimer);
  player.graceTimer = setTimeout(() => {
    player.graceTimer = null;
    const current = rooms.get(room.code);
    if (!current) return;
    const still = playerByUid(current, uid);
    if (!still || still.connected) return;
    if (current.status === 'playing') {
      removePlayer(current, uid, { convertToBot: true });
    } else {
      removePlayer(current, uid);
    }
  }, DISCONNECT_GRACE_MS);
}

// ------------------------------------------------------------------- auth

/**
 * Resolves a session for a socket from (in order) a Firebase ID token, a signed
 * session token, or — on first contact only — the proposed anonymous uid.
 */
async function authenticate(socket, payload = {}) {
  const auth = socket.handshake.auth || {};
  let uidClaim = String(payload.uid || auth.uid || '').trim();
  const nameClaim = payload.name || auth.name || 'Player';

  if (FIREBASE_PROJECT_ID) {
    const token = payload.idToken || auth.idToken;
    const session = await verifyFirebaseIdToken(token, FIREBASE_PROJECT_ID);
    if (!session) return null;
    return { ...session, guest: false, token: null };
  }

  const presented = payload.token || auth.token;
  const verified = verifySession(presented);
  if (verified) {
    const session = issueSession({
      uid: verified.uid,
      name: cleanName(nameClaim, verified.name),
      via: verified.via,
    });
    knownUids.set(session.session.uid, session.token);
    return { ...session.session, guest: session.session.via !== 'firebase', token: session.token };
  }

  // First contact for a brand new uid: mint a session and remember it.
  if (uidClaim && knownUids.has(uidClaim)) {
    // Someone else already owns that identity. Never hand it out again.
    uidClaim = '';
  }

  const uid =
    uidClaim && /^[A-Za-z0-9_.:-]{6,64}$/.test(uidClaim)
      ? uidClaim
      : `guest_${crypto.randomUUID()}`;
  const session = issueSession({ uid, name: nameClaim, via: 'guest' });
  knownUids.set(session.session.uid, session.token);
  return { ...session.session, guest: true, token: session.token };
}

function attachSession(socket, session) {
  socket.data.session = session;
  socket.data.guest = session.guest === true;
  socket.emit('session:ready', {
    uid: session.uid,
    name: session.name,
    token: session.token || null,
    guest: session.guest === true,
  });
}

function registerHello(socket) {
  socket.on('session:hello', async (payload, cb) => {
    try {
      const data = payload || {};
      // An already-authenticated socket keeps its identity on a bare refresh.
      if (socket.data.session && !data.token && !data.idToken) {
        reply(cb, {
          ok: true,
          uid: socket.data.session.uid,
          name: socket.data.session.name,
          token: socket.data.session.token || null,
          guest: socket.data.guest === true,
        });
        return;
      }
      const session = await authenticate(socket, data);
      if (!session) {
        fail(cb, 'Sign-in required. Enable Firebase and sign in to play online.');
        return;
      }
      attachSession(socket, session);
      reply(cb, {
        ok: true,
        uid: session.uid,
        name: session.name,
        token: session.token,
        guest: session.guest === true,
      });
    } catch (error) {
      console.error('session:hello failed:', error);
      fail(cb, 'Could not verify your session.');
    }
  });
}

/** Runs `handler` only for an authenticated socket. */
function authed(socket, cb, handler) {
  const session = socket.data.session;
  if (!session) {
    fail(cb, 'AUTH_REQUIRED: sign in before sending game requests.');
    return;
  }
  socket.data.lastSeen = now();
  try {
    handler(session);
  } catch (error) {
    console.error('Handler error:', error);
    fail(cb, 'Something went wrong on the server.');
  }
}

function withRoom(socket, cb, handler) {
  authed(socket, cb, (session) => {
    const membership = socket.data.membership;
    if (!membership) {
      fail(cb, 'You are not in a room.');
      return;
    }
    const room = rooms.get(membership.code);
    if (!room) {
      socket.data.membership = null;
      fail(cb, 'That room no longer exists.');
      return;
    }
    const me = playerByUid(room, session.uid);
    if (!me) {
      fail(cb, 'You are not seated in that room.');
      return;
    }
    handler(room, me, session);
  });
}

// ------------------------------------------------------------------ handlers

io.on('connection', async (socket) => {
  socket.data.session = null;
  socket.data.membership = null;

  try {
    const session = await authenticate(socket, {});
    if (session) attachSession(socket, session);
  } catch (error) {
    console.error('handshake auth failed:', error);
  }

  registerHello(socket);

  const uid = () => socket.data.session.uid;
  const name = () => socket.data.session.name;

  socket.on('room:create', (payload, cb) => {
    authed(socket, cb, (session) => {
      // With Firebase enforced, an anonymous account may join a friend's room
      // but may not host one: a room is public-facing, a seat is not.
      if (FIREBASE_PROJECT_ID && session.guest) {
        fail(cb, 'Guests can join a room. Sign in with Google or email to host.');
        return;
      }
      const data = payload || {};
      const playerCount = clampPlayerCount(data.playerCount);
      const playerName = cleanName(data.name, name());

      if (!limiter.allow(`${uid()}:create`, 3, 60_000)) {
        fail(cb, 'You are creating rooms too quickly.');
        return;
      }

      const code = makeCode();
      const room = createRoomShell({ code, hostId: uid(), playerCount });
      rooms.set(code, room);
      savedRooms.set(code, {
        code,
        hostId: uid(),
        playerCount,
        createdAt: room.createdAt,
        lastActivity: room.lastActivity,
        leaderboard: {},
      });
      persistSavedRooms();
      const player = addPlayerToRoom(room, { uid: uid(), name: playerName });
      room.hostId = uid();
      logLine(room, 'Room created');
      systemChat(room, `${playerName} created the room.`);

      socket.data.membership = { code, uid: uid() };
      socket.join(code);
      broadcast(room);
      reply(cb, {
        ok: true,
        seat: player.seat,
        state: publicState(room),
        session: { uid: uid(), token: socket.data.session.token },
      });
    });
  });

  socket.on('room:join', (payload, cb) => {
    authed(socket, cb, () => {
      const data = payload || {};
      const code = String(data.code || '').trim().toUpperCase();
      const playerName = cleanName(data.name, name());
      let room = rooms.get(code);
      if (room && room.status === 'finished' && room.players.every((p) => !p.connected || p.bot)) {
        clearTimers(room);
        room = createRoomShell({
          code: room.code,
          hostId: uid(),
          playerCount: room.playerCount || 4,
        });
        rooms.set(code, room);
        logLine(room, 'Saved room reset to lobby for new match');
      }
      if (!room && savedRooms.has(code)) {
        const saved = savedRooms.get(code);
        room = createRoomShell({
          code: saved.code,
          hostId: uid(),
          playerCount: saved.playerCount || 4,
        });
        rooms.set(code, room);
        logLine(room, 'Saved room reopened');
      }

      if (!room) {
        fail(cb, 'No room with that code. Double-check it with the host.');
        return;
      }

      const existing = playerByUid(room, uid());
      if (existing) {
        // Reconnect: keep the seat, tokens and stats.
        existing.connected = true;
        existing.socketId = socket.id;
        if (existing.graceTimer) {
          clearTimeout(existing.graceTimer);
          existing.graceTimer = null;
        }
        if (existing.bot) {
          existing.bot = false;
          systemChat(room, `🔌 ${existing.name} reconnected.`);
        }
        socket.data.membership = { code, uid: uid() };
        socket.join(code);
        changed(room);
        reply(cb, { ok: true, seat: existing.seat, state: publicState(room) });
        maybeBot(room);
        return;
      }

      if (room.status !== 'lobby') {
        fail(cb, 'That game has already started.');
        return;
      }
      if (room.players.length >= seatsFor(room.playerCount).length) {
        fail(cb, 'That room is full.');
        return;
      }

      const player = addPlayerToRoom(room, { uid: uid(), name: playerName });
      if (!player) {
        fail(cb, 'That room is full.');
        return;
      }
      logLine(room, `${player.name} joined`);
      systemChat(room, `${player.name} joined the room.`);

      socket.data.membership = { code, uid: uid() };
      socket.join(code);
      changed(room);
      reply(cb, { ok: true, seat: player.seat, state: publicState(room) });
    });
  });

  socket.on('room:state', (_payload, cb) => {
    withRoom(socket, cb, (room, me) => {
      reply(cb, { ok: true, seat: me.seat, state: publicState(room) });
    });
  });

  socket.on('room:ready', (_payload, cb) => {
    withRoom(socket, cb, (room, me) => {
      if (room.status !== 'lobby') {
        fail(cb, 'The game has already started.');
        return;
      }
      if (me.bot) {
        fail(cb, 'Bots are always ready.');
        return;
      }
      me.ready = !me.ready;
      logLine(room, `${me.name} is ${me.ready ? 'ready' : 'not ready'}`);
      changed(room);
      reply(cb, { ok: true, seat: me.seat, state: publicState(room) });
    });
  });

  socket.on('room:add-bot', (_payload, cb) => {
    withRoom(socket, cb, (room, me) => {
      if (room.status !== 'lobby') {
        fail(cb, 'Bots can only be added in the lobby.');
        return;
      }
      if (room.hostId !== me.uid) {
        fail(cb, 'Only the host can add bots.');
        return;
      }
      if (room.players.length >= seatsFor(room.playerCount).length) {
        fail(cb, 'All seats are already taken.');
        return;
      }
      const botNames = ['Rhea', 'Arjun', 'Maya', 'Kabir', 'Zara'];
      const bot = addPlayerToRoom(room, {
        uid: `bot_${room.code}_${room.players.length}_${now()}`,
        name: botNames[room.players.length % botNames.length],
        bot: true,
      });
      if (!bot) {
        fail(cb, 'All seats are already taken.');
        return;
      }
      logLine(room, `${bot.name} joined as a bot`);
      systemChat(room, `🤖 ${bot.name} joined as a bot.`);
      changed(room);
      reply(cb, { ok: true, seat: me.seat, state: publicState(room) });
    });
  });

  socket.on('room:select-seat', (payload, cb) => {
    withRoom(socket, cb, (room, me) => {
      if (room.status !== 'lobby') {
        fail(cb, 'Seats can only be changed in the lobby.');
        return;
      }
      const seat = Number((payload || {}).seat);
      if (!Number.isInteger(seat) || seat < 0 || seat >= MAX_SEATS) {
        fail(cb, 'Invalid seat.');
        return;
      }
      const occupant = playerBySeat(room, seat);
      if (occupant && occupant.uid !== me.uid) {
        fail(cb, 'That seat is already taken.');
        return;
      }
      me.seat = seat;
      changed(room);
      reply(cb, { ok: true, seat: me.seat, state: publicState(room) });
    });
  });

  socket.on('room:start', (_payload, cb) => {
    withRoom(socket, cb, (room, me) => {
      if (room.status !== 'lobby') {
        fail(cb, 'The game has already started.');
        return;
      }
      if (room.hostId !== me.uid) {
        fail(cb, 'Only the host can start the game.');
        return;
      }
      if (room.players.length < MIN_PLAYERS) {
        fail(cb, `You need at least ${MIN_PLAYERS} players to start.`);
        return;
      }
      if (!room.players.every((p) => p.ready)) {
        fail(cb, 'Every player must be ready before the game starts.');
        return;
      }

      clearTimers(room);
      room.status = 'playing';
      room.engine = new LudoEngine({
        playerCount: room.playerCount,
        unlockWithSixOnly: true,
      });
      room.seenMoves.clear();
      room.turn = seatOrder(room)[0];
      room.dice = null;
      room.awaitingMove = false;
      room.sixStreak = 0;
      room.sixStreakSeat = -1;
      room.winnerSeat = null;
      room.ranking = [];
      room.turnDeadline = deadline();
      logLine(room, 'Game started');
      const starter = playerBySeat(room, room.turn);
      systemChat(
        room,
        `🎲 Game started — ${starter ? starter.name : 'the first player'} rolls first.`,
      );
      changed(room);
      reply(cb, { ok: true, seat: me.seat, state: publicState(room) });
      maybeBot(room);
    });
  });

  socket.on('game:roll', (payload, cb) => {
    withRoom(socket, cb, (room, me) => {
      const data = payload || {};
      if (room.status !== 'playing') {
        fail(cb, 'The game is not running.');
        return;
      }
      // Never accept a client-supplied result.
      if (data.dice !== undefined || data.value !== undefined) {
        fail(cb, 'The server rolls the dice.');
        return;
      }
      if (room.turn !== me.seat) {
        fail(cb, 'It is not your turn.');
        return;
      }
      if (room.awaitingMove) {
        fail(cb, 'Move a token first.');
        return;
      }
      if (room.dice !== null) {
        fail(cb, 'Wait for the dice to settle.');
        return;
      }
      const rollId = String(data.rollId || '').slice(0, 64);
      if (rollId && room.seenRolls.has(rollId)) {
        reply(cb, { ok: true, duplicate: true, seat: me.seat, state: publicState(room) });
        return;
      }
      const gate = limiter.allow(`${uid()}:roll`, 1, ROLL_WINDOW_MS);
      if (!gate.ok) {
        fail(cb, `Easy there — roll again in ${gate.retryIn}s.`);
        return;
      }
      if (!rollFor(room, me.seat)) {
        fail(cb, 'Could not roll right now.');
        return;
      }
      if (rollId) {
        room.seenRolls.add(rollId);
        if (room.seenRolls.size > 200) {
          room.seenRolls.delete(room.seenRolls.values().next().value);
        }
      }
      reply(cb, { ok: true, seat: me.seat, state: publicState(room) });
    });
  });

  socket.on('game:move', (payload, cb) => {
    withRoom(socket, cb, (room, me) => {
      const data = payload || {};
      const tokenIndex = Number(data.token);
      if (room.status !== 'playing') {
        fail(cb, 'The game is not running.');
        return;
      }
      // A retried request (same moveId) is answered from the current state and
      // never applied twice, even if the turn has already moved on.
      const moveId = String(data.moveId || '').slice(0, 64);
      if (moveId && room.seenMoves.has(moveId)) {
        reply(cb, {
          ok: true,
          duplicate: true,
          seat: me.seat,
          state: publicState(room),
        });
        return;
      }
      if (room.turn !== me.seat) {
        fail(cb, 'It is not your turn.');
        return;
      }
      if (room.dice === null || !room.awaitingMove) {
        fail(cb, 'Roll the dice first.');
        return;
      }
      if (
        !Number.isInteger(tokenIndex) ||
        tokenIndex < 0 ||
        tokenIndex >= kTokensPerPlayer
      ) {
        fail(cb, 'That token does not exist.');
        return;
      }
      const dice = Number(data.dice ?? room.dice);
      if (dice !== room.dice) {
        fail(cb, 'That move does not match the roll.');
        return;
      }

      const legal = room.engine
        .legalMoves(me.seat, room.dice)
        .some((m) => m.tokenIndex === tokenIndex);
      if (!legal) {
        fail(cb, 'That token cannot move with this roll.');
        return;
      }

      const gate = limiter.allow(`${uid()}:move`, 1, MOVE_WINDOW_MS);
      if (!gate.ok) {
        fail(cb, `Easy there — move again in ${gate.retryIn}s.`);
        return;
      }

      const id = moveId || crypto.randomUUID();
      room.seenMoves.set(id, now());
      if (room.seenMoves.size > 200) {
        room.seenMoves.delete(room.seenMoves.keys().next().value);
      }

      applyMove(room, me.seat, room.dice, tokenIndex, { moveId: id });
      reply(cb, { ok: true, seat: me.seat, state: publicState(room) });
    });
  });

  socket.on('game:rematch', (_payload, cb) => {
    withRoom(socket, cb, (room, me) => {
      if (room.status === 'lobby') {
        fail(cb, 'The game has not started yet.');
        return;
      }
      clearTimers(room);
      room.status = 'playing';
      room.engine = new LudoEngine({ playerCount: room.playerCount });
      room.seenMoves.clear();
      room.turn = seatOrder(room)[0];
      room.dice = null;
      room.awaitingMove = false;
      room.sixStreak = 0;
      room.sixStreakSeat = -1;
      room.winnerSeat = null;
      room.ranking = [];
      room.turnDeadline = deadline();
      logLine(room, 'Rematch started');
      systemChat(room, `🔁 ${me.name} started a rematch.`);
      changed(room);
      reply(cb, { ok: true, seat: me.seat, state: publicState(room) });
      maybeBot(room);
    });
  });

  // Legacy alias: chat on the game socket. Still sanitised and rate limited,
  // but the app uses the /chat namespace so chat never delays game events.
  socket.on('chat:send', (payload, cb) => {
    withRoom(socket, cb, (room, me, session) => {
      const result = acceptChat(room, me, session, payload || {});
      reply(cb, result);
    });
  });

  socket.on('room:leave', (_payload, cb) => {
    const membership = socket.data.membership;
    if (!membership) {
      reply(cb, { ok: true });
      return;
    }
    const room = rooms.get(membership.code);
    socket.data.membership = null;
    socket.leave(membership.code);
    if (room) {
      removePlayer(room, membership.uid, {
        convertToBot: room.status === 'playing',
      });
    }
    reply(cb, { ok: true });
  });

  socket.on('leaderboard:submit', (_payload, cb) => {
    authed(socket, cb, (session) => {
      if (session.guest) {
        fail(cb, 'Guest accounts cannot post leaderboard entries.');
        return;
      }
      fail(cb, 'Leaderboard writes go through the backend, not the game socket.');
    });
  });

  socket.on('disconnect', () => {
    const membership = socket.data.membership;
    socket.data.membership = null;
    if (!membership) return;
    const room = rooms.get(membership.code);
    if (!room) return;
    const me = playerByUid(room, membership.uid);
    if (!me || me.socketId !== socket.id) return;
    markDisconnected(room, membership.uid);
  });
});

// ------------------------------------------------------------------ chat ns

/** Validates and broadcasts a chat message. Shared by both namespaces. */
function acceptChat(room, me, session, data) {
  const cleaned = sanitizeChat(data.text);
  if (!cleaned.ok) return { ok: false, error: cleaned.error };

  const normalized = cleaned.text.toLowerCase();
  const previous = room.lastChat.get(session.uid);
  if (previous && previous.text === normalized) {
    previous.count += 1;
    if (previous.count >= 3) {
      return { ok: false, error: 'You already sent that message three times.' };
    }
  } else {
    room.lastChat.set(session.uid, { text: normalized, count: 1 });
  }

  // Only messages that are actually delivered spend the rate budget, so a
  // rejected message never locks a player out of saying something real.
  const gate = limiter.allow(`${session.uid}:chat`, CHAT_LIMIT, CHAT_WINDOW_MS);
  if (!gate.ok) {
    return { ok: false, error: `Slow down — chat again in ${gate.retryIn}s.` };
  }

  const type = data.type === 'emoji' ? 'emoji' : 'text';
  const message = {
    uid: me.uid,
    name: me.name,
    text: cleaned.text.slice(0, MAX_CHAT),
    ts: now(),
    type,
  };
  pushChat(room, message);
  touch(room);
  return { ok: true, ts: message.ts };
}

chatNs.on('connection', async (socket) => {
  socket.data.session = null;
  try {
    const session = await authenticate(socket, {});
    if (session) attachSession(socket, session);
  } catch (error) {
    console.error('chat handshake failed:', error);
  }
  registerHello(socket);

  socket.on('chat:join', (payload, cb) => {
    authed(socket, cb, (session) => {
      const code = String((payload || {}).code || '').trim().toUpperCase();
      const room = rooms.get(code);
      if (!room) {
        fail(cb, 'That room no longer exists.');
        return;
      }
      const me = playerByUid(room, session.uid);
      if (!me) {
        fail(cb, 'You are not seated in that room.');
        return;
      }
      socket.data.membership = { code, uid: session.uid };
      socket.join(code);
      reply(cb, { ok: true, state: { code, chat: room.chat.slice(-CHAT_HISTORY) } });
    });
  });

  socket.on('chat:send', (payload, cb) => {
    authed(socket, cb, (session) => {
      const membership = socket.data.membership;
      if (!membership) {
        fail(cb, 'Join the room chat first.');
        return;
      }
      const room = rooms.get(membership.code);
      const me = room ? playerByUid(room, session.uid) : null;
      if (!room || !me) {
        fail(cb, 'You are not in that room.');
        return;
      }
      reply(cb, acceptChat(room, me, session, payload || {}));
    });
  });
});

// ------------------------------------------------------------------- clock

setInterval(() => {
  limiter.sweep();
  if (knownUids.size > 5000) {
    // Keep the newest half; old guests simply get a fresh session next time.
    const keys = [...knownUids.keys()].slice(0, knownUids.size - 2500);
    for (const key of keys) knownUids.delete(key);
  }
  const cut = now() - ROOM_TTL_MS;
  for (const room of rooms.values()) {
    if (room.lastActivity < cut) {
      deleteRoom(room);
      continue;
    }
    if (room.status !== 'playing') continue;
    if (!room.turnDeadline) continue;
    if (now() < room.turnDeadline) continue;
    autoAct(room);
  }
}, 1000).unref();

// Resend the full snapshot every 5s so a client can never drift from the
// authoritative state (a lost packet heals itself).
setInterval(() => {
  for (const room of rooms.values()) {
    if (room.status === 'playing' || room.status === 'finished') {
      broadcast(room);
    }
  }
}, SYNC_EVERY_MS).unref();

// -------------------------------------------------------------------- http

app.get('/', (_req, res) => {
  res.json({
    name: 'Ludo Room server',
    status: 'ok',
    auth: FIREBASE_PROJECT_ID ? 'firebase' : 'signed-session',
    rooms: rooms.size,
    players: [...rooms.values()].reduce((n, r) => n + r.players.length, 0),
    turnSeconds: TURN_SECONDS,
  });
});

app.get('/health', (_req, res) => {
  res.json({ ok: true, uptime: process.uptime(), rooms: rooms.size });
});

app.get('/version', (_req, res) => {
  const releaseNotes =
    'Step-by-step goti movement, upgraded 3D dice animation, and automatic connection to the live server.';
  res.json({
    ok: true,
    version: process.env.APP_VERSION || '1.0.1',
    build: Number(process.env.APP_BUILD) || 2,
    minVersion: process.env.APP_MIN_VERSION || '1.0.0',
    downloadUrl:
      process.env.APP_UPDATE_URL ||
      'https://github.com/nik1062/LudoRoom/releases/latest',
    releaseNotes,
    notes: [
      'Step-by-step goti movement along the board path',
      'Upgraded 3D dice animation & tactile feedback',
      'Automatic connection to the live server',
    ],
  });
});

app.get('/rooms/saved', (req, res) => {
  const session = verifySession(
    req.get('x-session-token') || String(req.query.token || ''),
  );
  if (!session) {
    res.status(401).json({ ok: false, error: 'AUTH_REQUIRED' });
    return;
  }
  const list = [...savedRooms.values()]
    .filter(
      (r) =>
        r.hostId === session.uid ||
        (r.leaderboard && r.leaderboard[session.uid]),
    )
    .sort((a, b) => (b.lastActivity || 0) - (a.lastActivity || 0))
    .slice(0, 20)
    .map((r) => ({
      code: r.code,
      playerCount: r.playerCount,
      lastActivity: r.lastActivity,
      playersTracked: Object.keys(r.leaderboard || {}).length,
    }));
  res.json({ ok: true, rooms: list });
});

app.get('/rooms/:code/leaderboard', (req, res) => {
  const session = verifySession(
    req.get('x-session-token') || String(req.query.token || ''),
  );
  if (!session) {
    res.status(401).json({ ok: false, error: 'AUTH_REQUIRED' });
    return;
  }
  const code = String(req.params.code || '').toUpperCase();
  const saved = savedRooms.get(code);
  if (!saved) {
    res.status(404).json({ ok: false, error: 'Saved room not found' });
    return;
  }
  const entries = Object.values(saved.leaderboard || {}).sort(
    (a, b) => b.wins - a.wins || b.games - a.games,
  );
  res.json({ ok: true, code, entries });
});

app.delete('/rooms/saved/:code', (req, res) => {
  const session = verifySession(
    req.get('x-session-token') || String(req.query.token || ''),
  );
  if (!session) {
    res.status(401).json({ ok: false, error: 'AUTH_REQUIRED' });
    return;
  }
  const code = String(req.params.code || '').toUpperCase();
  const saved = savedRooms.get(code);
  if (!saved) {
    res.status(404).json({ ok: false, error: 'Saved room not found' });
    return;
  }
  const allowed =
    saved.hostId === session.uid ||
    (saved.leaderboard && saved.leaderboard[session.uid]);
  if (!allowed) {
    res.status(403).json({ ok: false, error: 'You cannot delete this room.' });
    return;
  }
  savedRooms.delete(code);
  persistSavedRooms();
  res.json({ ok: true });
});

app.get('/rooms/:code', (_req, res) => {
  res.status(401).json({ ok: false, error: 'Room details require a seat.' });
});

/**
 * Move audit. Requires the caller's session token and a seat in the room, so
 * one player cannot read another room's history.
 */
app.get('/rooms/:code/moves', (req, res) => {
  const session = verifySession(
    req.get('x-session-token') || String(req.query.token || ''),
  );
  if (!session) {
    res.status(401).json({ ok: false, error: 'AUTH_REQUIRED' });
    return;
  }
  const code = String(req.params.code || '').toUpperCase();
  const room = rooms.get(code);
  if (!room) {
    res.status(404).json({ ok: false, error: 'Room not found' });
    return;
  }
  if (!playerByUid(room, session.uid)) {
    res.status(403).json({ ok: false, error: 'You are not in that room.' });
    return;
  }
  res.json({ ok: true, moves: readMoveLog(code), live: room.moves });
});

server.listen(PORT, '0.0.0.0', () => {
  console.log(`Ludo Room server listening on http://0.0.0.0:${PORT}`);
  console.log(`Turn length: ${TURN_SECONDS}s · max seats: ${MAX_SEATS}`);
  console.log(
    `Auth: ${FIREBASE_PROJECT_ID ? `Firebase (${FIREBASE_PROJECT_ID})` : 'signed guest sessions'}`,
  );
});

module.exports = { app, server, io, rooms };
