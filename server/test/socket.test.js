'use strict';

// End-to-end socket test: two clients create, join, ready up and start a real
// room against the real server.

process.env.PORT = '0';

const test = require('node:test');
const assert = require('node:assert/strict');
const { io: ioClient } = require('socket.io-client');

const { server } = require('../index');

const sockets = [];

test.after(() => {
  for (const socket of sockets) {
    try {
      socket.close();
    } catch (_) {}
  }
  server.close();
});

function onceListening() {
  return new Promise((resolve) => {
    if (server.listening) {
      resolve();
      return;
    }
    server.once('listening', () => resolve());
  });
}

function connect(port, uid, name, token) {
  const socket = ioClient(`http://127.0.0.1:${port}`, {
    transports: ['websocket'],
    forceNew: true,
    reconnection: false,
    auth: { uid, name, token },
  });
  sockets.push(socket);
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('connect timeout')), 5000);
    socket.once('connect', () => {
      clearTimeout(timer);
      resolve(socket);
    });
    socket.once('connect_error', (error) => {
      clearTimeout(timer);
      reject(error);
    });
  }).then(async (open) => {
    // Every socket must hold a session (signed guest token or Firebase token)
    // before it may send game requests.
    const hello = await send(open, 'session:hello', { uid, name, token });
    assert.equal(hello.ok, true, hello.error);
    open.session = hello;
    return open;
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

function nextUpdate(socket, predicate, label = 'update', timeout = 5000) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      socket.off('room:update', handler);
      reject(new Error(`${label} room:update timeout`));
    }, timeout);
    function handler(state) {
      if (!predicate || predicate(state)) {
        clearTimeout(timer);
        socket.off('room:update', handler);
        resolve(state);
      }
    }
    socket.on('room:update', handler);
  });
}

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

test('two players can play a turn end to end', async () => {
  await onceListening();
  const port = server.address().port;

  const host = await connect(port, 'uid-host', 'Rhea');
  const guest = await connect(port, 'uid-guest', 'Arjun');

  // ---------------------------------------------------------------- create
  const created = await send(host, 'room:create', { name: 'Rhea', playerCount: 2 });
  assert.equal(created.ok, true, created.error);
  assert.equal(created.seat, 0);
  const code = created.state.code;
  assert.equal(code.length, 6);
  assert.equal(created.state.status, 'lobby');
  assert.equal(created.state.players.length, 1);
  assert.equal(created.state.tokens.length, 4);

  // ------------------------------------------------------------------ join
  const hostSawJoin = nextUpdate(host, (s) => s.players.length === 2);
  const joined = await send(guest, 'room:join', { code, name: 'Arjun' });
  assert.equal(joined.ok, true, joined.error);
  assert.equal(joined.seat, 2);
  const afterJoin = await hostSawJoin;
  assert.deepEqual(afterJoin.players.map((p) => p.seat), [0, 2]);

  // A third player cannot take a seat in a 2 player room.
  const third = await connect(port, 'uid-third', 'Maya');
  const rejected = await send(third, 'room:join', { code, name: 'Maya' });
  assert.equal(rejected.ok, false);
  assert.match(rejected.error, /full/i);

  // ------------------------------------------------------------ start guards
  const earlyStart = await send(host, 'room:start', {});
  assert.equal(earlyStart.ok, false);
  assert.match(earlyStart.error, /ready/i);

  const notHostStart = await send(guest, 'room:start', {});
  assert.equal(notHostStart.ok, false);

  // ----------------------------------------------------------- ready + start
  assert.equal((await send(host, 'room:ready', {})).ok, true);
  const guestReady = await send(guest, 'room:ready', {});
  assert.equal(guestReady.ok, true);
  assert.equal(guestReady.state.players.every((p) => p.ready), true);

  const started = await send(host, 'room:start', {});
  assert.equal(started.ok, true, started.error);
  assert.equal(started.state.status, 'playing');
  assert.equal(started.state.turn, 0);
  assert.ok(started.state.turnDeadline > Date.now());

  // --------------------------------------------------------- turn protection
  const wrongTurn = await send(guest, 'game:roll', {});
  assert.equal(wrongTurn.ok, false);
  assert.match(wrongTurn.error, /turn/i);

  const earlyMove = await send(host, 'game:move', { token: 0 });
  assert.equal(earlyMove.ok, false);
  assert.match(earlyMove.error, /roll/i);

  // ------------------------------------------------------------- roll + move
  const rolled = await send(host, 'game:roll', {});
  assert.equal(rolled.ok, true, rolled.error);
  assert.ok(rolled.state.dice >= 1 && rolled.state.dice <= 6);

  if (rolled.state.awaitingMove) {
    for (let token = 0; token < 4; token += 1) {
      const attempt = await send(host, 'game:move', { token });
      if (attempt.ok) break;
    }
  } else {
    // No legal move: the server passes the turn on its own.
    await wait(1200);
  }

  const settled = await send(host, 'room:state', {});
  assert.equal(settled.ok, true);
  assert.equal(settled.state.status, 'playing');
  assert.equal(
    settled.state.players.every((p) => p.connected),
    true,
    'both players should still be connected',
  );

  // ---------------------------------------------------------------- chatting
  const chatSeen = new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('chat timeout')), 5000);
    guest.once('chat:message', (message) => {
      clearTimeout(timer);
      resolve(message);
    });
  });
  const sent = await send(host, 'chat:send', { text: 'good luck!', type: 'text' });
  assert.equal(sent.ok, true);
  const message = await chatSeen;
  assert.equal(message.text, 'good luck!');
  assert.equal(message.uid, 'uid-host');

  // -------------------------------------------------------------- reconnect
  const reconnect = await connect(port, 'uid-guest', 'Arjun', guest.session.token);
  const rejoined = await send(reconnect, 'room:join', { code, name: 'Arjun' });
  assert.equal(rejoined.ok, true, rejoined.error);
  assert.equal(rejoined.seat, 2);

  // ------------------------------------------------------------------- leave
  // Mid-game, a leaver is replaced by a bot so the game can continue.
  const hostSawHandover = nextUpdate(
    host,
    (s) => s.players.some((p) => p.uid === 'uid-guest' && p.bot === true),
    'handover',
  );
  await send(reconnect, 'room:leave', {});
  const afterLeave = await hostSawHandover;
  assert.equal(afterLeave.players.length, 2);
  const takenOver = afterLeave.players.find((p) => p.uid === 'uid-guest');
  assert.equal(takenOver.bot, true);
  assert.equal(takenOver.connected, false);
  assert.equal(afterLeave.players.find((p) => p.uid === 'uid-host').seat, 0);
});

test('bogus room codes are rejected cleanly', async () => {
  await onceListening();
  const port = server.address().port;

  const socket = await connect(port, 'uid-lonely', 'Zara');

  const reply = await send(socket, 'room:join', { code: 'ZZZZZZ', name: 'Zara' });
  assert.equal(reply.ok, false);
  assert.match(reply.error, /no room/i);

  const withoutRoom = await send(socket, 'game:roll', {});
  assert.equal(withoutRoom.ok, false);
  assert.match(withoutRoom.error, /not in a room/i);

  const noChat = await send(socket, 'chat:send', { text: 'hello' });
  assert.equal(noChat.ok, false);
});
