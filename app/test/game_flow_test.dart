import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ludo_room/main.dart';
import 'package:ludo_room/state/app_state.dart';
import 'package:ludo_room/state/game_controller.dart';
import 'package:ludo_room/widgets/dice_widget.dart';

import 'support/test_fonts.dart';

/// End-to-end UI smoke test for the no-setup path:
/// welcome screen -> play as guest -> play offline -> real board -> roll dice.
///
/// This is the flow a brand new player follows after installing the APK, so if
/// it passes the app boots and plays without Firebase or a server.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(loadAppFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // Haptics and the system click are platform calls; answer them so the test
    // does not depend on a device.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('guest can start an offline game and roll the dice',
      (WidgetTester tester) async {
    // A normal phone-shaped window keeps the board and dice on screen.
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final AppState app = AppState.instance;
    await app.init();
    expect(app.initialised, isTrue);
    expect(app.signedIn, isFalse);

    await tester.pumpWidget(const LudoRoomApp());
    await tester.pumpAndSettle();

    // ---------------------------------------------------------- welcome screen
    expect(find.text('Play as guest'), findsOneWidget);
    await tester.tap(find.text('Play as guest'));
    await tester.pumpAndSettle();

    // Nickname dialog -> accept the suggested name.
    expect(find.text('What should we call you?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await tester.pumpAndSettle();

    expect(app.signedIn, isTrue);
    expect(find.text('Play offline'), findsOneWidget);

    // ------------------------------------------------------------ offline game
    await tester.tap(find.text('Play offline'));
    await tester.pumpAndSettle();
    expect(find.text('2 players (you vs bot)'), findsOneWidget);
    await tester.tap(find.text('2 players (you vs bot)'));
    await tester.pumpAndSettle();

    final GameController game = GameController.instance;
    expect(game.room, isNotNull, reason: 'an offline room should be created');
    expect(game.room!.isPlaying, isTrue, reason: 'the game should be running');
    expect(game.mySeat, 0);
    expect(game.room!.turnSeat, 0, reason: 'the human seat starts');
    expect(game.room!.players.length, 2);
    expect(game.room!.players.where((p) => p.bot).length, 1);

    // The board and the dice must be on screen.
    expect(find.byType(DiceWidget), findsOneWidget);

    // -------------------------------------------------------------- roll dice
    await tester.tap(find.byType(DiceWidget));
    for (int i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }

    expect(game.log.any((String line) => line.contains('rolled')), isTrue,
        reason: 'tapping the dice should log a roll: ${game.log}');
    expect(game.room!.isPlaying, isTrue);

    // If the roll left a legal move, play it the way the UI does.
    if (game.room!.awaitingMove && game.movableTokens.isNotEmpty) {
      final int token = game.movableTokens.first;
      await game.moveToken(token);
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
      expect(game.room!.awaitingMove, isFalse,
          reason: 'a played move should clear awaitingMove');
    }

    // ------------------------------------------------ leave cleanly, no timers
    game.resetRoom();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });
}
