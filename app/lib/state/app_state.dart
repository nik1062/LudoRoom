import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../config/app_config.dart';
import '../models/leaderboard_entry.dart';
import '../services/local_store.dart';

enum AuthMode { none, guest, email, google, offline }

/// Global app state: identity, settings, personal stats and leaderboard.
///
/// Firebase is optional. When [AppConfig.firebaseConfigured] is false the app
/// runs in fully working "local" mode and everything is persisted on device.
class AppState extends ChangeNotifier {
  AppState._();

  static final AppState instance = AppState._();

  late LocalStore _store;
  bool _initialised = false;
  bool _busy = false;
  String? _lastError;

  String? _uid;
  String _name = '';
  String _email = '';
  AuthMode _authMode = AuthMode.none;
  bool _firebaseReady = false;

  /// Signed session token minted by the game server. Kept on device so a
  /// reconnect proves the same identity (see SECURITY.md).
  String? _sessionToken;

  int _wins = 0;
  int _gamesPlayed = 0;
  int _sixes = 0;
  int _kills = 0;

  bool _darkMode = false;
  bool _soundOn = true;
  bool _hapticsOn = true;
  bool _unlockWithSixOnly = false;
  String _serverUrl = AppConfig.defaultServerUrl;
  int _avatarSeat = 0;

  List<LeaderboardEntry> _leaderboard = <LeaderboardEntry>[];

  bool get initialised => _initialised;
  bool get busy => _busy;
  String? get lastError => _lastError;
  bool get firebaseReady => _firebaseReady;
  bool get signedIn => _uid != null && _uid!.isNotEmpty;

  String get uid => _uid ?? '';
  String? get sessionToken => _sessionToken;

  /// Cloud leaderboard writes need a real (non-guest) account; guests only get
  /// a device-local table so nobody can post results under a fake name.
  bool get canUseCloudLeaderboard =>
      _firebaseReady && _authMode != AuthMode.guest && _authMode != AuthMode.offline;
  String get name => _name.isEmpty ? 'Guest' : _name;
  String get email => _email;
  AuthMode get authMode => _authMode;
  String get authLabel {
    switch (_authMode) {
      case AuthMode.google:
        return 'Google account';
      case AuthMode.email:
        return 'Email account';
      case AuthMode.guest:
        return 'Guest account';
      case AuthMode.offline:
        return 'Local account';
      case AuthMode.none:
        return 'Not signed in';
    }
  }

  int get wins => _wins;
  int get gamesPlayed => _gamesPlayed;
  int get sixes => _sixes;
  int get kills => _kills;
  int get avatarSeat => _avatarSeat;
  int _avatarId = 0;
  int get avatarId => _avatarId;
  double get winRate => _gamesPlayed == 0 ? 0 : _wins / _gamesPlayed;

  bool get darkMode => _darkMode;
  bool get soundOn => _soundOn;
  bool get hapticsOn => _hapticsOn;
  bool get unlockWithSixOnly => _unlockWithSixOnly;
  String get serverUrl => _serverUrl;
  List<LeaderboardEntry> get leaderboard => List<LeaderboardEntry>.unmodifiable(_leaderboard);

  Future<void> init() async {
    if (_initialised) return;
    _store = await LocalStore.open();

    _uid = _store.getString('uid');
    _sessionToken = _store.getString('sessionToken');
    _name = _store.getString('name') ?? '';
    _email = _store.getString('email') ?? '';
    final String mode = _store.getString('authMode') ?? '';
    _authMode = AuthMode.values.firstWhere(
      (AuthMode m) => m.name == mode,
      orElse: () => AuthMode.none,
    );
    _wins = _store.getInt('wins');
    _gamesPlayed = _store.getInt('gamesPlayed');
    _sixes = _store.getInt('sixes');
    _kills = _store.getInt('kills');
    _darkMode = _store.getBool('darkMode');
    _soundOn = _store.getBool('soundOn', fallback: true);
    _hapticsOn = _store.getBool('hapticsOn', fallback: true);
    _unlockWithSixOnly = _store.getBool('unlockWithSixOnly');
    final String? savedServerUrl = _store.getString('serverUrl')?.trim();
    final bool isLegacyEmulatorUrl =
        savedServerUrl == 'http://10.0.2.2:4000';
    _serverUrl = (savedServerUrl != null &&
            savedServerUrl.isNotEmpty &&
            !isLegacyEmulatorUrl)
        ? savedServerUrl
        : AppConfig.defaultServerUrl;
    _avatarSeat = _store.getInt('avatarSeat');
    _avatarId = _store.getInt('avatarId');
    _leaderboard = _store
        .getList('leaderboard')
        .map(LeaderboardEntry.fromJson)
        .toList();

    _initialised = true;
    notifyListeners();

    unawaited(_initFirebase());
  }

  Future<void> _initFirebase() async {
    if (!AppConfig.firebaseConfigured) {
      _firebaseReady = false;
      notifyListeners();
      return;
    }
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: AppConfig.firebaseOptions);
      }
      final User? user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        _uid = user.uid;
        _name = user.displayName?.isNotEmpty == true ? user.displayName! : _name;
        _email = user.email ?? _email;
        _authMode = user.isAnonymous ? AuthMode.guest : AuthMode.email;
        await _persistProfile();
      }
      _firebaseReady = true;
    } catch (error) {
      _firebaseReady = false;
      _lastError = 'Firebase not reachable: $error';
      debugPrint('Firebase init failed: $error');
    }
    notifyListeners();
  }

  Future<void> _persistProfile() async {
    await _store.setString('uid', _uid ?? '');
    await _store.setString('name', _name);
    await _store.setString('email', _email);
    await _store.setString('authMode', _authMode.name);
    await _store.setInt('avatarSeat', _avatarSeat);
    await _store.setInt('avatarId', _avatarId);
  }

  /// Remembers the signed session issued by the game server.
  ///
  /// If the server refuses a claimed uid (someone already owns it) it hands out
  /// a fresh one; we adopt it so seats, chat and stats stay consistent.
  Future<void> saveServerSession(String serverUid, String? token) async {
    bool changed = false;
    if (token != null && token.isNotEmpty && token != _sessionToken) {
      _sessionToken = token;
      await _store.setString('sessionToken', token);
    }
    if (serverUid.isNotEmpty && serverUid != _uid) {
      _uid = serverUid;
      await _persistProfile();
      changed = true;
    }
    if (changed) notifyListeners();
  }

  void clearError() {
    _lastError = null;
  }

  void _setBusy(bool value) {
    _busy = value;
    notifyListeners();
  }

  void _fail(String message) {
    _lastError = message;
    _busy = false;
    notifyListeners();
  }

  /// Guest login (F-1.3). Works with or without Firebase.
  Future<bool> signInGuest({String? displayName}) async {
    _setBusy(true);
    final String guestName = (displayName ?? '').trim().isNotEmpty
        ? displayName!.trim()
        : 'Guest ${1000 + Random().nextInt(8999)}';
    try {
      if (_firebaseReady) {
        final UserCredential cred = await FirebaseAuth.instance.signInAnonymously();
        final User? user = cred.user;
        if (user != null) {
          await user.updateDisplayName(guestName);
          _uid = user.uid;
        }
        _authMode = AuthMode.guest;
      } else {
        _uid = 'local_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
        _authMode = AuthMode.offline;
      }
      _name = guestName;
      _email = '';
      await _persistProfile();
      _busy = false;
      notifyListeners();
      return true;
    } catch (error) {
      // Firebase guest auth disabled? Fall back to a local identity so the
      // player can still join a room.
      _uid = 'local_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
      _name = guestName;
      _authMode = AuthMode.offline;
      await _persistProfile();
      _busy = false;
      notifyListeners();
      return true;
    }
  }

  /// Email + password login/registration (F-1.2).
  Future<bool> signInEmail({
    required String email,
    required String password,
    required bool register,
  }) async {
    final String trimmed = email.trim();
    if (!trimmed.contains('@') || password.length < 6) {
      _fail('Enter a valid email and a password of at least 6 characters.');
      return false;
    }
    _setBusy(true);
    try {
      if (_firebaseReady) {
        final FirebaseAuth auth = FirebaseAuth.instance;
        final UserCredential cred = register
            ? await auth.createUserWithEmailAndPassword(
                email: trimmed,
                password: password,
              )
            : await auth.signInWithEmailAndPassword(
                email: trimmed,
                password: password,
              );
        final User? user = cred.user;
        if (user == null) {
          _fail('Sign in failed. Please try again.');
          return false;
        }
        final String display = user.displayName?.isNotEmpty == true
            ? user.displayName!
            : trimmed.split('@').first;
        if (register) {
          try {
            await user.updateDisplayName(display);
          } catch (_) {}
        }
        _uid = user.uid;
        _name = display;
        _email = trimmed;
        _authMode = AuthMode.email;
      } else {
        // Offline account: same device, same stats. Clearly labelled in UI.
        _uid = 'local_${trimmed.hashCode.abs()}';
        _name = trimmed.split('@').first;
        _email = trimmed;
        _authMode = AuthMode.offline;
      }
      await _persistProfile();
      _busy = false;
      notifyListeners();
      return true;
    } on FirebaseAuthException catch (error) {
      _fail(_authMessage(error));
      return false;
    } catch (error) {
      _fail('Could not sign in: $error');
      return false;
    }
  }

  /// Google login (F-1.1) through Firebase's native provider flow.
  Future<bool> signInGoogle() async {
    if (!_firebaseReady) {
      _fail(
        'Google login needs Firebase. Add your Firebase keys (see Settings) or '
        'continue as guest.',
      );
      return false;
    }
    _setBusy(true);
    try {
      final UserCredential cred =
          await FirebaseAuth.instance.signInWithProvider(GoogleAuthProvider());
      final User? user = cred.user;
      if (user == null) {
        _fail('Google sign in was cancelled.');
        return false;
      }
      _uid = user.uid;
      _name = user.displayName ?? user.email?.split('@').first ?? 'Player';
      _email = user.email ?? '';
      _authMode = AuthMode.google;
      await _persistProfile();
      _busy = false;
      notifyListeners();
      return true;
    } on FirebaseAuthException catch (error) {
      _fail(_authMessage(error));
      return false;
    } catch (error) {
      _fail('Google sign in failed: $error');
      return false;
    }
  }

  String _authMessage(FirebaseAuthException error) {
    switch (error.code) {
      case 'user-not-found':
        return 'No account found for that email. Try creating one.';
      case 'wrong-password':
      case 'invalid-credential':
        return 'Wrong email or password.';
      case 'email-already-in-use':
        return 'That email already has an account. Sign in instead.';
      case 'weak-password':
        return 'Password must be at least 6 characters.';
      case 'network-request-failed':
        return 'No internet connection. Check your network and retry.';
      case 'operation-not-allowed':
        return 'This sign-in method is disabled in your Firebase project.';
      default:
        return error.message ?? 'Authentication failed (${error.code}).';
    }
  }

  Future<void> updateName(String value) async {
    final String trimmed = value.trim();
    if (trimmed.isEmpty) return;
    _name = trimmed;
    if (_firebaseReady && FirebaseAuth.instance.currentUser != null) {
      try {
        await FirebaseAuth.instance.currentUser!.updateDisplayName(trimmed);
      } catch (_) {}
    }
    await _persistProfile();
    notifyListeners();
  }

  Future<void> setAvatarSeat(int seat) async {
    _avatarSeat = seat % 4;
    await _persistProfile();
    notifyListeners();
  }

  Future<void> setAvatarId(int id) async {
    _avatarId = id.clamp(0, 7);
    await _persistProfile();
    notifyListeners();
  }

  Future<void> signOut() async {
    if (_firebaseReady) {
      try {
        await FirebaseAuth.instance.signOut();
      } catch (_) {}
    }
    _uid = null;
    _name = '';
    _email = '';
    _authMode = AuthMode.none;
    _sessionToken = null;
    await _store.remove('uid');
    await _store.remove('name');
    await _store.remove('email');
    await _store.remove('authMode');
    await _store.remove('sessionToken');
    notifyListeners();
  }

  // ---------------------------------------------------------------- settings

  Future<void> setDarkMode(bool value) async {
    _darkMode = value;
    await _store.setBool('darkMode', value);
    notifyListeners();
  }

  Future<void> setSound(bool value) async {
    _soundOn = value;
    await _store.setBool('soundOn', value);
    notifyListeners();
  }

  Future<void> setHaptics(bool value) async {
    _hapticsOn = value;
    await _store.setBool('hapticsOn', value);
    notifyListeners();
  }

  Future<void> setUnlockWithSixOnly(bool value) async {
    _unlockWithSixOnly = value;
    await _store.setBool('unlockWithSixOnly', value);
    notifyListeners();
  }

  Future<void> setServerUrl(String value) async {
    final String trimmed = value.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) return;
    _serverUrl = trimmed;
    await _store.setString('serverUrl', trimmed);
    notifyListeners();
  }

  void feedbackTap() {
    if (_hapticsOn) {
      HapticFeedback.selectionClick();
    }
    if (_soundOn) {
      SystemSound.play(SystemSoundType.click);
    }
  }

  /// Subtle pop/tap feedback for each single-tile hop.
  void feedbackStep() {
    if (_hapticsOn) {
      HapticFeedback.lightImpact();
    }
    if (_soundOn) {
      SystemSound.play(SystemSoundType.click);
    }
  }

  /// Stronger tactile feedback when a token captures an opponent.
  void feedbackCapture() {
    if (_hapticsOn) {
      HapticFeedback.mediumImpact();
    }
    if (_soundOn) {
      SystemSound.play(SystemSoundType.alert);
    }
  }

  /// Tactile settle feedback when the dice lands on a face.
  void feedbackDiceLand() {
    if (_hapticsOn) {
      HapticFeedback.lightImpact();
    }
    if (_soundOn) {
      SystemSound.play(SystemSoundType.click);
    }
  }

  // ------------------------------------------------------------------- stats

  Future<void> recordGame({
    required bool won,
    required int sixesRolled,
    required int captures,
    List<LeaderboardEntry> opponents = const <LeaderboardEntry>[],
  }) async {
    _gamesPlayed += 1;
    _sixes += sixesRolled;
    _kills += captures;
    if (won) _wins += 1;

    await _store.setInt('wins', _wins);
    await _store.setInt('gamesPlayed', _gamesPlayed);
    await _store.setInt('sixes', _sixes);
    await _store.setInt('kills', _kills);

    _upsertLeaderboard(LeaderboardEntry(
      uid: uid,
      name: name,
      wins: _wins,
      gamesPlayed: _gamesPlayed,
      sixes: _sixes,
      kills: _kills,
      isMe: true,
    ));
    for (final LeaderboardEntry opponent in opponents) {
      final LeaderboardEntry? existing = _findEntry(opponent.uid);
      _upsertLeaderboard(LeaderboardEntry(
        uid: opponent.uid,
        name: opponent.name,
        wins: (existing?.wins ?? 0) + opponent.wins,
        gamesPlayed: (existing?.gamesPlayed ?? 0) + 1,
        sixes: (existing?.sixes ?? 0) + opponent.sixes,
        kills: (existing?.kills ?? 0) + opponent.kills,
      ));
    }
    await _persistLeaderboard();
    notifyListeners();
    unawaited(_pushStatsToFirestore(won));
  }

  Future<void> _pushStatsToFirestore(bool won) async {
    if (!_firebaseReady) return;
    // Guests may not create leaderboard entries (fake-name protection).
    if (!canUseCloudLeaderboard) return;
    try {
      await FirebaseFirestore.instance.collection('leaderboard').doc(uid).set(
        <String, dynamic>{
          'uid': uid,
          'name': name,
          'wins': FieldValue.increment(won ? 1 : 0),
          'gamesPlayed': FieldValue.increment(1),
          'sixes': FieldValue.increment(0),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } catch (error) {
      debugPrint('Leaderboard sync skipped: $error');
    }
  }

  LeaderboardEntry? _findEntry(String id) {
    for (final LeaderboardEntry e in _leaderboard) {
      if (e.uid == id) return e;
    }
    return null;
  }

  void _upsertLeaderboard(LeaderboardEntry entry) {
    final int index =
        _leaderboard.indexWhere((LeaderboardEntry e) => e.uid == entry.uid);
    if (index == -1) {
      _leaderboard.add(entry);
    } else {
      _leaderboard[index] = entry;
    }
    _leaderboard.sort((LeaderboardEntry a, LeaderboardEntry b) {
      final int byWins = b.wins.compareTo(a.wins);
      if (byWins != 0) return byWins;
      return b.sixes.compareTo(a.sixes);
    });
  }

  Future<void> _persistLeaderboard() async {
    await _store.setList(
      'leaderboard',
      _leaderboard.map((LeaderboardEntry e) => e.toJson()).toList(),
    );
  }

  Future<void> resetStats() async {
    _wins = 0;
    _gamesPlayed = 0;
    _sixes = 0;
    _kills = 0;
    _leaderboard.removeWhere((LeaderboardEntry e) => e.isMe || e.uid == uid);
    await _store.setInt('wins', 0);
    await _store.setInt('gamesPlayed', 0);
    await _store.setInt('sixes', 0);
    await _store.setInt('kills', 0);
    await _persistLeaderboard();
    notifyListeners();
  }

  /// Refreshes the leaderboard from Firestore when available, otherwise keeps
  /// the on-device table.
  Future<void> refreshLeaderboard() async {
    if (!_firebaseReady) {
      notifyListeners();
      return;
    }
    try {
      final QuerySnapshot<Map<String, dynamic>> snapshot = await FirebaseFirestore
          .instance
          .collection('leaderboard')
          .orderBy('wins', descending: true)
          .limit(20)
          .get();
      final List<LeaderboardEntry> remote = snapshot.docs.map((doc) {
        final Map<String, dynamic> data = doc.data();
        return LeaderboardEntry(
          uid: doc.id,
          name: (data['name'] ?? 'Player').toString(),
          wins: LeaderboardEntry.parseInt(data['wins']),
          gamesPlayed: LeaderboardEntry.parseInt(data['gamesPlayed']),
          sixes: LeaderboardEntry.parseInt(data['sixes']),
          kills: LeaderboardEntry.parseInt(data['kills']),
          isMe: doc.id == uid,
        );
      }).toList();
      if (remote.isNotEmpty) {
        _leaderboard = remote;
        notifyListeners();
      }
    } catch (error) {
      debugPrint('Leaderboard refresh failed: $error');
    }
  }
}
