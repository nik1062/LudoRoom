import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_room/config/app_config.dart';
import 'package:ludo_room/screens/settings_screen.dart';
import 'package:ludo_room/state/app_state.dart';
import 'package:ludo_room/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AppState.instance.init();
  });

  test('defaultServerUrl points to Render production backend', () {
    expect(AppConfig.defaultServerUrl, 'https://ludoroom.onrender.com');
    expect(AppState.instance.serverUrl, 'https://ludoroom.onrender.com');
  });

  testWidgets('SettingsScreen hides Server URL until version tapped 5 times',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const SettingsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Server URL'), findsNothing);
    expect(find.text('Test connection'), findsNothing);

    final Finder versionTile = find.text('App Version & Updates');
    await tester.scrollUntilVisible(versionTile, 200);

    for (int i = 0; i < 4; i++) {
      await tester.tap(versionTile);
      await tester.pumpAndSettle();
      // Dismiss What's New dialog on first 4 taps
      final Finder gotIt = find.text('Got it');
      if (gotIt.evaluate().isNotEmpty) {
        await tester.tap(gotIt);
        await tester.pumpAndSettle();
      }
    }

    expect(find.text('Server URL'), findsNothing);

    // 5th tap unlocks Developer Server settings
    await tester.tap(versionTile);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Server URL'), 200);
    expect(find.text('Server URL'), findsOneWidget);
    expect(find.text('Test connection'), findsOneWidget);
  });
}
