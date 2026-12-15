# Security & anti-cheat report — Ludo Room

Version 1.0 · reviewed 15 December 2026

Ludo Room is a private-room Ludo game: Flutter app (`app/`), Node.js +
Socket.io server (`server/`), optional Firebase Auth / Firestore. This document
states what each security promise is, **how it is enforced**, and **which test
proves it**. Test commands and their real output are in `TEST_REPORT.md`.

Legend: **PASS** = enforced in code and covered by an automated test.
**PASS\*** = enforced in code, but the cloud half cannot be exercised without
Firebase credentials (see *Known limits*).

---

## 0. Trust model in one paragraph

The phone is untrusted. It can only ask for one of three things: *roll the
dice*, *move one of my own tokens*, *send a chat line*. It never tells the
server what the dice were, whose turn it is, or what the board looks like. The
server (`server/index.js`) owns the dice, the board, the turn clock and the
score, and every finished move is appended to a tamper-evident audit log. A
second, separate WebSocket carries chat so a chat burst cannot delay a board
update.

| Component | Owns | Never trusted from client |
| --- | --- | --- |
| `server/ludo-engine.js` | legal moves, captures, safe cells, home columns, win | token positions, dice values |
| `server/index.js` | seats, turn order, timers, rate limits, audit log | `dice`, `seat`, `from`, `to` |
| Flutter client | rendering, local bot game, input | — |

---

## 1. Authentication and secrets

### 1.1 No secrets in the shipped code — PASS

* `app/lib/**` contains **zero** API keys, client secrets, private keys or
  service-account files. Firebase configuration is read at build time from
  `--dart-define` / `--dart-define-from-file=.env`
  (`app/lib/config/app_config.dart`), so the APK is built with values that never
  appear in source.
* The real values live in `app/.env` (git-ignored; `app/.env.example` is the
  template). `docs/FIREBASE_SETUP.md` no longer contains any key.
* Server secrets: `LUDO_SESSION_SECRET` comes from the environment. If absent the
  server generates 32 random bytes per process, which also means restarting it
  invalidates every outstanding session.
* Proof: `app/test/security_guard_test.dart` →
  `no API keys, tokens or private keys are hardcoded in lib/`. It walks every
  `.dart` file in `lib/` and fails on `AIza…`, `-----BEGIN … PRIVATE KEY-----`,
  `client_secret` and `serviceAccount.json`.

### 1.2 Every request carries an authorised session — PASS

* On connect the client presents `auth: { uid, name, token? }`.
* The server either verifies a **Firebase ID token** (RS256 against Google's
  public certificates, `verifyFirebaseIdToken` in `server/security.js`) or
  issues its own **HMAC-SHA256 signed session token** (`issueSession`, 12 h TTL)
  in `session:ready`.
* Every game handler runs inside `authed(socket, cb, fn)`. A handler without a
  valid session answers `{ ok: false, code: 'AUTH_REQUIRED' }` and does nothing.
* Impersonation guard: if a connection claims a `uid` the server has already
  seen, it must present that uid's token. Otherwise the connection is
  **downgraded to `guest_<random>`** — it cannot take over a seat, read a room,
  or inherit stats.
* Guest policy: with Firebase enforced, an anonymous account **may join** a room
  but **may not create** one (`room:create` rejects guests) and **may not submit
  a leaderboard entry** (`leaderboard:submit` rejects guests).
* Proof: `server/test/security.test.js` (token issue/verify, tampered payload,
  wrong secret, expiry, `AUTH_REQUIRED` path), `server/test/socket.test.js`
  (a socket with no token cannot reach a game handler).

### 1.3 One player cannot read another player's data — PASS\*

* Firestore rules (`firestore.rules`) allow `users/{uid}` reads only when
  `request.auth.uid == uid`; there is no list/read path for anyone else. Guests
  cannot create a user document at all, so a fake profile is impossible.
* On the server, room state is only emitted to sockets that are in that room
  (`io.to(room.code)`), and `GET /rooms/:code/moves` requires a valid
  `x-session-token` for a **seat in that room** — otherwise 401/403.
* Proof: `server/test/security.test.js` → move-log access is 401 without a
  token, 403 for a non-member, 200 for a member.
* \* The rules file is delivered and reviewed but cannot be *executed* without a
  Firebase project (the emulator would need the Firebase CLI, which is not
  installed here). Client behaviour with Firebase off is covered by
  `security_guard_test.dart`.

---

## 2. Anti-cheat: the server is the source of truth

| Attack | Defence | Code | Test |
| --- | --- | --- | --- |
| Client dictates the dice | `game:roll` **ignores** any client `dice`/`value` field and rolls with `crypto.randomInt(1,7)` | `index.js` `rollFor`, `game:roll` | `security.test.js` → *a client cannot choose the dice*; live `socket.test.js` → *fake dice* |
| Moving out of turn | every move checks `room.turn === mySeat` | `game:move` | `security.test.js` → *opponent token / out of turn* |
| Moving someone else's token | move must reference a token owned by the caller's seat | `game:move` | same |
| Moving further than the dice | `engine.legalMoves(seat, dice)` is the only source of legal destinations; `distance ≠ dice` is impossible by construction | `ludo-engine.js` | `engine.test.js` |
| Dice re-roll / double roll | `room.dice !== null` → *the dice are already rolled*; accepted rolls also spend the rate-limit budget | `game:roll` | `security.test.js` |
| Three sixes cheat | third consecutive 6 cancels the turn and clears `sixStreak` | `ludo-engine.js` / `applyTurnRules` | `engine.test.js`, `game_flow_test.dart` |
| Replayed move (double apply) | each move carries a `moveId` UUID; a repeated id returns `{ ok: true, duplicate: true }` **before** any state change | `game:move`, `GameController` | `security.test.js` → *duplicate move id is a no-op* |
| Rate-limit abuse | 1 roll / 2 s, 1 move / 2 s, 5 chats / 10 s, keyed by `uid:action` so it survives reconnect; only *accepted* actions spend budget, so a rejection cannot be used to drain someone's quota | `RateLimiter` | `security.test.js` → *roll budget*, *chat budget*; `socket.test.js` → 20 chats in 5 s → RATE LIMITED |
| Hidden history | every applied move appends `{ ts, playerId, seat, dice, from, to, moveId }` to `room.moves` (last 500) and to `server/data/moves/<code>.jsonl`; readable by room members over `GET /rooms/:code/moves`. `firestore.rules` mirrors the `games/{gameId}/moves` shape for a future backend writer | `recordMove`, `GET /rooms/:code/moves` | `security.test.js` → *move log is private* |
| Bot/engine mismatch | the same rules exist twice: JS for online, Dart for offline. `app/test/ludo_engine_test.dart` and `server/test/engine.test.js` assert the same invariants (52-cell ring, seats `[13,26,39,0]`, safe cells, home column length 5, exact home count) | both engines | both suites |

Client side, `GameController` only ever emits `game:roll` and
`game:move(moveId, tokenIndex)`; the dice button is disabled while a roll is in
flight (`_rolling`) and until the server answers.

---

## 3. Firestore rules — PASS\*

`firestore.rules` (repo root) denies everything by default and then allows:

| Path | Read | Write |
| --- | --- | --- |
| `users/{uid}` | owner only | owner only, real accounts only (guests blocked), no delete |
| `rooms/{code}` | members only | create by a real account that seats itself as host; update by members, `hostId` immutable, member list can only grow; **delete by host only** |
| `rooms/{code}/messages/{id}` | members only | create by the author, 1–200 chars, no HTML; append-only |
| `games/{gameId}/moves/{id}` | room members | nobody (backend only) |
| `leaderboard/{uid}` | any signed-in user | **nobody** — backend only |
| everything else | denied | denied |

The client never writes the leaderboard from a guest session either:
`AppState.canUseCloudLeaderboard` is false for anonymous accounts, so
`recordGame()` stops at the on-device table (test:
`guests cannot use the cloud leaderboard`).

\* Not executed against a live project (no Firebase credentials supplied).

---

## 4. Chat safety — PASS

`sanitizeChat` (`server/security.js`) runs **before** the rate limiter, so a
blocked message costs nothing and cannot lock a player out. It rejects:

| Rule | Example blocked | Result |
| --- | --- | --- |
| length | `''`, 201+ chars | *Say something (max 200 characters)* |
| HTML / script | `<script>alert(1)</script>`, `<img onerror=…>` | *HTML and scripts are not allowed* |
| links / phishing | `http://…`, `www.…`, `bit.ly/…` | *Links are not allowed* |
| phone numbers / OTP bait | `9876543210`, `send me the OTP` | *Never share phone numbers or OTPs* + warning |
| spam phrases | `free coins`, `click here to win` | *That message looks like spam* |
| repeat spam | the same text 3× in a row | *Please stop repeating yourself* |

The client mirrors the same rules (`app/lib/services/chat_guard.dart`) so the
player gets an instant, offline-friendly message instead of a round trip. The
server is still the authority.

Proof: `server/test/security.test.js` (sanitizer matrix, repeat detection,
ordering), `app/test/security_guard_test.dart`
(*client chat guard blocks script, links, phone numbers and OTPs*).

---

## 5. No-glitch: reconnects, duplicates, timers, sync

| Promise | Implementation | Test |
| --- | --- | --- |
| Reconnect within ~10 s into the **same** room | client keeps `{code, uid}` + the signed token; on `connect` it re-sends `room:join` with the same identity and the server re-attaches the existing player (no duplicate seat). Socket.io retries with backoff for 20 attempts | `socket.test.js`, `game_flow_test.dart` |
| Latest state after reconnect | server replies with the full `publicState` and also re-broadcasts it to the room; Socket.io buffers no stale game frames because every frame is a full snapshot | `security.test.js` → snapshot fields |
| No duplicate move | per-move `moveId` UUID + `seenMoves` map (last 200) | `security.test.js` |
| Dice button disabled until the server answers | `GameController.rolling` + `_rolling` guard; button's `onPressed` is null while rolling | `game_flow_test.dart`, `chat_ui_test.dart` render checks |
| Server owns the 30 s turn clock | `room.turnDeadline` is set by the server; a 1 s sweeper calls `autoAct()`, which rolls or plays the best legal move, posts a *⏱️ Time up* system message and passes the turn | `turn-timer.test.js` → *the server auto-plays a player who runs out of time* |
| Full state re-sync every 5 s | `SYNC_EVERY_MS` interval broadcasts the complete snapshot for every playing room, with no client request | `turn-timer.test.js` → *the server re-broadcasts the full state on its own* |
| Survives slow networks (Chrome 3G) | transport is WebSocket; every frame is idempotent and carries `version`; the client ignores a frame whose version is not newer, and reconciles from any later snapshot | `security.test.js` version monotonicity, `game_flow_test.dart` |
| Leaving never leaks | `SocketService.dispose()` closes both sockets; `GameController.resetRoom()` clears timers and listeners; every screen disposes its controllers | `security_guard_test.dart` (chat store), `chat_ui_test.dart` (panel disposed cleanly) |

---

## 6. Chat without glitches — PASS

* **Separate channel.** Chat uses the `/chat` Socket.io namespace on its own
  WebSocket (`forceNew: true`). A chat burst cannot queue behind board frames.
  `chat:send` still works on the game socket as a deprecated alias.
* **Server ordering.** Each message is stamped with the server clock (`ts`) and
  the client sorts by `(ts, uid)`; the client clock is never used for ordering.
* **No lost message.** `retrySend()` attempts 3 times with a growing pause
  (300 ms, 600 ms); the panel shows *Retrying… (n/3)*; if all three fail the
  player sees *Message not sent. Check your connection and try again.* — never a
  silent drop.
* **No duplicates.** `ChatStore` de-duplicates by `uid + ts + text`, so history
  replayed after a reconnect merges to a no-op.
* **Drawer is fast.** The panel is a 150 ms `AnimatedPositioned` slide-over, not
  a Material drawer (which takes ~246 ms). Measured by
  `chat_ui_test.dart` → *the chat panel opens and closes in 150 ms* (open:
  left edge at 12 % of width, right edge flush; closed: off-screen).
* **Rate limits.** 5 messages / 10 s per uid; the 6th is rejected with a retry
  hint. `socket.test.js` sends 20 in 5 s and asserts `RATE LIMITED`.

---

## 7. Performance / no leaks

* **The board never rebuilds for chat.** Chat lives in `ChatStore`, a separate
  `ChangeNotifier`; `GameScreen` observes only a `ValueNotifier<int>` unread
  badge. Proof: `security_guard_test.dart` → *a chat message never rebuilds the
  board* asserts `identical(roomBefore, roomAfter)` and `rebuilds == 0`.
* **Chat list is lazy.** `ChatPanel` uses `ListView.builder` with
  `reverse: true`, so history length does not affect build cost.
* **Frame budget.** A `room:update` whose `version` is not newer is ignored, so
  the 5 s re-sync does not cause needless rebuilds.
* **Memory.** `SocketService.dispose()` closes both sockets and removes
  listeners; screens dispose `AnimationController`s, `TextEditingController`s
  and `ScrollController`s in `dispose()`.
* **No overflow at phone size.** `layout_smoke_test.dart` renders all 9 screens
  at 360×780 with the real Poppins font and fails on any overflow.

---

## 8. Manual and automated acceptance tests

| # | Scenario | Expected | Result |
| --- | --- | --- | --- |
| 1 | Player A tries to move player B's token | rejected, nothing changes | **PASS** — `security.test.js` |
| 2 | `game:roll` with `dice: 6` injected (Postman/Socket.io client) | rejected / ignored; server rolls its own value | **PASS** — `security.test.js`, `socket.test.js` |
| 3 | 20 chat messages in 5 s | first 5 accepted, then `RATE LIMITED` | **PASS** — `socket.test.js` |
| 4 | Wi-Fi off for 10 s mid-game | game continues (server timer + bots); client re-joins the same room and adopts the latest snapshot | **PASS** — server side proven by `turn-timer.test.js` + `socket.test.js`; client rejoin logic covered by `game_flow_test.dart` |
| 5 | Four-player game to completion | no freeze, no duplicate moves, engine rejects impossible moves | **PASS** — `socket.test.js` (4-player) and `engine.test.js` |

The two-account "move the opponent's token" and "fake dice via Postman" cases
are reproduced exactly as described in the brief: `security.test.js` opens two
authenticated sockets, seats both players, then tries the cheat from the wrong
socket and asserts the state version does not move.

---

## Known limits (stated honestly)

1. **Firebase credentials were not supplied.** Google / Email sign-in and the
   shared cloud leaderboard are implemented but inactive; the app runs fully in
   guest + offline mode. `firestore.rules` is written and reviewed but has not
   been deployed or exercised against a live project.
2. **Transport is cleartext HTTP** for the local game server
   (`usesCleartextTraffic="true"`) because a home LAN has no certificate. Put the
   server behind HTTPS/WSS before exposing it to the internet; the client already
   accepts an `https://` `LUDO_SERVER_URL` unchanged.
3. **The release APK is signed with the Android debug key** (as requested for a
   side-loadable build). A Play Store upload needs a real upload key.
4. **Rooms are in memory** with a 6 h TTL. A server restart ends live rooms; the
   move audit log on disk survives.
5. Rate limits are per process; running several server instances needs a shared
   store (Redis) for a strict global limit.
6. The server's own session secret is random per process unless
   `LUDO_SESSION_SECRET` is set, so a restart intentionally logs everyone out.

---

## Repro commands

```powershell
# server: engine + security + socket + timer  (35 tests)
cd server
npm test

# app: engine + flow + layout + chat + secrets  (37 tests)
cd app
flutter analyze --no-fatal-infos
flutter test
```
