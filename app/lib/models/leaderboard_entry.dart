/// One row on the leaderboard (F-6.1: wins, kills/captures, sixes).
class LeaderboardEntry {
  const LeaderboardEntry({
    required this.uid,
    required this.name,
    this.wins = 0,
    this.gamesPlayed = 0,
    this.sixes = 0,
    this.kills = 0,
    this.isMe = false,
  });

  static int parseInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }

  final String uid;
  final String name;
  final int wins;
  final int gamesPlayed;
  final int sixes;
  final int kills;
  final bool isMe;

  double get winRate => gamesPlayed == 0 ? 0 : wins / gamesPlayed;

  LeaderboardEntry copyWith({
    String? name,
    int? wins,
    int? gamesPlayed,
    int? sixes,
    int? kills,
    bool? isMe,
  }) =>
      LeaderboardEntry(
        uid: uid,
        name: name ?? this.name,
        wins: wins ?? this.wins,
        gamesPlayed: gamesPlayed ?? this.gamesPlayed,
        sixes: sixes ?? this.sixes,
        kills: kills ?? this.kills,
        isMe: isMe ?? this.isMe,
      );

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) =>
      LeaderboardEntry(
        uid: (json['uid'] ?? '').toString(),
        name: (json['name'] ?? 'Player').toString(),
        wins: parseInt(json['wins']),
        gamesPlayed: parseInt(json['gamesPlayed']),
        sixes: parseInt(json['sixes']),
        kills: parseInt(json['kills']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'uid': uid,
        'name': name,
        'wins': wins,
        'gamesPlayed': gamesPlayed,
        'sixes': sixes,
        'kills': kills,
      };
}
