import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ludo_room/screens/auth_screen.dart';
import 'package:ludo_room/screens/chat_screen.dart';
import 'package:ludo_room/screens/create_join_screen.dart';
import 'package:ludo_room/screens/game_over_screen.dart';
import 'package:ludo_room/screens/game_screen.dart';
import 'package:ludo_room/screens/home_screen.dart';
import 'package:ludo_room/screens/leaderboard_screen.dart';
import 'package:ludo_room/screens/lobby_screen.dart';
import 'package:ludo_room/screens/settings_screen.dart';
import 'package:ludo_room/state/app_state.dart';
import 'package:ludo_room/state/game_controller.dart';
import 'package:ludo_room/theme/app_theme.dart';

import 'support/test_fonts.dart';

/// Renders every screen at 360 x 780 dp — the smallest phone we support — so a
/// layout overflow fails the suite instead of shipping.
///
/// The real bundled font is loaded first, otherwise the test font makes every
/// glyph as wide as the font size and reports overflows no phone has.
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

  tearDown(() {
    GameController.instance.resetRoom(notify: false);
  });

  Future<void> pumpScreen(
    WidgetTester tester,
    Widget screen, {
    required String name,
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: screen));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      // Screens with a perpetual animation (winning confetti) never settle.
      for (int i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 120));
      }
    }
    expect(
      tester.takeException(),
      isNull,
      reason: '$name must fit a 360x780 phone without overflow',
    );
  }

  Future<AppState> signedIn() async {
    final AppState app = AppState.instance;
    await app.init();
    if (!app.signedIn) {
      await app.signInGuest(displayName: 'Rhea');
    }
    return app;
  }

  testWidgets('auth screen fits', (WidgetTester tester) async {
    await AppState.instance.init();
    await pumpScreen(tester, const AuthScreen(), name: 'Auth screen');
  });

  testWidgets('home screen fits', (WidgetTester tester) async {
    await signedIn();
    await pumpScreen(tester, const HomeScreen(), name: 'Home screen');
  });

  testWidgets('create/join screen fits', (WidgetTester tester) async {
    await signedIn();
    await pumpScreen(tester, const CreateJoinScreen(), name: 'Create/join screen');
    await pumpScreen(
      tester,
      const CreateJoinScreen(startOnJoinTab: true),
      name: 'Join tab',
    );
  });

  testWidgets('leaderboard screen fits', (WidgetTester tester) async {
    await signedIn();
    await pumpScreen(
      tester,
      const LeaderboardScreen(),
      name: 'Leaderboard screen',
    );
  });

  testWidgets('settings screen fits', (WidgetTester tester) async {
    await signedIn();
    await pumpScreen(tester, const SettingsScreen(), name: 'Settings screen');
  });

  testWidgets('lobby, board, chat and game over fit',
      (WidgetTester tester) async {
    await signedIn();
    final GameController game = GameController.instance;
    await game.createRoom(players: 4, online: false);

    await pumpScreen(tester, const LobbyScreen(), name: 'Lobby screen');

    await game.startGame();
    await pumpScreen(tester, const GameScreen(), name: 'Game board');
    await pumpScreen(tester, const ChatScreen(), name: 'Chat screen');

    game.resetRoom(notify: false);
    await pumpScreen(
      tester,
      const GameOverScreen(),
      name: 'Game over screen',
      settle: false,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });
}
