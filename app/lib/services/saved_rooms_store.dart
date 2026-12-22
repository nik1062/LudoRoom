import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:ludo_room/models/room_state.dart';
import 'package:ludo_room/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RoomLeaderboardEntry {
  const RoomLeaderboardEntry({
    required this.uid,
    required this.name,
    this.games = 0,
    this.wins = 0,
    this.losses = 0,
    this.draws = 0,
  });

  final String uid;
  final String name;
  final int games;
  final int wins;
  final int losses;
  final int draws;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'uid': uid,
        'name': name,
        'games': games,
        'wins': wins,
        'losses': losses,
        'draws': draws,
      };

  factory RoomLeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return RoomLeaderboardEntry(
      uid: '${json['uid'] ?? ''}',
      name: '${json['name'] ?? 'Player'}',
      games: (json['games'] as num?)?.toInt() ?? 0,
      wins: (json['wins'] as num?)?.toInt() ?? 0,
      losses: (json['losses'] as num?)?.toInt() ?? 0,
      draws: (json['draws'] as num?)?.toInt() ?? 0,
    );
  }
}

class SavedRoomRecord {
  const SavedRoomRecord({
    required this.code,
    required this.playerCount,
    required this.lastActivity,
    required this.online,
    this.leaderboard = const <RoomLeaderboardEntry>[],
  });

  final String code;
  final int playerCount;
  final int lastActivity;
  final bool online;
  final List<RoomLeaderboardEntry> leaderboard;

  SavedRoomRecord copyWith({
    int? playerCount,
    int? lastActivity,
    bool? online,
    List<RoomLeaderboardEntry>? leaderboard,
  }) {
    return SavedRoomRecord(
      code: code,
      playerCount: playerCount ?? this.playerCount,
      lastActivity: lastActivity ?? this.lastActivity,
      online: online ?? this.online,
      leaderboard: leaderboard ?? this.leaderboard,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'code': code,
        'playerCount': playerCount,
        'lastActivity': lastActivity,
        'online': online,
        'leaderboard': leaderboard.map((RoomLeaderboardEntry e) => e.toJson()).toList(),
      };

  factory SavedRoomRecord.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawLb = (json['leaderboard'] as List<dynamic>?) ?? <dynamic>[];
    return SavedRoomRecord(
      code: '${json['code'] ?? ''}',
      playerCount: (json['playerCount'] as num?)?.toInt() ?? 4,
      lastActivity: (json['lastActivity'] as num?)?.toInt() ?? 0,
      online: json['online'] == true,
      leaderboard: rawLb
          .whereType<Map<dynamic, dynamic>>()
          .map((Map<dynamic, dynamic> m) =>
              RoomLeaderboardEntry.fromJson(m.cast<String, dynamic>()))
          .toList(),
    );
  }
}

class SavedRoomsStore extends ChangeNotifier {
  SavedRoomsStore._();
  static final SavedRoomsStore instance = SavedRoomsStore._();

  static const String _prefsKey = 'saved_rooms_v1';
  final Map<String, SavedRoomRecord> _rooms = <String, SavedRoomRecord>{};
  bool _loaded = false;

  List<SavedRoomRecord> get rooms {
    final List<SavedRoomRecord> list = _rooms.values.toList()
      ..sort((SavedRoomRecord a, SavedRoomRecord b) =>
          b.lastActivity.compareTo(a.lastActivity));
    return list;
  }

  List<RoomLeaderboardEntry> leaderboardFor(String code) {
    final List<RoomLeaderboardEntry> list =
        List<RoomLeaderboardEntry>.from(_rooms[code]?.leaderboard ?? <RoomLeaderboardEntry>[]);
    list.sort((RoomLeaderboardEntry a, RoomLeaderboardEntry b) {
      final int w = b.wins.compareTo(a.wins);
      return w != 0 ? w : b.games.compareTo(a.games);
    });
    return list;
  }

  Future<void> init() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final dynamic decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final dynamic item in decoded) {
            if (item is Map) {
              final SavedRoomRecord r =
                  SavedRoomRecord.fromJson(item.cast<String, dynamic>());
              if (r.code.isNotEmpty) _rooms[r.code] = r;
            }
          }
        }
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _persist() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String encoded = jsonEncode(
        rooms.take(20).map((SavedRoomRecord r) => r.toJson()).toList(),
      );
      await prefs.setString(_prefsKey, encoded);
    } catch (_) {}
  }

  Future<void> saveRoom({
    required String code,
    required int playerCount,
    required bool online,
  }) async {
    await init();
    final SavedRoomRecord? existing = _rooms[code];
    _rooms[code] = SavedRoomRecord(
      code: code,
      playerCount: playerCount,
      lastActivity: DateTime.now().millisecondsSinceEpoch,
      online: online,
      leaderboard: existing?.leaderboard ?? <RoomLeaderboardEntry>[],
    );
    await _persist();
    notifyListeners();
  }

  Future<void> recordMatch({
    required String code,
    required List<RoomPlayer> players,
    required int? winnerSeat,
  }) async {
    await init();
    final SavedRoomRecord existing = _rooms[code] ??
        SavedRoomRecord(
          code: code,
          playerCount: players.length,
          lastActivity: DateTime.now().millisecondsSinceEpoch,
          online: false,
        );
    final Map<String, RoomLeaderboardEntry> byUid = <String, RoomLeaderboardEntry>{
      for (final RoomLeaderboardEntry e in existing.leaderboard) e.uid: e,
    };
    final bool isDraw = winnerSeat == null;
    for (final RoomPlayer p in players) {
      final RoomLeaderboardEntry? prev = byUid[p.uid];
      final bool won = !isDraw && p.seat == winnerSeat;
      final bool lost = !isDraw && p.seat != winnerSeat;
      byUid[p.uid] = RoomLeaderboardEntry(
        uid: p.uid,
        name: p.name,
        games: (prev?.games ?? 0) + 1,
        wins: (prev?.wins ?? 0) + (won ? 1 : 0),
        losses: (prev?.losses ?? 0) + (lost ? 1 : 0),
        draws: (prev?.draws ?? 0) + (isDraw ? 1 : 0),
      );
    }
    _rooms[code] = existing.copyWith(
      lastActivity: DateTime.now().millisecondsSinceEpoch,
      leaderboard: byUid.values.toList(),
    );
    await _persist();
    notifyListeners();
  }

  Future<void> deleteRoom(String code) async {
    await init();
    _rooms.remove(code);
    await _persist();
    notifyListeners();

    final String? token = AppState.instance.sessionToken;
    if (token == null || token.isEmpty) return;
    HttpClient? client;
    try {
      final Uri uri = Uri.parse(AppState.instance.serverUrl).replace(
        path: '/rooms/saved/$code',
      );
      client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
      final HttpClientRequest req = await client.deleteUrl(uri);
      req.headers.set('x-session-token', token);
      await req.close().timeout(const Duration(seconds: 4));
    } catch (_) {
    } finally {
      client?.close(force: true);
    }
  }

  Future<void> syncFromServer() async {
    await init();
    final String? token = AppState.instance.sessionToken;
    if (token == null || token.isEmpty) return;
    HttpClient? client;
    try {
      final Uri uri = Uri.parse(AppState.instance.serverUrl).replace(
        path: '/rooms/saved',
      );
      client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
      final HttpClientRequest req = await client.getUrl(uri);
      req.headers.set('x-session-token', token);
      final HttpClientResponse res =
          await req.close().timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final dynamic json =
            jsonDecode(await res.transform(utf8.decoder).join());
        if (json is Map<String, dynamic> && json['ok'] == true) {
          final List<dynamic> list = (json['rooms'] as List<dynamic>?) ?? <dynamic>[];
          for (final dynamic item in list) {
            if (item is Map) {
              final String code = '${item['code'] ?? ''}';
              if (code.isEmpty) continue;
              final SavedRoomRecord? prev = _rooms[code];
              _rooms[code] = SavedRoomRecord(
                code: code,
                playerCount: (item['playerCount'] as num?)?.toInt() ?? 4,
                lastActivity: (item['lastActivity'] as num?)?.toInt() ??
                    DateTime.now().millisecondsSinceEpoch,
                online: true,
                leaderboard: prev?.leaderboard ?? <RoomLeaderboardEntry>[],
              );
            }
          }
          await _persist();
          notifyListeners();
        }
      }
    } catch (_) {
    } finally {
      client?.close(force: true);
    }
  }

  Future<List<RoomLeaderboardEntry>> fetchRoomLeaderboard(String code) async {
    await init();
    final String? token = AppState.instance.sessionToken;
    if (token != null && token.isNotEmpty) {
      HttpClient? client;
      try {
        final Uri uri = Uri.parse(AppState.instance.serverUrl).replace(
          path: '/rooms/$code/leaderboard',
        );
        client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
        final HttpClientRequest req = await client.getUrl(uri);
        req.headers.set('x-session-token', token);
        final HttpClientResponse res =
            await req.close().timeout(const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final dynamic json =
              jsonDecode(await res.transform(utf8.decoder).join());
          if (json is Map<String, dynamic> && json['ok'] == true) {
            final List<dynamic> raw =
                (json['entries'] as List<dynamic>?) ?? <dynamic>[];
            final List<RoomLeaderboardEntry> entries = raw
                .whereType<Map<dynamic, dynamic>>()
                .map((Map<dynamic, dynamic> m) =>
                    RoomLeaderboardEntry.fromJson(m.cast<String, dynamic>()))
                .toList();
            final SavedRoomRecord? prev = _rooms[code];
            if (prev != null) {
              _rooms[code] = prev.copyWith(leaderboard: entries);
              await _persist();
              notifyListeners();
            }
            return entries;
          }
        }
      } catch (_) {
      } finally {
        client?.close(force: true);
      }
    }
    return leaderboardFor(code);
  }
}
