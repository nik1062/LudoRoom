import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';

import 'firebase_options.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/splash_screen.dart';
import 'state/app_state.dart';
import 'state/game_controller.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.portraitUp,
  ]);

  // --- FIX: Initialize Firebase ---
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } on FirebaseException catch (e) {
    if (e.code != 'duplicate-app') rethrow;
  }

  await AppState.instance.init();
  GameController.instance.startTicker();
  runApp(const LudoRoomApp());
}

class LudoRoomApp extends StatelessWidget {
  const LudoRoomApp({super.key});

  @override
  Widget build(BuildContext context) {
    final AppState app = AppState.instance;
    return ListenableBuilder(
      listenable: app,
      builder: (BuildContext context, Widget? _) {
        return MaterialApp(
          title: 'Ludo Room',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: app.darkMode ? ThemeMode.dark : ThemeMode.light,
          home: SplashScreen(
            nextBuilder: (BuildContext _) => const _AuthGate(),
          ),
          builder: (BuildContext context, Widget? child) {
            final MediaQueryData data = MediaQuery.of(context);
            return MediaQuery(
              data: data.copyWith(
                textScaler: data.textScaler.clamp(
                  minScaleFactor: 0.9,
                  maxScaleFactor: 1.2,
                ),
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
        );
      },
    );
  }
}

/// Shows the welcome screen until the player has an identity, then home.
class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (BuildContext context, Widget? _) {
        final AppState app = AppState.instance;
        if (!app.initialised) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          child: app.signedIn
              ? const HomeScreen(key: ValueKey<String>('home'))
              : const AuthScreen(key: ValueKey<String>('auth')),
        );
      },
    );
  }
}