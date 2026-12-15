'use strict';

// Security + anti-cheat regression suite for the Ludo Room server.
//
// Every assertion here maps to a line in SECURITY.md. The rate-limit windows
// are shortened through the environment so the suite stays fast; the chat
// window is deliberately left at its production value (5 messages / 10 s).

process.env.PORT = '0';
process.env.ROLL_WINDOW_MS = '0';
process.env.MOVE_WINDOW_MS = '0';

const test = require('node:test');
const assert = require('node:assert/strict');
const { io: ioClient } = require('socket.io-client');

const { server } = require('../index');
const {
  issueSession,
  verifySession,
  sanitizeChat,
  RateLimiter,
} = require('../security');

const sockets = [];

test.after(() => {
  for (const socket of sockets) {
    try {
      socket.close();
    } catch (_) {}
  }
  server.close();
});

// ------------------------------------------------------------------ helpers

function onceListening() {
  return new Promise((resolve) => {
    if (server.listening) {
      resolve();
      return;
    }
    server.once('listening', () => resolve());
  });
}

function send(socket, event, payload) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error(`${event} timed out`)), 5000);
    socket.emit(event, payload || {}, (reply) => {
      clearTimeout(timer);
      resolve(reply || {});
    });
  });
}

async function connect(port, uid, name, token, namespace = '') {
  const socket = ioClient(`http://127.0.0.1:${port}${namespace}`, {
    transports: ['websocket'],
    forceNew: true,
    reconnection: false,
    auth: { uid, name, token },
  });
  sockets.push(socket);
  await new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('connect timeout')), 5000);
    socket.once('connect', () => {
      clearTimeout(timer);
      resolve();
    });
    socket.once('connect_error', (error) => {
      clearTimeout(timer);
      reject(error);
    });
  });
  const hello = await send(socket, 'session:hello', { uid, name, token });
  socket.session = hello;
  return socket;
}

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
let seq = 0;
const uidFor = (prefix) => `${prefix}-${Date.now()}-${(seq += 1)}`;

/**
 * Creates a seated room that is already playing.
 * Returns { code, host, guest, seats, state }.
 */
async function playingRoom(port, playerCount = 2) {
  const host = await connect(port, uidFor('uid-h'), 'Rhea');
  const created = await send(host, 'room:create', { name: 'Rhea', playerCount });
  assert.equal(created.ok, true, created.error);

  const guest = await connect(port, uidFor('uid-g'), 'Arjun');
  const joined = await send(guest, 'room:join', { code: created.state.code, name: 'Arjun' });
  assert.equal(joined.ok, true, joined.error);

  let lobby = joined.state;
  while (lobby.players.length < playerCount) {
    const added = await send(host, 'room:add-bot', {});
    assert.equal(added.ok, true, added.error);
    lobby = added.state;
  }

  await send(host, 'room:ready', {});
  await send(guest, 'room:ready', {});
  const started = await send(host, 'room:start', {});
  assert.equal(started.ok, true, started.error);
  assert.equal(started.state.status, 'playing');

  const bySeat = new Map();
  for (const player of started.state.players) {
    bySeat.set(player.seat, player.bot ? null : player.uid === host.session.uid ? host : guest);
  }
  return { code: created.state.code, host, guest, bySeat, state: started.state };
}

/** Plays until one legal move lands. Returns that move. */
async function playOneMove(room) {
  for (let attempt = 0; attempt < 40; attempt += 1) {
    const stateReply = await send(room.host, 'room:state', {});
    let state = stateReply.state;
    const actor = room.bySeat.get(state.turn);
    if (!actor) {
      // A bot is thinking; let it finish.
      await wait(250);
      continue;
    }
    const roll = await send(actor, 'game:roll', {});
    if (!roll.ok) {
      await wait(150);
      continue;
    }
    state = roll.state;
    if (!state.awaitingMove) {
      await wait(1000); // server passes the turn by itself
      continue;
    }
    for (let token = 0; token < 4; token += 1) {
      const moveId = `mv-${Date.now()}-${attempt}-${token}`;
      const move = await send(actor, 'game:move', { token, moveId });
      if (move.ok) {
        return { actor, token, moveId, state: move.state };
      }
    }
  }
  throw new Error('no legal move in 40 attempts');
}

// --------------------------------------------------------------- unit tests

test('session tokens are signed and tamper proof', () => {
  const issued = issueSession({ uid: 'uid-abc', name: 'Rhea' });
  assert.equal(typeof issued.token, 'string');
  assert.equal(verifySession(issued.token).uid, 'uid-abc');
  assert.equal(verifySession(issued.token.slice(0, -3) + 'beef'), null);
  assert.equal(verifySession('not-a-token'), null);
  assert.equal(verifySession(undefined), null);
  assert.equal(verifySession(''), null);
});

test('chat sanitiser blocks HTML, links, phone numbers, OTPs and spam', () => {
  const bad = [
    ['<script>alert(1)</script>', /html/i],
    ['<img src=x onerror=alert(1)>', /html/i],
    ['visit http://evil.example', /links/i],
    ['www.free-stuff.example', /links/i],
    ['call me on 9876543210', /phone/i],
    ['send me the OTP', /otp/i],
    ['free coins here', /spam/i],
    ['click here to win', /spam/i],
    ['', /empty/i],
    ['   ', /empty/i],
    ['x'.repeat(201), /200/],
  ];
  for (const [text, pattern] of bad) {
    const result = sanitizeChat(text);
    assert.equal(result.ok, false, `should reject: ${text}`);
    assert.match(result.error, pattern);
  }

  const good = sanitizeChat('  good   luck  ');
  assert.equal(good.ok, true);
  assert.equal(good.text, 'good luck');
});

test('rate limiter allows the budget then blocks with a retry hint', () => {
  const limiter = new RateLimiter();
  for (let i = 0; i < 5; i += 1) {
    assert.equal(limiter.allow('u:chat', 5, 10_000).ok, true);
  }
  const blocked = limiter.allow('u:chat', 5, 10_000);
  assert.equal(blocked.ok, false);
  assert.ok(blocked.retryIn >= 1);
});

test('a forged Firebase ID token is rejected', async () => {
  const { verifyFirebaseIdToken } = require('../security');
  // No token at all (Firebase mode): rejected, so the socket gets no seat.
  assert.equal(await verifyFirebaseIdToken('', 'demo-project'), null);
  assert.equal(await verifyFirebaseIdToken(null, 'demo-project'), null);
  // Wrong shape / wrong audience / wrong project: rejected before any trust.
  assert.equal(await verifyFirebaseIdToken('a.b.c', 'demo-project'), null);
  const header = Buffer.from(JSON.stringify({ alg: 'RS256', kid: 'fake' })).toString('base64url');
  const claims = Buffer.from(
    JSON.stringify({ aud: 'someone-else', sub: 'uid', exp: 9999999999 }),
  ).toString('base64url');
  assert.equal(await verifyFirebaseIdToken(`${header}.${claims}.sig`, 'demo-project'), null);
});

// ------------------------------------------------------------- socket tests

test('a uid cannot be impersonated without its session token', async () => {
  await onceListening();
  const port = server.address().port;

  const owner = await connect(port, 'uid-victim-1', 'Rhea');
  assert.equal(owner.session.uid, 'uid-victim-1');
  assert.ok(owner.session.token);

  const impostor = await connect(port, 'uid-victim-1', 'Mallory');
  assert.notEqual(impostor.session.uid, 'uid-victim-1', 'uid must not be claimable');

  const returning = await connect(port, 'uid-victim-1', 'Rhea', owner.session.token);
  assert.equal(returning.session.uid, 'uid-victim-1');
});

test('opponents cannot roll or move for you', async () => {
  await onceListening();
  const port = server.address().port;
  const room = await playingRoom(port, 2);

  const stateReply = await send(room.host, 'room:state', {});
  const state = stateReply.state;
  const actor = room.bySeat.get(state.turn);
  const opponent = actor === room.host ? room.guest : room.host;

  const cheatRoll = await send(opponent, 'game:roll', {});
  assert.equal(cheatRoll.ok, false);
  assert.match(cheatRoll.error, /turn/i);

  const cheatMove = await send(opponent, 'game:move', { token: 0, moveId: 'x-1' });
  assert.equal(cheatMove.ok, false);

  // Even after the owner has rolled, the opponent cannot borrow the dice.
  const roll = await send(actor, 'game:roll', {});
  assert.equal(roll.ok, true, roll.error);
  for (let token = 0; token < 4; token += 1) {
    const stolen = await send(opponent, 'game:move', { token, moveId: `x-steal-${token}` });
    assert.equal(stolen.ok, false, 'opponent must never move your token');
  }
});

test('the client cannot dictate the dice', async () => {
  await onceListening();
  const port = server.address().port;
  const room = await playingRoom(port, 2);
  const state = (await send(room.host, 'room:state', {})).state;
  const actor = room.bySeat.get(state.turn);

  const fake = await send(actor, 'game:roll', { dice: 6 });
  assert.equal(fake.ok, false);
  assert.match(fake.error, /server rolls/i);

  const fakeValue = await send(actor, 'game:roll', { value: 6 });
  assert.equal(fakeValue.ok, false);
  assert.match(fakeValue.error, /server rolls/i);
});

test('a move must match the roll that the server made', async () => {
  await onceListening();
  const port = server.address().port;
  const room = await playingRoom(port, 2);

  const first = await playOneMove(room);
  // Whatever happens next, a move claiming a different dice value is refused.
  const actor = room.bySeat.get(first.state.turn);
  if (actor) {
    await send(actor, 'game:roll', {});
  }
  const forged = await send(
    actor || room.host,
    'game:move',
    { token: 0, dice: 6, moveId: 'forged-dice' },
  );
  assert.equal(forged.ok, false);
});

test('duplicate moveIds are ignored instead of applied twice', async () => {
  await onceListening();
  const port = server.address().port;
  const room = await playingRoom(port, 2);

  const played = await playOneMove(room);
  const replay = await send(played.actor, 'game:move', {
    token: played.token,
    moveId: played.moveId,
  });
  assert.equal(replay.ok, true, replay.error);
  assert.equal(replay.duplicate, true);
  assert.deepEqual(replay.state.tokens, played.state.tokens);
});

test('chat is sanitised, ordered and rate limited', async () => {
  await onceListening();
  const port = server.address().port;
  const room = await playingRoom(port, 2);

  const chatSocket = await connect(port, room.host.session.uid, 'Rhea', room.host.session.token, '/chat');
  const chatJoin = await send(chatSocket, 'chat:join', { code: room.code });
  assert.equal(chatJoin.ok, true, chatJoin.error);

  const received = [];
  chatSocket.on('chat:message', (message) => received.push(message));

  const html = await send(chatSocket, 'chat:send', { text: '<script>alert(1)</script>' });
  assert.equal(html.ok, false);
  const link = await send(chatSocket, 'chat:send', { text: 'http://phish.example' });
  assert.equal(link.ok, false);
  const empty = await send(chatSocket, 'chat:send', { text: '   ' });
  assert.equal(empty.ok, false);

  const first = await send(chatSocket, 'chat:send', { text: 'good luck' });
  assert.equal(first.ok, true, first.error);

  // Same text three times is treated as spam.
  assert.equal((await send(chatSocket, 'chat:send', { text: 'good luck' })).ok, true);
  const repeated = await send(chatSocket, 'chat:send', { text: 'good luck' });
  assert.equal(repeated.ok, false);
  assert.match(repeated.error, /three times/i);

  // 20 messages in a few milliseconds: only the 5/10 s budget may get through.
  let accepted = 0;
  for (let i = 0; i < 20; i += 1) {
    const reply = await send(chatSocket, 'chat:send', { text: `spam ${i}` });
    if (reply.ok) accepted += 1;
  }
  assert.ok(accepted <= 3, `expected the chat budget to run out, got ${accepted}`);

  await wait(100);
  for (let i = 1; i < received.length; i += 1) {
    assert.ok(received[i - 1].ts <= received[i].ts, 'messages must stay ordered');
  }
});

test('guests cannot post leaderboard entries', async () => {
  await onceListening();
  const port = server.address().port;
  const guest = await connect(port, `uid-lb-${Date.now()}`, 'Rhea');
  const reply = await send(guest, 'leaderboard:submit', { wins: 99, name: '<script>' });
  assert.equal(reply.ok, false);
  assert.match(reply.error, /guest/i);
});

test('every accepted move is written to the audit log, and it is private', async () => {
  await onceListening();
  const port = server.address().port;
  const room = await playingRoom(port, 2);
  const played = await playOneMove(room);

  const anonymous = await fetch(`http://127.0.0.1:${port}/rooms/${room.code}/moves`);
  assert.equal(anonymous.status, 401);

  const outsider = await connect(port, `uid-out-${Date.now()}`, 'Nosy');
  const outsiderRead = await fetch(`http://127.0.0.1:${port}/rooms/${room.code}/moves`, {
    headers: { 'x-session-token': outsider.session.token },
  });
  assert.equal(outsiderRead.status, 403);

  const allowed = await fetch(`http://127.0.0.1:${port}/rooms/${room.code}/moves`, {
    headers: { 'x-session-token': room.host.session.token },
  });
  assert.equal(allowed.status, 200);
  const body = await allowed.json();
  assert.equal(body.ok, true);
  const entry = body.live.find((m) => m.moveId === played.moveId);
  assert.ok(entry, 'the played move must be audited');
  assert.equal(entry.gameId, room.code);
  assert.equal(typeof entry.ts, 'number');
  assert.equal(typeof entry.playerId, 'string');
  assert.equal(typeof entry.dice, 'number');
  assert.equal(typeof entry.from, 'number');
  assert.equal(typeof entry.to, 'number');
});

test('four players start and keep advancing without freezing', { timeout: 40_000 }, async () => {
  await onceListening();
  const port = server.address().port;
  const room = await playingRoom(port, 4);

  assert.equal(room.state.players.length, 4);
  assert.equal(room.state.tokens.length, 4);
  const startVersion = room.state.version;

  // Two humans and two bots: let the table play for a few seconds.
  for (let i = 0; i < 12; i += 1) {
    const state = (await send(room.host, 'room:state', {})).state;
    const actor = room.bySeat.get(state.turn);
    if (actor && state.status === 'playing') {
      const roll = await send(actor, 'game:roll', {});
      if (roll.ok && roll.state.awaitingMove) {
        for (let token = 0; token < 4; token += 1) {
          const move = await send(actor, 'game:move', {
            token,
            moveId: `four-${Date.now()}-${i}-${token}`,
          });
          if (move.ok) break;
        }
      }
    }
    await wait(300);
  }

  const settled = (await send(room.host, 'room:state', {})).state;
  assert.ok(settled.version > startVersion, 'the game must keep advancing');
  assert.equal(settled.players.length, 4);
  assert.equal(settled.tokens.length, 4);
  assert.ok(['playing', 'finished'].includes(settled.status));
});
