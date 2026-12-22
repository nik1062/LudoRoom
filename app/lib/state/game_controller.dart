import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../game/bot_brain.dart';
import '../game/ids.dart';
import '../game/ludo_engine.dart';
import '../models/leaderboard_entry.dart';
import '../models/room_state.dart';
import '../services/chat_guard.dart';
import '../services/retry.dart';
import '../services/saved_rooms_store.dart';
import '../services/socket_service.dart';
import 'app_state.dart';
import 'chat_store.dart';

enum GameMode { online, local }

/// Owns the live room: local (offline, bots) or online (Socket.io server).
///
/// Both modes expose the same [RoomState] to the UI, so every screen renders
/// identically whether you are playing against friends or four bots.
class GameController extends ChangeNotifier {
  GameController({AppState? app}) : app = app ?? AppState.instance;

  static final GameController instance = GameController();

  final AppState app;

  /// Chat lives outside [RoomState] so messages never rebuild the board.
  final ChatStore chat = ChatStore();

  /// How many chat messages are waiting for a retry (0 when all is well).
  final ValueNotifier<int> pendingChat = ValueNotifier<int>(0);

  RoomState? _room;
  GameMode _mode = GameMode.local;
  SocketService? _socket;
  StreamSubscription<RoomState>? _stateSub;
  StreamSubscription<ChatMessage>? _chatSub;
  StreamSubscription<bool>? _connSub;
  StreamSubscription<String>? _errSub;

  Timer? _ticker;
  Timer? _botTimer;
  bool _disposed = false;
  bool _busyTurn = false;

  bool _connecting = false;
  bool _rolling = false;
  bool _allowBots = true;
  String? _error;
  String? _notice;
  int _mySeat = -1;
  int _secondsLeft = 0;
  int? _selectedToken;
  bool _statsRecorded = false;

  int _sixStreak = 0;
  int _sixStreakSeat = -1;
  List<int> _sixesBySeat = <int>[0, 0, 0, 0];
  List<int> _killsBySeat = <int>[0, 0, 0, 0];
  final Map<int, int> _roomWinsBySeat = <int, int>{};
  List<String> _log = <String>[];

  RoomState? get room => _room;
  GameMode get mode => _mode;
  bool get isOnline => _mode == GameMode.online;
  bool get connecting => _connecting;
  bool get rolling => _rolling;
  bool get allowBots => _allowBots;
  String? get error => _error;
  String? get notice => _notice;
  int get mySeat => _mySeat;
  int get secondsLeft => _secondsLeft;
  int? get selectedToken => _selectedToken;
  bool get hasRoom => _room != null;

  RoomPlayer? get me => _room?.playerById(app.uid) ?? _room?.playerBySeat(_mySeat);
  bool get isHost {
    final RoomState? r = _room;
    if (r == null) return false;
    if (r.isLobby && !isOnline) return true;
    return r.hostId == app.uid;
  }

  bool get isMyTurn => _room != null && _room!.turnSeat == _mySeat;

  int get playerCount => _room?.playerCount ?? 0;

  bool get canStart {
    final RoomState? r = _room;
    if (r == null || !r.isLobby) return false;
    if (r.playerCount < AppConfig.minPlayers) return false;
    if (isOnline && !isHost) return false;
    return r.players.every((RoomPlayer p) => p.ready);
  }

  bool get iAmReady => me?.ready ?? false;

  /// Tokens the player may move right now (empty when it isn't your turn).
  List<MoveOption> get legalMoves {
    final RoomState? r = _room;
    if (r == null || !r.isPlaying || r.awaitingMove == false || r.dice == null) {
      return const <MoveOption>[];
    }
    if (isOnline && !isMyTurn) return const <MoveOption>[];
    return _engineFor(r).legalMoves(r.turnSeat, r.dice!);
  }

  Set<int> get movableTokens =>
      legalMoves.map((MoveOption m) => m.tokenIndex).toSet();

  int roomWinsForSeat(int seat) => _roomWinsBySeat[seat] ?? 0;

  int killsForSeat(int seat) =>
      (seat >= 0 && seat < _killsBySeat.length) ? _killsBySeat[seat] : 0;

  bool get isLocalPassAndPlay =>
      !isOnline &&
      (_room?.players.where((RoomPlayer p) => !p.bot).length ?? 0) > 1;

  List<String> get log => List<String>.unmodifiable(_log);

  LudoEngine _engineFor(RoomState r) => LudoEngine(
        playerCount: r.playerCount < 2 ? 2 : r.playerCount,
        unlockWithSixOnly: true,
        tokens: List<List<int>>.generate(
          4,
          (int s) => List<int>.from(r.tokens[s]),
          growable: false,
        ),
      );

  List<List<int>> _freshTokens() => List<List<int>>.generate(
        4,
        (int _) => List<int>.filled(kTokensPerPlayer, -1),
        growable: false,
      );

  int get _deadline =>
      DateTime.now().millisecondsSinceEpoch + AppConfig.turnSeconds * 1000;

  void clearMessages() {
    _error = null;
    _notice = null;
    notifyListeners();
  }

  void _setError(String message) {
    _error = message;
    _connecting = false;
    notifyListeners();
  }

  void _addLog(String line) {
    _log = <String>[..._log, line];
    if (_log.length > 40) {
      _log = _log.sublist(_log.length - 40);
    }
  }

  String _nameOf(int seat) => _room?.playerBySeat(seat)?.name ?? 'Player';

  bool _isBot(int seat) => _room?.playerBySeat(seat)?.bot ?? false;

  // ------------------------------------------------------------------ lobby

  Future<SocketService?> _ensureSocket() async {
    if (_socket != null && _socket!.connected) return _socket;
    _connecting = true;
    _error = null;
    notifyListeners();
    final SocketService socket = SocketService(
      url: app.serverUrl,
      uid: app.uid,
      name: app.name,
      token: app.sessionToken,
      onSession: (String uid, String? token) {
        unawaited(app.saveServerSession(uid, token));
      },
    );
    await _attachSocket(socket);
    final bool ok = await socket.connect();
    if (!ok) {
      await socket.dispose();
      _connecting = false;
      return null;
    }
    _socket = socket;
    _connecting = false;
    notifyListeners();
    return socket;
  }

  Future<void> _attachSocket(SocketService socket) async {
    await _stateSub?.cancel();
    await _chatSub?.cancel();
    await _connSub?.cancel();
    await _errSub?.cancel();
    _stateSub = socket.states.listen(_handleRoomUpdate);
    _chatSub = socket.chats.listen(chat.add);
    _connSub = socket.connection.listen((bool connected) {
      if (!connected) {
        _notice = 'Reconnecting to the game server…';
      } else {
        _notice = null;
      }
      notifyListeners();
    });
    _errSub = socket.errors.listen((String message) {
      _error = message;
      notifyListeners();
    });
  }

  void setAllowBots(bool value) {
    if (_allowBots == value) return;
    _allowBots = value;
    notifyListeners();
  }

  Future<bool> createRoom({
    required int players,
    required bool online,
    bool allowBots = true,
  }) async {
    resetRoom(notify: false);
    _allowBots = allowBots;
    _statsRecorded = false;
    _sixStreak = 0;
    _sixStreakSeat = -1;
    _sixesBySeat = <int>[0, 0, 0, 0];
    _killsBySeat = <int>[0, 0, 0, 0];
    _roomWinsBySeat.clear();

    if (online) {
      Map<String, dynamic> reply = <String, dynamic>{
        'ok': false,
        'error': 'Could not reach the game server.',
      };
      for (int attempt = 0; attempt < 2; attempt++) {
        final SocketService? socket = await _ensureSocket();
        if (socket == null) continue;
        reply = await socket.createRoom(playerCount: players);
        if (reply['ok'] == true) break;
        if (attempt == 0 &&
            '${reply['error']}'.toLowerCase().contains('connect')) {
          await _socket?.dispose();
          _socket = null;
          continue;
        }
        break;
      }
      if (_socket == null || reply['ok'] != true) {
        _setError(
          reply['error'] is String && (reply['error'] as String).isNotEmpty
              ? '${reply['error']}'
              : 'Could not reach the game server. Check your internet and try again.',
        );
        return false;
      }
      _mode = GameMode.online;
      final dynamic state = reply['state'];
      if (state is Map) {
        _handleRoomUpdate(RoomState.fromJson(state.cast<String, dynamic>()));
      }
      _mySeat = _int(reply['seat']);
      _adoptSession(reply['session']);
      final String createdCode = _room?.code ?? '';
      _socket?.attachRoom(createdCode);
      if (createdCode.isNotEmpty) {
        unawaited(SavedRoomsStore.instance.saveRoom(
          code: createdCode,
          playerCount: players,
          online: true,
        ));
      }
      notifyListeners();
      return true;
    }

    // Offline room: host + bots.
    _mode = GameMode.local;
    final List<int> seats = seatsFor(players);
    final List<String> botNames = <String>[
      'Rhea',
      'Arjun',
      'Maya',
      'Kabir',
      'Zara',
    ];
    final List<RoomPlayer> playersList = <RoomPlayer>[];
    for (int i = 0; i < seats.length; i++) {
      final int seat = seats[i];
      if (i == 0) {
        playersList.add(RoomPlayer(
          uid: app.uid,
          name: app.name,
          seat: seat,
          ready: true,
          wins: app.wins,
          gamesPlayed: app.gamesPlayed,
          sixes: app.sixes,
          kills: app.kills,
        ));
      } else {
        playersList.add(RoomPlayer(
          uid: 'bot_${seat}_${DateTime.now().microsecondsSinceEpoch}',
          name: botNames[(i - 1) % botNames.length],
          seat: seat,
          ready: true,
          bot: true,
        ));
      }
    }
    _mode = GameMode.local;
    _mySeat = 0;
    _log = <String>['Room created'];
    _room = RoomState(
      code: _makeLocalCode(),
      hostId: app.uid,
      status: 'lobby',
      players: playersList,
      tokens: _freshTokens(),
      turn: playersList.first.seat,
      log: _log,
      turnDeadline: _deadline,
      version: 1,
    );
    notifyListeners();
    _autoReadyBots();
    return true;
  }

  String _makeLocalCode() {
    const String chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final Random random = Random();
    return List<String>.generate(5, (_) => chars[random.nextInt(chars.length)]).join();
  }

  Future<bool> joinRoom(String code, {bool online = true}) async {
    resetRoom(notify: false);
    _statsRecorded = false;
    _sixStreak = 0;
    _sixStreakSeat = -1;
    _sixesBySeat = <int>[0, 0, 0, 0];
    _killsBySeat = <int>[0, 0, 0, 0];
    _roomWinsBySeat.clear();

    if (!online) {
      _setError('Joining a room needs the game server. Play offline instead.');
      return false;
    }
    final SocketService? socket = await _ensureSocket();
    if (socket == null) {
      _setError(
        'Could not reach the game server at ${app.serverUrl}. '
        'Ask the host to check the server URL, or play offline with bots.',
      );
      return false;
    }
    final Map<String, dynamic> reply = await socket.joinRoom(code);
    if (reply['ok'] != true) {
      _setError('${reply['error'] ?? 'Could not join that room.'}');
      return false;
    }
    _mode = GameMode.online;
    _mySeat = _int(reply['seat']);
    final dynamic state = reply['state'];
    if (state is Map) {
      _handleRoomUpdate(RoomState.fromJson(state.cast<String, dynamic>()));
    }
    _adoptSession(reply['session']);
    final String joinedCode = _room?.code ?? code;
    _socket?.attachRoom(joinedCode);
    unawaited(SavedRoomsStore.instance.saveRoom(
      code: joinedCode,
      playerCount: _room?.playerCount ?? 4,
      online: true,
    ));
    notifyListeners();
    return true;
  }

  /// Adopts the identity the server assigned (it may refuse a claimed uid).
  void _adoptSession(dynamic raw) {
    if (raw is! Map) return;
    final String uid = '${raw['uid'] ?? ''}'.trim();
    final dynamic token = raw['token'];
    if (uid.isEmpty) return;
    unawaited(app.saveServerSession(uid, token is String ? token : null));
  }

  Future<void> toggleReady() async {
    final RoomState? r = _room;
    if (r == null || !r.isLobby) return;
    if (isOnline) {
      final Map<String, dynamic> reply = await _socket?.toggleReady() ??
          <String, dynamic>{'ok': false, 'error': 'Not connected.'};
      if (reply['ok'] != true) _setError('${reply['error'] ?? 'Could not update ready.'}');
      return;
    }
    final List<RoomPlayer> players = r.players.map((RoomPlayer p) {
      if (p.uid != app.uid) return p;
      return p.copyWith(ready: !p.ready);
    }).toList();
    _room = r.copyWith(players: players, version: r.version + 1);
    notifyListeners();
  }

  Future<void> selectSeat(int seat) async {
    final RoomState? r = _room;
    if (r == null || !r.isLobby) return;
    if (seat < 0 || seat >= AppConfig.maxPlayers) return;
    final bool taken = r.players.any(
      (RoomPlayer p) => p.seat == seat && p.uid != app.uid,
    );
    if (taken) {
      _setError('That seat is already taken.');
      return;
    }
    if (isOnline) {
      final Map<String, dynamic> reply = await _socket?.selectSeat(seat) ??
          <String, dynamic>{'ok': false, 'error': 'Not connected.'};
      if (reply['ok'] != true) {
        _setError('${reply['error'] ?? 'Could not change seat.'}');
      } else {
        _mySeat = seat;
      }
      return;
    }
    final List<RoomPlayer> players = r.players.map((RoomPlayer p) {
      if (p.uid != app.uid) return p;
      return RoomPlayer(
        uid: p.uid,
        name: p.name,
        seat: seat,
        ready: p.ready,
        bot: p.bot,
        connected: p.connected,
      );
    }).toList()
      ..sort((RoomPlayer a, RoomPlayer b) => a.seat.compareTo(b.seat));
    _mySeat = seat;
    _room = r.copyWith(players: players, version: r.version + 1);
    notifyListeners();
  }

  Future<void> addBot() async {
    final RoomState? r = _room;
    if (r == null || !r.isLobby) return;
    if (!_allowBots) {
      _notice = 'Bots are disabled for this room.';
      notifyListeners();
      return;
    }
    if (isOnline) {
      final Map<String, dynamic> reply = await _socket?.addBot() ??
          <String, dynamic>{'ok': false, 'error': 'Not connected.'};
      if (reply['ok'] != true) _setError('${reply['error'] ?? 'Could not add a bot.'}');
      return;
    }
    if (r.playerCount >= AppConfig.maxPlayers) return;
    final Set<int> used = r.players.map((RoomPlayer p) => p.seat).toSet();
    final int seat = <int>[0, 1, 2, 3].firstWhere((int s) => !used.contains(s));
    final RoomPlayer bot = RoomPlayer(
      uid: 'bot_${seat}_${DateTime.now().microsecondsSinceEpoch}',
      name: <String>['Zara', 'Kabir', 'Maya', 'Arjun'][seat % 4],
      seat: seat,
      ready: true,
      bot: true,
    );
    _room = r.copyWith(
      players: <RoomPlayer>[...r.players, bot]..sort((RoomPlayer a, RoomPlayer b) => a.seat.compareTo(b.seat)),
      version: r.version + 1,
    );
    _addLog('${bot.name} joined as a bot');
    notifyListeners();
  }

  void _autoReadyBots() {
    final RoomState? r = _room;
    if (r == null || !r.isLobby || isOnline) return;
    if (r.players.where((RoomPlayer p) => p.bot && !p.ready).isEmpty) return;
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 700), () {
      final RoomState? current = _room;
      if (current == null || !current.isLobby || _disposed) return;
      final List<RoomPlayer> players = current.players
          .map((RoomPlayer p) => p.bot ? p.copyWith(ready: true) : p)
          .toList();
      _room = current.copyWith(players: players, version: current.version + 1);
      notifyListeners();
      _autoReadyBots();
    });
  }

  Future<void> startGame() async {
    final RoomState? r = _room;
    if (r == null || !r.isLobby) return;
    if (isOnline) {
      final Map<String, dynamic> reply = await _socket?.startGame() ??
          <String, dynamic>{'ok': false, 'error': 'Not connected.'};
      if (reply['ok'] != true) _setError('${reply['error'] ?? 'Could not start.'}');
      return;
    }
    if (r.playerCount < AppConfig.minPlayers) {
      _setError('You need at least ${AppConfig.minPlayers} players to start.');
      return;
    }
    if (!r.players.every((RoomPlayer p) => p.ready)) {
      _setError('Every player must be ready before the game starts.');
      return;
    }
    _room = r.copyWith(
      status: 'playing',
      turn: r.players.first.seat,
      tokens: _freshTokens(),
      awaitingMove: false,
      sixStreak: 0,
      winnerSeat: null,
      ranking: <int>[],
      version: r.version + 1,
      turnDeadline: _deadline,
    );
    _sixStreak = 0;
    _log = <String>['Game started'];
    _notice = '${_nameOf(r.players.first.seat)} starts!';
    _secondsLeft = AppConfig.turnSeconds;
    notifyListeners();
    _scheduleBot();
  }

  // ------------------------------------------------------------------- play

  Future<void> roll() async {
    final RoomState? r = _room;
    if (r == null || !r.isPlaying) return;
    if (_rolling) return; // one tap, one roll — no double dice
    if (r.awaitingMove || r.dice != null) {
      _notice = 'Move a highlighted token first.';
      notifyListeners();
      return;
    }
    if (isOnline) {
      if (!isMyTurn) {
        _notice = 'Wait for your turn.';
        notifyListeners();
        return;
      }
      _rolling = true;
      notifyListeners();
      final Map<String, dynamic> reply = await _socket?.rollDice(newRollId()) ??
          <String, dynamic>{'ok': false, 'error': 'Not connected.'};
      if (reply['ok'] != true) {
        _rolling = false;
        _setError('${reply['error'] ?? 'Could not roll the dice.'}');
        return;
      }
      final dynamic state = reply['state'];
      if (state is Map) {
        _handleRoomUpdate(RoomState.fromJson(state.cast<String, dynamic>()));
      } else {
        _rolling = false;
      }
      notifyListeners();
      return;
    }

    if (_busyTurn) return;
    _busyTurn = true;
    try {
      await _localRoll();
    } finally {
      _busyTurn = false;
    }
  }

  Future<void> _localRoll() async {
    final RoomState? current = _room;
    if (current == null) return;
    final int seat = current.turnSeat;
    final int dice = 1 + Random.secure().nextInt(6);
    app.feedbackTap();

    _addLog('${_nameOf(seat)} rolled $dice');
    _rolling = true;
    _room = current.copyWith(
      dice: dice,
      awaitingMove: false,
      sixStreak: _sixStreak,
      turnDeadline: _deadline,
      log: _log,
      version: current.version + 1,
    );
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 430));
    if (_disposed || _room == null) return;
    _rolling = false;

    if (dice == 6) {
      _sixStreak = seat == _sixStreakSeat ? _sixStreak + 1 : 1;
      _sixStreakSeat = seat;
      _sixesBySeat[seat] += 1;
    } else {
      _sixStreak = 0;
      _sixStreakSeat = -1;
    }

    if (_sixStreak >= 3) {
      _sixStreak = 0;
      _sixStreakSeat = -1;
      _notice = 'Three sixes in a row — ${_nameOf(seat)}\'s turn is cancelled.';
      _room = _room?.copyWith(dice: null, awaitingMove: false, sixStreak: 0);
      notifyListeners();
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (_disposed) return;
      _passTurn();
      return;
    }

    final RoomState r = _room!;
    final LudoEngine engine = _engineFor(r);
    final List<MoveOption> moves = engine.legalMoves(seat, dice);

    if (moves.isEmpty) {
      _notice = 'Not a legal move';
      _addLog('${_nameOf(seat)} has no legal move');
      _room = r.copyWith(
        dice: dice,
        awaitingMove: false,
        sixStreak: _sixStreak,
        log: _log,
      );
      notifyListeners();
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      if (_disposed || _room == null) return;
      _passTurn();
      return;
    }

    if (_sixStreak > 0) {
      _addLog('$dice — ${_nameOf(seat)} rolls again');
    }
    _room = r.copyWith(
      awaitingMove: true,
      dice: dice,
      sixStreak: _sixStreak,
      turnDeadline: _deadline,
      version: r.version + 1,
    );
    notifyListeners();

    if (moves.length == 1) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (_disposed) return;
      _localMove(seat, dice, moves.first.tokenIndex);
    } else if (_isBot(seat)) {
      final MoveOption? choice = BotBrain.choose(engine, seat, dice);
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (_disposed || choice == null) return;
      _localMove(seat, dice, choice.tokenIndex);
    }
  }

  /// Called from the UI when a highlighted token is tapped.
  Future<void> moveToken(int tokenIndex) async {
    final RoomState? r = _room;
    if (r == null || !r.isPlaying || r.dice == null) return;
    if (isOnline) {
      if (!isMyTurn) return;
      final Map<String, dynamic> reply =
          await _socket?.moveToken(tokenIndex, moveId: newMoveId()) ??
              <String, dynamic>{'ok': false, 'error': 'Not connected.'};
      if (reply['ok'] != true) {
        _setError('${reply['error'] ?? 'That move was rejected.'}');
        return;
      }
      final dynamic state = reply['state'];
      if (state is Map) {
        _handleRoomUpdate(RoomState.fromJson(state.cast<String, dynamic>()));
      }
      return;
    }
    if (_busyTurn) return;
    if (!movableTokens.contains(tokenIndex)) {
      _notice = 'That token cannot move with a ${r.dice}.';
      notifyListeners();
      return;
    }
    _selectedToken = tokenIndex;
    notifyListeners();
    _localMove(r.turnSeat, r.dice!, tokenIndex);
  }

  void _localMove(int seat, int dice, int tokenIndex) {
    final RoomState? r = _room;
    if (r == null) return;
    final LudoEngine engine = _engineFor(r);
    final MoveOutcome outcome;
    try {
      outcome = engine.apply(seat: seat, dice: dice, tokenIndex: tokenIndex);
    } catch (_) {
      return;
    }
    _selectedToken = null;

    if (outcome.captured) {
      _killsBySeat[seat] += 1;
      final int capturedSeat = outcome.move.capturedSeat!;
      _addLog('${_nameOf(seat)} cut ${_nameOf(capturedSeat)}\'s token!');
      _notice = '${_nameOf(seat)} sent ${_nameOf(capturedSeat)} home!';
      app.feedbackTap();
    } else if (outcome.reachedHome) {
      _addLog('${_nameOf(seat)} brought a token home');
    } else {
      _addLog('${_nameOf(seat)} moved');
    }
    _sixStreak = dice == 6 ? _sixStreak : 0;

    if (outcome.winnerSeat != null) {
      _finish(winnerSeat: outcome.winnerSeat!, tokens: outcome.tokens);
      return;
    }

    if (outcome.extraTurn) {
      _room = r.copyWith(
        tokens: outcome.tokens,
        dice: null,
        awaitingMove: false,
        sixStreak: _sixStreak,
        turnDeadline: _deadline,
        log: _log,
        version: r.version + 1,
      );
      notifyListeners();
      _scheduleBot(
        delay: outcome.captured
            ? const Duration(milliseconds: 2800)
            : Duration(milliseconds: 1100 + dice * 240),
      );
      return;
    }

    int next = engine.nextSeat(seat);
    if (r.players.length >= 2) {
      for (int k = 0; k < 4 && r.playerBySeat(next) == null; k++) {
        next = engine.nextSeat(next);
      }
    }
    _sixStreak = 0;
    _sixStreakSeat = -1;
    _room = r.copyWith(
      tokens: outcome.tokens,
      turn: next,
      dice: null,
      awaitingMove: false,
      sixStreak: 0,
      turnDeadline: _deadline,
      log: _log,
      version: r.version + 1,
    );
    _secondsLeft = AppConfig.turnSeconds;
    notifyListeners();
    _scheduleBot(
      delay: outcome.captured
          ? const Duration(milliseconds: 2800)
          : Duration(milliseconds: 1100 + dice * 240),
    );
  }

  void _passTurn() {
    final RoomState? r = _room;
    if (r == null) return;
    final LudoEngine engine = _engineFor(r);
    final int next = engine.nextSeat(r.turnSeat);
    _sixStreak = 0;
    _sixStreakSeat = -1;
    _room = r.copyWith(
      turn: next,
      dice: null,
      awaitingMove: false,
      sixStreak: 0,
      turnDeadline: _deadline,
      version: r.version + 1,
    );
    _secondsLeft = AppConfig.turnSeconds;
    notifyListeners();
    _scheduleBot();
  }

  void _scheduleBot({Duration delay = const Duration(milliseconds: 900)}) {
    _botTimer?.cancel();
    final RoomState? r = _room;
    if (r == null || !r.isPlaying || isOnline || _disposed) return;
    final bool bot = _isBot(r.turnSeat);
    if (!bot) return;
    final bool mustRoll = r.dice == null && !r.awaitingMove;
    if (!mustRoll) return;
    _botTimer = Timer(delay, () {
      if (_disposed) return;
      final RoomState? current = _room;
      if (current == null || !current.isPlaying) return;
      if (!_isBot(current.turnSeat)) return;
      if (current.dice != null || current.awaitingMove) return;
      unawaited(roll());
    });
  }

  void _finish({
    required int winnerSeat,
    required List<List<int>> tokens,
  }) {
    final RoomState? r = _room;
    if (r == null) return;
    final LudoEngine finished = LudoEngine(
      playerCount: r.playerCount,
      unlockWithSixOnly: app.unlockWithSixOnly,
      tokens: tokens,
    );
    final List<int> ranking = finished.ranking(winnerSeat: winnerSeat);
    _roomWinsBySeat[winnerSeat] = (_roomWinsBySeat[winnerSeat] ?? 0) + 1;
    _addLog('${_nameOf(winnerSeat)} wins the game');
    _room = r.copyWith(
      status: 'finished',
      tokens: tokens,
      winnerSeat: winnerSeat,
      ranking: ranking,
      dice: null,
      awaitingMove: false,
      turnDeadline: 0,
      log: _log,
      version: r.version + 1,
    );
    notifyListeners();
    _recordStats(winnerSeat);
  }

  void _recordStats(int winnerSeat) {
    if (_statsRecorded) return;
    final RoomState? r = _room;
    if (r == null) return;
    _statsRecorded = true;
    final bool hasMine = r.players.any((RoomPlayer p) => p.uid == app.uid);
    final bool won = winnerSeat == _mySeat;
    final List<LeaderboardEntry> opponents = <LeaderboardEntry>[
      for (final RoomPlayer p in r.players)
        if (p.uid != app.uid)
          LeaderboardEntry(
            uid: p.uid,
            name: p.name,
            wins: winnerSeat == p.seat ? 1 : 0,
            gamesPlayed: 1,
            sixes: p.bot && p.seat < 4 ? _sixesBySeat[p.seat] : 0,
            kills: p.bot && p.seat < 4 ? _killsBySeat[p.seat] : 0,
          ),
    ];
    final bool seatValid = _mySeat >= 0 && _mySeat < 4;
    unawaited(app.recordGame(
      won: won,
      sixesRolled: hasMine && seatValid ? _sixesBySeat[_mySeat] : 0,
      captures: hasMine && seatValid ? _killsBySeat[_mySeat] : 0,
      opponents: opponents,
    ));
    unawaited(SavedRoomsStore.instance.recordMatch(
      code: r.code,
      players: r.players,
      winnerSeat: winnerSeat,
    ));
  }

  // ------------------------------------------------------------------- chat

  void _appendChat(ChatMessage message) {
    chat.add(message);
  }

  Future<void> sendChat(String text, {String type = 'text'}) async {
    final String cleaned = ChatGuard.clean(text);
    final String? problem = ChatGuard.validate(cleaned);
    if (problem != null) {
      _error = problem;
      notifyListeners();
      return;
    }
    final RoomState? r = _room;
    if (r == null) return;

    if (!isOnline) {
      _appendChat(ChatMessage(
        uid: app.uid,
        name: app.name,
        text: cleaned,
        ts: DateTime.now().millisecondsSinceEpoch,
        type: type,
      ));
      _maybeBotReply();
      return;
    }

    // Three attempts, then a clear error — the message is never silently lost.
    final bool sent = await retrySend(
      () async {
        final Map<String, dynamic> reply =
            await _socket?.sendChat(cleaned, type: type) ??
                <String, dynamic>{'ok': false};
        return reply['ok'] == true;
      },
      onAttempt: (int attempt) => pendingChat.value = attempt,
    );
    pendingChat.value = 0;
    if (!sent) {
      _error = 'Message not sent. Check your connection and try again.';
      notifyListeners();
    }
  }

  void _maybeBotReply() {
    final RoomState? r = _room;
    if (r == null || !r.players.any((RoomPlayer p) => p.bot)) return;
    if (Random().nextDouble() > 0.6) return;
    final List<RoomPlayer> bots = r.players.where((RoomPlayer p) => p.bot).toList();
    final RoomPlayer bot = bots[Random().nextInt(bots.length)];
    const List<String> replies = <String>[
      'Nice move! 😄',
      'Your turn, hurry up ⏳',
      'Oops, my token! 😅',
      'Rematch after this? 🔁',
      'Good game so far 🎲',
      'Send me a 6 please 🙏',
    ];
    Timer(const Duration(milliseconds: 1300), () {
      if (_disposed || _room == null) return;
      _appendChat(ChatMessage(
        uid: bot.uid,
        name: bot.name,
        text: replies[Random().nextInt(replies.length)],
        ts: DateTime.now().millisecondsSinceEpoch,
      ));
    });
  }

  // ---------------------------------------------------------------- rematch

  Future<void> rematch() async {
    final RoomState? r = _room;
    if (r == null) return;
    if (isOnline) {
      final Map<String, dynamic> reply = await _socket?.rematch() ??
          <String, dynamic>{'ok': false, 'error': 'Not connected.'};
      if (reply['ok'] != true) {
        _setError('${reply['error'] ?? 'Could not start a rematch.'}');
        return;
      }
      final dynamic state = reply['state'];
      if (state is Map) {
        _handleRoomUpdate(RoomState.fromJson(state.cast<String, dynamic>()));
      }
      return;
    }
    _statsRecorded = false;
    _sixStreak = 0;
    _sixStreakSeat = -1;
    _sixesBySeat = <int>[0, 0, 0, 0];
    _killsBySeat = <int>[0, 0, 0, 0];
    _roomWinsBySeat.clear();
    _log = <String>['Rematch started'];
    _room = r.copyWith(
      status: 'playing',
      tokens: _freshTokens(),
      turn: r.players.first.seat,
      dice: null,
      awaitingMove: false,
      sixStreak: 0,
      winnerSeat: null,
      ranking: <int>[],
      log: _log,
      version: r.version + 1,
      turnDeadline: _deadline,
    );
    _secondsLeft = AppConfig.turnSeconds;
    notifyListeners();
    _scheduleBot();
  }

  Future<void> leaveRoom() async {
    if (isOnline) {
      try {
        await _socket?.leave();
      } catch (_) {}
    }
    resetRoom();
  }

  void resetRoom({bool notify = true}) {
    _botTimer?.cancel();
    _botTimer = null;
    _busyTurn = false;
    _rolling = false;
    _statsRecorded = false;
    _selectedToken = null;
    _secondsLeft = 0;
    _room = null;
    _mySeat = -1;
    _error = null;
    _notice = null;
    _log = <String>[];
    _sixStreak = 0;
    _sixStreakSeat = -1;
    pendingChat.value = 0;
    chat.clear();
    _socket?.detachRoom();
    if (notify) notifyListeners();
  }

  // ---------------------------------------------------------------- online

  void _handleRoomUpdate(RoomState state) {
    final RoomState? previous = _room;
    // A reconnect (or the 5 s sync) can repeat the snapshot we already render.
    final bool sameVersion =
        previous != null && previous.version == state.version && !state.isFinished;
    _room = state;
    if (state.chat.isNotEmpty) chat.mergeAll(state.chat);
    final RoomPlayer? mine = state.playerById(app.uid);
    if (mine != null) {
      _mySeat = mine.seat;
    }
    if (previous != null && previous.version != state.version) {
      if (state.dice != null && previous.dice == null) {
        _rolling = true;
        Timer(const Duration(milliseconds: 450), () {
          if (_disposed) return;
          _rolling = false;
          notifyListeners();
        });
      }
    }
    if (state.isFinished && (previous == null || !previous.isFinished)) {
      _secondsLeft = 0;
      if (state.winnerSeat != null) {
        final int w = state.winnerSeat!;
        _roomWinsBySeat[w] = (_roomWinsBySeat[w] ?? 0) + 1;
      }
      _recordStats(state.winnerSeat ?? -1);
    }
    if (state.isPlaying) {
      _secondsLeft = state.secondsLeft;
    }
    _error = null;
    if (sameVersion) return;
    notifyListeners();
  }

  void startTicker() {
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  void _onTick() {
    if (_disposed) return;
    final RoomState? r = _room;
    if (r == null || !r.isPlaying) return;
    final int left = r.secondsLeft;
    if (left != _secondsLeft) {
      _secondsLeft = left;
      notifyListeners();
    }
    if (left > 0) return;
    if (isOnline) return; // the server enforces the clock
    _handleTimeout();
  }

  void _handleTimeout() {
    final RoomState? r = _room;
    if (r == null || !r.isPlaying || _busyTurn) return;
    if (r.awaitingMove && r.dice != null) {
      final List<MoveOption> moves = _engineFor(r).legalMoves(r.turnSeat, r.dice!);
      if (moves.isNotEmpty) {
        _notice = 'Time up — auto-playing ${_nameOf(r.turnSeat)}\'s move.';
        notifyListeners();
        _localMove(r.turnSeat, r.dice!, moves.first.tokenIndex);
      } else {
        _passTurn();
      }
      return;
    }
    _notice = 'Time up — rolling for ${_nameOf(r.turnSeat)}.';
    notifyListeners();
    unawaited(roll());
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _botTimer?.cancel();
    _stateSub?.cancel();
    _chatSub?.cancel();
    _connSub?.cancel();
    _errSub?.cancel();
    _socket?.dispose();
    super.dispose();
  }

  static int _int(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? -1;
  }
}
