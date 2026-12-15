import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ludo_room/screens/chat_screen.dart';
import 'package:ludo_room/screens/game_screen.dart';
import 'package:ludo_room/services/retry.dart';
import 'package:ludo_room/state/app_state.dart';
import 'package:ludo_room/state/game_controller.dart';
import 'package:ludo_room/theme/app_theme.dart';

import 'support/test_fonts.dart';

/// Chat delivery and the chat slide-over, measured.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(loadAppFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async => null,
    );
  });

  test('a chat message is retried three times before it is reported as lost',
      () async {
    int attempts = 0;
    final List<int> failures = <int>[];
    final bool never = await retrySend(
      () async {
        attempts++;
        return false;
      },
      onAttempt: failures.add,
      wait: (Duration _) async {},
    );
    expect(never, isFalse);
    expect(attempts, 3);
    expect(failures, <int>[1, 2, 3]);

    attempts = 0;
    final bool secondTime = await retrySend(
      () async {
        attempts++;
        return attempts == 2;
      },
      wait: (Duration _) async {},
    );
    expect(secondTime, isTrue, reason: 'one retry should be enough');
    expect(attempts, 2);
  });

  testWidgets('the chat panel opens and closes in 150 ms',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final AppState app = AppState.instance;
    await app.init();
    if (!app.signedIn) {
      await app.signInGuest(displayName: 'Rhea');
    }
    final GameController game = GameController.instance;
    await game.createRoom(players: 2, online: false);
    await game.startGame();

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light(), home: const GameScreen()),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final Finder panel = find.byType(ChatPanel);
    expect(panel, findsOneWidget);

    // Closed: parked off the right edge.
    expect(tester.getTopLeft(panel).dx, greaterThan(359));

    await tester.tap(find.byIcon(Icons.chat_bubble_outline).first);
    await tester.pump(); // start the 150 ms slide
    await tester.pump(const Duration(milliseconds: 150));

    // Open: 88% wide panel, flush with the right edge, and already usable.
    expect(tester.getTopLeft(panel).dx, closeTo(360 * 0.12, 1.5));
    expect(tester.getTopRight(panel).dx, closeTo(360, 0.5));
    expect(find.byType(TextField), findsOneWidget);

    // Tapping the dimmed board closes it again, just as fast.
    await tester.tapAt(const Offset(8, 320));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.getTopLeft(panel).dx, greaterThan(359));

    game.resetRoom(notify: false);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
