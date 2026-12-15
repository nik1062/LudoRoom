import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ludo_room/game/ids.dart';
import 'package:ludo_room/models/room_state.dart';
import 'package:ludo_room/services/chat_guard.dart';
import 'package:ludo_room/state/app_state.dart';
import 'package:ludo_room/state/chat_store.dart';
import 'package:ludo_room/state/game_controller.dart';

/// Guards the promises made in SECURITY.md:
///  * no secrets in the shipped Flutter code;
///  * chat is sanitised on the client too;
///  * chat never rebuilds the board;
///  * ids are unique, so a retried move is never applied twice;
///  * a guest can never write a cloud leaderboard entry.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('no API keys, tokens or private keys are hardcoded in lib/', () {
    final List<File> sources = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((File file) => file.path.endsWith('.dart'))
        .toList();
    expect(sources.length, greaterThan(20), reason: 'the scan should see the app');

    final List<RegExp> banned = <RegExp>[
      RegExp(r'AIza[0-9A-Za-z_\-]{30,}'), // Google/Firebase API keys
      RegExp(r'-----BEGIN [A-Z ]*PRIVATE KEY-----'), // service-account keys
      RegExp(r'client_secret', caseSensitive: false),
      RegExp(r'serviceAccount\.json', caseSensitive: false),
    ];

    for (final File file in sources) {
      final String text = file.readAsStringSync();
      for (final RegExp pattern in banned) {
        expect(
          pattern.hasMatch(text),
          isFalse,
          reason: '${file.path} contains a secret matching ${pattern.pattern}',
        );
      }
    }
  });

  test('move and roll ids never repeat', () {
    final Set<String> seen = <String>{};
    for (int i = 0; i < 4000; i++) {
      seen.add(newMoveId());
      seen.add(newRollId());
    }
    expect(seen.length, 8000);
    expect(newMoveId().startsWith('mv-'), isTrue);
    expect(newRollId().startsWith('rl-'), isTrue);
  });

  test('client chat guard blocks script, links, phone numbers and OTPs', () {
    const List<String> bad = <String>[
      '<script>alert(1)</script>',
      '<img src=x onerror=alert(1)>',
      'visit http://evil.example',
      'www.free-stuff.example',
      'call 9876543210',
      'send me the OTP',
      'free coins here',
      'click here to win',
      '',
      '    ',
    ];
    for (final String text in bad) {
      expect(ChatGuard.validate(text), isNotNull, reason: 'should block: $text');
    }
    expect(ChatGuard.validate('x' * 201), contains('200'));
    expect(ChatGuard.validate('  good   luck  '), isNull);
    expect(ChatGuard.clean('  good   luck  '), 'good luck');
  });

  test('chat store de-duplicates replayed history', () {
    final ChatStore store = ChatStore();
    int notifications = 0;
    store.addListener(() => notifications++);

    final ChatMessage message = ChatMessage(
      uid: 'u1',
      name: 'Rhea',
      text: 'hi',
      ts: 1000,
      type: 'text',
    );
    expect(store.add(message), isTrue);
    expect(store.add(message), isFalse, reason: 'a replay must not duplicate');
    expect(store.length, 1);
    expect(notifications, 1);

    // A reconnect snapshot repeats the last messages; merging must be a no-op.
    store.mergeAll(<ChatMessage>[message]);
    expect(store.length, 1);
    expect(notifications, 1);

    store.mergeAll(<ChatMessage>[
      ChatMessage(uid: 'u2', name: 'Arjun', text: 'yo', ts: 1001, type: 'text'),
    ]);
    expect(store.length, 2);
    expect(notifications, 2);
  });

  testWidgets('a chat message never rebuilds the board',
      (WidgetTester tester) async {
    final AppState app = AppState.instance;
    await app.init();
    if (!app.signedIn) {
      await app.signInGuest(displayName: 'Rhea');
    }
    final GameController game = GameController.instance;
    await game.createRoom(players: 2, online: false);
    await game.startGame();

    final RoomState before = game.room!;
    int rebuilds = 0;
    void listener() => rebuilds++;
    game.addListener(listener);

    await game.sendChat('good luck');
    await tester.pump(const Duration(milliseconds: 20));

    expect(game.chat.messages.last.text, 'good luck');
    expect(identical(game.room, before), isTrue,
        reason: 'chat must live outside RoomState');
    expect(rebuilds, 0, reason: 'the board must not rebuild for chat');

    game.removeListener(listener);
    game.resetRoom(notify: false);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('guests cannot use the cloud leaderboard', () async {
    final AppState app = AppState.instance;
    await app.init();
    if (!app.signedIn) {
      await app.signInGuest(displayName: 'Rhea');
    }
    expect(app.canUseCloudLeaderboard, isFalse,
        reason: 'a guest can never post a leaderboard result');
    // Local, on-device stats are still recorded so the player sees their wins.
    await app.recordGame(won: true, sixesRolled: 0, captures: 0);
    expect(app.wins, greaterThan(0));
  });
}
