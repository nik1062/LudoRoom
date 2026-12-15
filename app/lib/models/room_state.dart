import '../game/ludo_engine.dart';

/// A player sitting in a room (or a bot in offline mode).
class RoomPlayer {
  const RoomPlayer({
    required this.uid,
    required this.name,
    required this.seat,
    this.ready = false,
    this.connected = true,
    this.bot = false,
    this.wins = 0,
    this.gamesPlayed = 0,
    this.sixes = 0,
    this.kills = 0,
  });

  final String uid;
  final String name;
  final int seat;
  final bool ready;
  final bool connected;
  final bool bot;
  final int wins;
  final int gamesPlayed;
  final int sixes;
  final int kills;

  String get initial {
    final String n = name.trim();
    if (n.isEmpty) return '?';
    return String.fromCharCode(n.runes.first).toUpperCase();
  }

  RoomPlayer copyWith({
    String? name,
    bool? ready,
    bool? connected,
    bool? bot,
    int? wins,
    int? gamesPlayed,
    int? sixes,
    int? kills,
  }) =>
      RoomPlayer(
        uid: uid,
        name: name ?? this.name,
        seat: seat,
        ready: ready ?? this.ready,
        connected: connected ?? this.connected,
        bot: bot ?? this.bot,
        wins: wins ?? this.wins,
        gamesPlayed: gamesPlayed ?? this.gamesPlayed,
        sixes: sixes ?? this.sixes,
        kills: kills ?? this.kills,
      );

  factory RoomPlayer.fromJson(Map<String, dynamic> json) => RoomPlayer(
        uid: (json['uid'] ?? '').toString(),
        name: (json['name'] ?? 'Player').toString(),
        seat: _int(json['seat']),
        ready: json['ready'] == true,
        connected: json['connected'] != false,
        bot: json['bot'] == true,
        wins: _int(json['wins']),
        gamesPlayed: _int(json['gamesPlayed']),
        sixes: _int(json['sixes']),
        kills: _int(json['kills']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'uid': uid,
        'name': name,
        'seat': seat,
        'ready': ready,
        'connected': connected,
        'bot': bot,
        'wins': wins,
        'gamesPlayed': gamesPlayed,
        'sixes': sixes,
        'kills': kills,
      };

  static int _int(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }
}

class ChatMessage {
  const ChatMessage({
    required this.uid,
    required this.name,
    required this.text,
    required this.ts,
    this.type = 'text',
  });

  final String uid;
  final String name;
  final String text;
  final int ts;
  final String type; // 'text' | 'emoji' | 'system'

  bool get isSystem => type == 'system';

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        uid: (json['uid'] ?? '').toString(),
        name: (json['name'] ?? 'Player').toString(),
        text: (json['text'] ?? '').toString(),
        ts: RoomPlayer._int(json['ts']),
        type: (json['type'] ?? 'text').toString(),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'uid': uid,
        'name': name,
        'text': text,
        'ts': ts,
        'type': type,
      };
}

/// Complete snapshot of a game room. The server sends this on every change.
class RoomState {
  const RoomState({
    required this.code,
    required this.hostId,
    required this.status,
    required this.players,
    required this.tokens,
    this.turn = 0,
    this.dice,
    this.awaitingMove = false,
    this.sixStreak = 0,
    this.winnerSeat,
    this.ranking = const <int>[],
    this.chat = const <ChatMessage>[],
    this.log = const <String>[],
    this.turnDeadline = 0,
    this.version = 0,
  });

  final String code;
  final String hostId;
  final String status; // lobby | playing | finished
  final List<RoomPlayer> players;
  final List<List<int>> tokens;
  final int turn;
  final int? dice;
  final bool awaitingMove;
  final int sixStreak;
  final int? winnerSeat;
  final List<int> ranking;
  final List<ChatMessage> chat;
  final List<String> log;
  final int turnDeadline;
  final int version;

  int get playerCount => players.length;
  bool get isLobby => status == 'lobby';
  bool get isPlaying => status == 'playing';
  bool get isFinished => status == 'finished';

  RoomPlayer? playerBySeat(int seat) {
    for (final RoomPlayer p in players) {
      if (p.seat == seat) return p;
    }
    return null;
  }

  RoomPlayer? playerById(String uid) {
    for (final RoomPlayer p in players) {
      if (p.uid == uid) return p;
    }
    return null;
  }

  List<int> get seats => players.map((RoomPlayer p) => p.seat).toList()..sort();

  int get turnSeat {
    if (players.any((RoomPlayer p) => p.seat == turn)) return turn;
    return players.isEmpty ? 0 : players.first.seat;
  }

  RoomPlayer? get turnPlayer => playerBySeat(turnSeat);

  int get secondsLeft {
    if (turnDeadline <= 0) return 0;
    final int ms = turnDeadline - DateTime.now().millisecondsSinceEpoch;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  LudoEngine toEngine({bool unlockWithSixOnly = false}) => LudoEngine(
        playerCount: playerCount < 2 ? 2 : playerCount,
        unlockWithSixOnly: unlockWithSixOnly,
        tokens: List<List<int>>.generate(
          4,
          (int s) => List<int>.from(
            s < tokens.length ? tokens[s] : const <int>[-1, -1, -1, -1],
          ),
          growable: false,
        ),
      );

  RoomState copyWith({
    String? code,
    String? hostId,
    String? status,
    List<RoomPlayer>? players,
    List<List<int>>? tokens,
    int? turn,
    Object? dice = _unset,
    bool? awaitingMove,
    int? sixStreak,
    Object? winnerSeat = _unset,
    List<int>? ranking,
    List<ChatMessage>? chat,
    List<String>? log,
    int? turnDeadline,
    int? version,
  }) =>
      RoomState(
        code: code ?? this.code,
        hostId: hostId ?? this.hostId,
        status: status ?? this.status,
        players: players ?? this.players,
        tokens: tokens ?? this.tokens,
        turn: turn ?? this.turn,
        dice: identical(dice, _unset) ? this.dice : dice as int?,
        awaitingMove: awaitingMove ?? this.awaitingMove,
        sixStreak: sixStreak ?? this.sixStreak,
        winnerSeat:
            identical(winnerSeat, _unset) ? this.winnerSeat : winnerSeat as int?,
        ranking: ranking ?? this.ranking,
        chat: chat ?? this.chat,
        log: log ?? this.log,
        turnDeadline: turnDeadline ?? this.turnDeadline,
        version: version ?? this.version,
      );

  static const Object _unset = Object();

  factory RoomState.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawPlayers =
        (json['players'] as List<dynamic>? ?? <dynamic>[]);
    final List<RoomPlayer> players = rawPlayers
        .map((dynamic e) => RoomPlayer.fromJson(
              (e as Map<dynamic, dynamic>).cast<String, dynamic>(),
            ))
        .toList()
      ..sort((RoomPlayer a, RoomPlayer b) => a.seat.compareTo(b.seat));

    final List<List<int>> tokens = List<List<int>>.generate(4, (int s) {
      final dynamic raw = s < (json['tokens'] as List<dynamic>? ?? <dynamic>[]).length
          ? (json['tokens'] as List<dynamic>)[s]
          : null;
      if (raw is List) {
        final List<int> row = raw
            .map((dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? -1)
            .toList();
        while (row.length < kTokensPerPlayer) {
          row.add(-1);
        }
        return row;
      }
      return List<int>.filled(kTokensPerPlayer, -1);
    }, growable: false);

    final List<dynamic> rawChat = (json['chat'] as List<dynamic>? ?? <dynamic>[]);
    final List<ChatMessage> chat = rawChat
        .map((dynamic e) => ChatMessage.fromJson(
              (e as Map<dynamic, dynamic>).cast<String, dynamic>(),
            ))
        .toList();

    return RoomState(
      code: (json['code'] ?? '').toString(),
      hostId: (json['hostId'] ?? '').toString(),
      status: (json['status'] ?? 'lobby').toString(),
      players: players,
      tokens: tokens,
      turn: RoomPlayer._int(json['turn']),
      dice: json['dice'] == null ? null : RoomPlayer._int(json['dice']),
      awaitingMove: json['awaitingMove'] == true,
      sixStreak: RoomPlayer._int(json['sixStreak']),
      winnerSeat: json['winnerSeat'] == null ? null : RoomPlayer._int(json['winnerSeat']),
      ranking: (json['ranking'] as List<dynamic>? ?? <dynamic>[])
          .map((dynamic v) => RoomPlayer._int(v))
          .toList(),
      chat: chat,
      log: (json['log'] as List<dynamic>? ?? <dynamic>[])
          .map((dynamic v) => v.toString())
          .toList(),
      turnDeadline: RoomPlayer._int(json['turnDeadline']),
      version: RoomPlayer._int(json['version']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'code': code,
        'hostId': hostId,
        'status': status,
        'players': players.map((RoomPlayer p) => p.toJson()).toList(),
        'tokens': tokens,
        'turn': turn,
        'dice': dice,
        'awaitingMove': awaitingMove,
        'sixStreak': sixStreak,
        'winnerSeat': winnerSeat,
        'ranking': ranking,
        'chat': chat.map((ChatMessage c) => c.toJson()).toList(),
        'log': log,
        'turnDeadline': turnDeadline,
        'version': version,
      };
}
