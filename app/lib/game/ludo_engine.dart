/// Pure Ludo rules engine.
///
/// The exact same rules are implemented in `server/ludo-engine.js`; the Dart
/// copy powers offline play and the unit tests, the Node copy is authoritative
/// for online games.
///
/// Position model (per token):
///   -1        → in the base (yard)
///    0..50    → steps travelled on the 52 cell ring, relative to own start
///   51..55    → the five home-column cells
///   56        → home (finished)
library;

const int kRingLength = 52;
const int kHomeStep = 56;
const int kFirstHomeStep = 51;
const int kTokensPerPlayer = 4;

/// Ring index of the first cell of every seat (0 red, 1 green, 2 yellow, 3 blue).
const List<int> kSeatStart = <int>[13, 26, 39, 0];

/// Cells where tokens cannot be captured (4 starts + 4 star cells).
const Set<int> kSafeRing = <int>{0, 8, 13, 21, 26, 34, 39, 47};

/// Seats used for a given player count. 2 players sit opposite each other.
List<int> seatsFor(int playerCount) {
  if (playerCount <= 2) return const <int>[0, 2];
  if (playerCount == 3) return const <int>[0, 1, 2];
  return const <int>[0, 1, 2, 3];
}

class MoveOption {
  const MoveOption({
    required this.tokenIndex,
    required this.from,
    required this.to,
    this.capturedSeat,
    this.capturedTokenIndex,
  });

  final int tokenIndex;
  final int from;
  final int to;
  final int? capturedSeat;
  final int? capturedTokenIndex;

  bool get captures => capturedSeat != null && capturedTokenIndex != null;
  bool get reachesHome => to == kHomeStep;
  bool get opensToken => from == -1;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'token': tokenIndex,
        'from': from,
        'to': to,
        'capturedSeat': capturedSeat,
        'capturedToken': capturedTokenIndex,
      };
}

class MoveOutcome {
  const MoveOutcome({
    required this.tokens,
    required this.move,
    required this.extraTurn,
    required this.winnerSeat,
  });

  final List<List<int>> tokens;
  final MoveOption move;
  final bool extraTurn;
  final int? winnerSeat;

  bool get captured => move.captures;
  bool get reachedHome => move.reachesHome;
}

class LudoEngine {
  LudoEngine({
    this.playerCount = 4,
    this.unlockWithSixOnly = false,
    List<List<int>>? tokens,
  })  : seats = seatsFor(playerCount),
        tokens = tokens ??
            List<List<int>>.generate(
              4,
              (int seat) => List<int>.filled(
                kTokensPerPlayer,
                -1,
                growable: false,
              ),
              growable: false,
            );

  final int playerCount;

  /// Classic rule: a token may only leave the base on a six.
  final bool unlockWithSixOnly;

  final List<int> seats;
  final List<List<int>> tokens;

  static int ringIndexOf(int seat, int step) =>
      (kSeatStart[seat % 4] + step) % kRingLength;

  static bool isSafeRing(int ringIndex) => kSafeRing.contains(ringIndex);

  static bool isActiveSeatFor(int playerCount, int seat) =>
      seatsFor(playerCount).contains(seat);

  bool isActive(int seat) => seats.contains(seat);

  int nextSeat(int seat) {
    final int i = seats.indexOf(seat);
    if (i == -1) return seats.first;
    return seats[(i + 1) % seats.length];
  }

  List<int> get seatOrder => List<int>.unmodifiable(seats);

  bool hasWon(int seat) =>
      isActive(seat) && tokens[seat].every((int t) => t == kHomeStep);

  int homeCount(int seat) =>
      tokens[seat].where((int t) => t == kHomeStep).length;

  /// Simple progress metric used for ranking and bot heuristics.
  int progressOf(int seat) {
    int score = 0;
    for (final int t in tokens[seat]) {
      score += t + 1;
    }
    return score;
  }

  bool canOpenWith(int dice) => dice == 6 || (!unlockWithSixOnly && dice == 1);

  List<MoveOption> legalMoves(int seat, int dice) {
    final List<MoveOption> moves = <MoveOption>[];
    if (!isActive(seat) || dice < 1 || dice > 6) return moves;

    final List<int> mine = tokens[seat];
    for (int i = 0; i < mine.length; i++) {
      final int from = mine[i];
      if (from == kHomeStep) continue;

      int to;
      if (from == -1) {
        if (!canOpenWith(dice)) continue;
        to = 0;
      } else {
        to = from + dice;
        if (to > kHomeStep) continue;
      }

      int? capturedSeat;
      int? capturedTokenIndex;
      if (to >= 0 && to <= 50) {
        final int ring = ringIndexOf(seat, to);
        if (!isSafeRing(ring)) {
          for (final int other in seats) {
            if (other == seat) continue;
            final List<int> theirs = tokens[other];
            for (int j = 0; j < theirs.length; j++) {
              final int p = theirs[j];
              if (p >= 0 && p <= 50 && ringIndexOf(other, p) == ring) {
                capturedSeat = other;
                capturedTokenIndex = j;
              }
            }
          }
        }
      }

      moves.add(MoveOption(
        tokenIndex: i,
        from: from,
        to: to,
        capturedSeat: capturedSeat,
        capturedTokenIndex: capturedTokenIndex,
      ));
    }
    return moves;
  }

  /// Applies [dice] with [tokenIndex]. Throws [StateError] when illegal.
  MoveOutcome apply({
    required int seat,
    required int dice,
    required int tokenIndex,
  }) {
    final MoveOption? move = legalMoves(seat, dice).cast<MoveOption?>().firstWhere(
          (MoveOption? m) => m!.tokenIndex == tokenIndex,
          orElse: () => null,
        );
    if (move == null) {
      throw StateError('Illegal move for seat $seat with dice $dice');
    }

    if (move.capturedSeat != null && move.capturedTokenIndex != null) {
      tokens[move.capturedSeat!][move.capturedTokenIndex!] = -1;
    }
    tokens[seat][tokenIndex] = move.to;

    final bool won = hasWon(seat);
    return MoveOutcome(
      tokens: copyTokens(),
      move: move,
      extraTurn: !won && (dice == 6 || move.captures),
      winnerSeat: won ? seat : null,
    );
  }

  List<List<int>> copyTokens() => List<List<int>>.generate(
        4,
        (int s) => List<int>.from(tokens[s]),
        growable: false,
      );

  /// Ranking for the game-over screen: winner first, then by progress.
  List<int> ranking({int? winnerSeat}) {
    final List<int> order = List<int>.from(seats);
    order.sort((int a, int b) {
      if (a == winnerSeat) return -1;
      if (b == winnerSeat) return 1;
      final int byHome = homeCount(b).compareTo(homeCount(a));
      if (byHome != 0) return byHome;
      return progressOf(b).compareTo(progressOf(a));
    });
    return order;
  }
}
