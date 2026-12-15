# Ludo Room 🎲

A private Ludo game for you and your friends. Create a room, share the 6-letter
code, play. Four seats, live moves, unlimited rematches. No matchmaking, no
coins, no ads.

Built as a Flutter app + an authoritative Node/Socket.io game server, and it
also plays **fully offline** against bots with no account and no internet.

```
ludo-room/
├── app/          Flutter app (Android + web)
├── server/       Node + Socket.io authoritative game server
├── docs/         PRD, rules, design, status, memory, Firebase setup
├── stitch_ludo_room_ui/   Google Stitch UI reference exports
├── app-release.apk        Installable Android build
└── TEST_REPORT.md         What was tested and what passed
```

## Quick start

### Play offline (no setup at all)

Install `app-release.apk` on an Android phone → **Play offline** → pick 2–4
players. That's the whole flow; bots do the rest.

### Play with friends (online)

```powershell
# 1. start the server
cd server
npm install
npm start                     # http://0.0.0.0:4000

# 2. run the app
cd app
flutter pub get
flutter run                   # emulator, or a USB device
```

* **Emulator** — the default server URL `http://10.0.2.2:4000` already works.
* **Real phone** — put the phone on the same Wi-Fi, then in the app go to
  **Settings → Server** and enter `http://<your-PC-IP>:4000` (for example
  `http://192.168.1.7:4000`). Tap **Test connection**.
* Windows may ask to allow Node.js through the firewall — allow private
  networks.

## Running the tests

```powershell
cd app;    flutter analyze; flutter test     # 22 tests
cd server; npm test                          # 20 tests
```

## Build the APK

```powershell
cd app
flutter build apk --release
# -> build\app\outputs\flutter-apk\app-release.apk
```

To switch on Google / Email sign-in, add the `--dart-define` values from
[`docs/FIREBASE_SETUP.md`](docs/FIREBASE_SETUP.md). Without them the app simply
stays in guest mode — nothing breaks.

## Docs

| File                                                | What's inside                        |
| --------------------------------------------------- | ------------------------------------ |
| [`docs/PRD.md`](docs/PRD.md)                       | Product requirements and feature IDs |
| [`docs/rules.md`](docs/rules.md)                   | Development rules                    |
| [`docs/design.md`](docs/design.md)                 | Colors, type, radii, board specs     |
| [`docs/PROJECT_STATUS.md`](docs/PROJECT_STATUS.md) | What is built, feature by feature    |
| [`docs/memory.md`](docs/memory.md)                 | Decisions and phase log              |
| [`docs/FIREBASE_SETUP.md`](docs/FIREBASE_SETUP.md) | Optional login setup                 |
| [`server/README.md`](server/README.md)             | Server protocol and behaviour        |
| [`TEST_REPORT.md`](TEST_REPORT.md)                 | Test results and known gaps          |

## Game rules in one screen

Roll a **6** to bring a token out (or a **1** in relaxed mode), move clockwise,
the last five cells are your own colour lane, all four tokens home wins. Landing
on an opponent sends them back to base and gives you another roll. Coloured
start cells and star cells are safe. Roll a 6 and you roll again — three sixes in
a row and your turn is cancelled. Each turn is 30 seconds; if the clock runs out
the move is played for you.

V2 (shown as "Coming soon" in the app): voice chat, video, music DJ.
