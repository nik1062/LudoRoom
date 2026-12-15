'use strict';

// Proves two "no glitch" promises from SECURITY.md:
//   * the server owns the turn clock and auto-plays a player who stalls;
//   * the full authoritative snapshot is re-broadcast on a timer, so a lost
//     packet heals itself without the client asking.
//
// Both windows are shortened through the environment; production uses 30 s per
// turn and a 5 s sync.

process.env.PORT = '0';
process.env.TURN_SECONDS = '1';
process.env.SYNC_EVERY_MS = '150';

const test = require('node:test');
const assert = require('node:assert/strict');
const { io: ioClient } = require('socket.io-client');

const { server, rooms } = require('../index');

const sockets = [];

test.after(() => {
  for (const socket of sockets) {
    try {
      socket.close();
    } catch (_) {}
  }
  server.close();
});

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

function listening() {
  return new Promise((resolve) => {
    if (server.listening) resolve();
    else server.once('listening', resolve);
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

async function connect(uid, name) {
  const port = server.address().port;
  const socket = ioClient(`http://127.0.0.1:${port}`, {
    transports: ['websocket'],
    forceNew: true,
    reconnection: false,
    auth: { uid, name },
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
  const hello = await send(socket, 'session:hello', { uid, name });
  socket.session = hello;
  return socket;
}

async function playingRoom(tag) {
  const host = await connect(`uid-timer-h-${tag}`, 'Rhea');
  const created = await send(host, 'room:create', { name: 'Rhea', playerCount: 2 });
  assert.equal(created.ok, true, created.error);

  const guest = await connect(`uid-timer-g-${tag}`, 'Arjun');
  const joined = await send(guest, 'room:join', {
    code: created.state.code,
    name: 'Arjun',
  });
  assert.equal(joined.ok, true, joined.error);

  await send(host, 'room:ready', {});
  await send(guest, 'room:ready', {});
  const started = await send(host, 'room:start', {});
  assert.equal(started.ok, true, started.error);
  return { code: created.state.code, host, guest, state: started.state };
}

test('the server auto-plays a player who runs out of time', { timeout: 15_000 }, async () => {
  await listening();
  const room = await playingRoom('1');
  const startState = await send(room.host, 'room:state', {});
  const startTurn = startState.state.turn;
  const startVersion = startState.state.version;

  const updates = [];
  room.host.on('room:update', (state) => updates.push(state));

  // Nobody touches the dice. Every TURN_SECONDS the server rolls or moves for
  // the stalled seat and passes the turn on.
  await wait(3200);

  const live = (await send(room.host, 'room:state', {})).state;
  assert.ok(live.version > startVersion, 'the game must keep advancing');
  assert.notEqual(live.turn, startTurn, 'the stalled turn must be skipped');

  const serverRoom = rooms.get(room.code);
  assert.ok(serverRoom, 'the room must exist on the server');
  const timedOut = serverRoom.moves.some(
    (entry) => typeof entry === 'string' && entry.includes('Time up'),
  ) || updates.some((u) =>
    (u.chat || []).some((m) => m.type === 'system' && m.text.includes('Time up')),
  );
  assert.ok(timedOut, 'a time-up system message must be broadcast');
  assert.ok(rooms.has(room.code), 'the room must still exist');
});

test('the server re-broadcasts the full state on its own', { timeout: 15_000 }, async () => {
  await listening();
  const room = await playingRoom('2');

  const snapshots = [];
  room.guest.on('room:update', (state) => snapshots.push(state));

  // Client does nothing at all: the timer alone must push state.
  await wait(500);
  assert.ok(snapshots.length >= 2, `expected periodic snapshots, got ${snapshots.length}`);
  const last = snapshots[snapshots.length - 1];
  for (const key of ['code', 'players', 'tokens', 'turn', 'dice', 'version', 'turnDeadline']) {
    assert.ok(key in last, `snapshot must carry ${key}`);
  }
  assert.equal(last.players.length, 2);
  assert.equal(last.tokens.length, 4, 'all four home lanes are always present');
});
