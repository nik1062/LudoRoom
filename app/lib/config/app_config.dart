import 'package:firebase_core/firebase_core.dart';

/// Central configuration for the Ludo Room app.
///
/// Everything here can be supplied at build time with `--dart-define`, so the
/// app builds and runs without any secret checked into the repo.
///
/// Example:
/// flutter build apk --dart-define=LUDO_SERVER_URL=https://ludo.example.com \
///   --dart-define=FB_API_KEY=... --dart-define=FB_PROJECT_ID=... \
///   --dart-define=FB_APP_ID=... --dart-define=FB_AUTH_DOMAIN=...
class AppConfig {
  const AppConfig._();

  static const String _envLudoServerUrl =
      String.fromEnvironment('LUDO_SERVER_URL');
  static const String _envServerUrl = String.fromEnvironment('SERVER_URL');

  /// Production Render game server URL, overridable via `--dart-define=SERVER_URL=...`
  /// or `--dart-define=LUDO_SERVER_URL=...`.
  static String get defaultServerUrl {
    if (_envLudoServerUrl.isNotEmpty) return _envLudoServerUrl;
    if (_envServerUrl.isNotEmpty) return _envServerUrl;
    return 'https://ludoroom.onrender.com';
  }

  static const String fbApiKey = String.fromEnvironment('FB_API_KEY');
  static const String fbAppId = String.fromEnvironment('FB_APP_ID');
  static const String fbProjectId = String.fromEnvironment('FB_PROJECT_ID');
  static const String fbAuthDomain = String.fromEnvironment('FB_AUTH_DOMAIN');
  static const String fbStorageBucket = String.fromEnvironment('FB_STORAGE_BUCKET');
  static const String fbSenderId = String.fromEnvironment('FB_MESSAGING_SENDER_ID');

  /// True only when real Firebase credentials were compiled in.
  static bool get firebaseConfigured =>
      fbApiKey.isNotEmpty &&
      fbAppId.isNotEmpty &&
      fbProjectId.isNotEmpty &&
      fbSenderId.isNotEmpty;

  static FirebaseOptions? get firebaseOptions {
    if (!firebaseConfigured) return null;
    return FirebaseOptions(
      apiKey: fbApiKey,
      appId: fbAppId,
      projectId: fbProjectId,
      authDomain: fbAuthDomain.isEmpty ? null : fbAuthDomain,
      storageBucket: fbStorageBucket.isEmpty ? null : fbStorageBucket,
      messagingSenderId: fbSenderId,
    );
  }

  /// Minimum players to start a game, maximum seats on a board.
  static const int minPlayers = 2;
  static const int maxPlayers = 4;

  /// Turn length in seconds (60s).
  static const int turnSeconds = 60;

  /// Reconnect grace window (F-4.3).
  static const int reconnectSeconds = 30;

  static const String appVersion = '1.0.1';
  static const int appBuild = 2;

  static const List<String> whatsNew = <String>[
    'Redesigned purple UI across Auth, Home, Lobby, Board, Leaderboard & Settings.',
    'Added token color picker (Red, Green, Yellow, Blue) and Classic / Quick modes.',
    'Added royal-blue game board, animated turn indicator, and quick quit controls.',
  ];
}
