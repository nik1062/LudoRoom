import '../game/ludo_engine.dart';

/// Simple but sensible Ludo bot used for offline games.
///
/// Priority: capture > reach home > open a token > land on a safe cell >
/// avoid stopping in front of an opponent > advance the furthest token.
class BotBrain {
  const BotBrain._();

  static MoveOption? choose(LudoEngine engine, int seat, int dice) {
    final List<MoveOption> moves = engine.legalMoves(seat, dice);
    if (moves.isEmpty) return null;
    moves.sort((MoveOption a, MoveOption b) =>
        _score(engine, seat, b).compareTo(_score(engine, seat, a)));
    return moves.first;
  }

  static double _score(LudoEngine engine, int seat, MoveOption move) {
    double score = 0;
    if (move.captures) score += 120;
    if (move.reachesHome) score += 70;
    if (move.opensToken) score += 35;
    if (move.to <= 50) {
      final int ring = LudoEngine.ringIndexOf(seat, move.to);
      if (LudoEngine.isSafeRing(ring)) score += 14;
      for (final int other in engine.seats) {
        if (other == seat) continue;
        for (final int pos in engine.tokens[other]) {
          if (pos < 0 || pos > 50) continue;
          final int gap = (ring - LudoEngine.ringIndexOf(other, pos)) % kRingLength;
          if (gap >= 1 && gap <= 6) score -= 10;
        }
      }
    }
    score += move.to * 0.15;
    return score;
  }
}
