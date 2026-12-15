# Ludo Room — game server

Authoritative [Socket.io](https://socket.io) server for **online** rooms of the
Ludo Room app. It keeps every room in memory, owns the dice, validates every
move with the same rules as the Flutter app, and pushes a full room snapshot
after each change.

No Firebase, no database, no accounts database: a player's identity (`uid`,
`name`) travels in the Socket.io handshake. Rooms are private and only joinable
with a 6-character code.

## Run it

```powershell
cd server
npm install
npm start          # http://0.0.0.0:4000
```

Configuration lives in `.env` (see `.env.example`):

| Variable | Default | Meaning |
| --- | --- | --- |
| `PORT` | `4000` | Listen port. Must match the URL in the app. |
| `TURN_SECONDS` | `30` | Turn clock; the server auto-plays when it runs out. |
| `SOCKET_CORS_ORIGIN` | `*` | Allowed browser origin for web builds. |

## Point the app at it

| Where the app runs | Server URL to use |
| --- | --- |
| Android emulator | `http://10.0.2.2:4000` (the default) |
| Real phone on the same Wi-Fi | `http://<your-PC-LAN-IP>:4000`, e.g. `http://192.168.1.7:4000` |
| Web / desktop | `http://localhost:4000` |

You can change the URL inside the app (Home → Settings → Server) and press
**Test connection**. On Windows, allow Node.js through the firewall for private
networks, otherwise phones cannot reach the server.

## Tests

```powershell
npm test           # node --test: engine rules + a real two-client game
```

* `test/engine.test.js` — pure rules: opening, ring movement, captures, safe
  cells, home column, overshoot, winning, ranking.
* `test/socket.test.js` — boots the real server on an ephemeral port, connects
  two Socket.io clients, creates/joins/readies/starts a room, rolls, moves,
  chats, reconnects and leaves.

## Protocol

Every client event is acknowledged with `{ ok, state?, seat?, error? }`.

Client → server: `room:create`, `room:join`, `room:state`, `room:ready`,
`room:add-bot`, `room:start`, `game:roll`, `game:move`, `game:rematch`,
`chat:send`, `room:leave`.

Server → client: `room:update` (full snapshot), `chat:message`, `server:error`.

The snapshot shape matches `app/lib/models/room_state.dart` exactly, so the
Flutter UI renders offline and online games with the same widgets.

## HTTP helpers

| Route | Purpose |
| --- | --- |
| `GET /` | Server info: room count, players, turn length. |
| `GET /health` | `{ ok: true, uptime, rooms }` for uptime checks. |
| `GET /rooms/:code` | Read-only snapshot of one room (debugging). |

## Behaviour worth knowing

* **Disconnects** — a player who drops mid-game keeps their seat for 30 s. After
  that a bot finishes the game for them, so nobody gets stuck.
* **Leaving** — leaving mid-game hands the seat to a bot; leaving in the lobby
  frees the seat.
* **Turn clock** — when the timer expires the server auto-plays the current
  turn (single legal move, best bot move, or a roll).
* **Three sixes** — the turn is cancelled and play passes on.
* **Empty rooms** — deleted after 6 hours of inactivity or as soon as the last
  player leaves.
