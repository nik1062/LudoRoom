import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_room/main.dart';
import 'package:ludo_room/screens/auth_screen.dart';
import 'package:ludo_room/screens/home_screen.dart';
import 'package:ludo_room/screens/splash_screen.dart';
import 'package:ludo_room/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_fonts.dart';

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

  testWidgets('logged-out cold start shows SplashScreen then AuthScreen',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await AppState.instance.init();
    await AppState.instance.signOut();

    await tester.pumpWidget(const LudoRoomApp());
    await tester.pump();
    expect(find.byType(SplashScreen), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.byType(AuthScreen), findsOneWidget);
    final NavigatorState nav = tester.state(find.byType(Navigator));
    expect(nav.canPop(), isFalse);
  });

  testWidgets('logged-in cold start shows SplashScreen then HomeScreen',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await AppState.instance.init();
    await AppState.instance.signInGuest(displayName: 'Nikunj');

    await tester.pumpWidget(const LudoRoomApp());
    await tester.pump();
    expect(find.byType(SplashScreen), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(AuthScreen), findsNothing);
    final NavigatorState nav = tester.state(find.byType(Navigator));
    expect(nav.canPop(), isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
