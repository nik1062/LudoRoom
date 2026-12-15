import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_room/game/ludo_engine.dart';

void main() {
  group('Seats', () {
    test('two players sit opposite each other', () {
      expect(seatsFor(2), <int>[0, 2]);
    });

    test('three and four player seat layouts', () {
      expect(seatsFor(3), <int>[0, 1, 2]);
      expect(seatsFor(4), <int>[0, 1, 2, 3]);
    });

    test('next seat cycles through the active seats only', () {
      final LudoEngine engine = LudoEngine(playerCount: 2);
      expect(engine.nextSeat(0), 2);
      expect(engine.nextSeat(2), 0);
    });
  });

  group('Opening a token', () {
    test('only a six opens when the classic rule is on', () {
      final LudoEngine engine =
          LudoEngine(playerCount: 4, unlockWithSixOnly: true);
      expect(engine.legalMoves(0, 1), isEmpty);
      expect(engine.legalMoves(0, 6).length, 4);
    });

    test('a one opens too in relaxed mode', () {
      final LudoEngine engine = LudoEngine(playerCount: 4);
      expect(engine.legalMoves(0, 1).length, 4);
      expect(engine.legalMoves(0, 3), isEmpty);
    });

    test('opening moves the token onto the start cell and grants a new roll', () {
      final LudoEngine engine = LudoEngine(playerCount: 4);
      final MoveOutcome outcome =
          engine.apply(seat: 0, dice: 6, tokenIndex: 0);
      expect(outcome.tokens[0][0], 0);
      expect(outcome.extraTurn, isTrue);
      expect(outcome.winnerSeat, isNull);
    });
  });

  group('Ring movement', () {
    test('ring index follows the seat start offset', () {
      expect(LudoEngine.ringIndexOf(0, 0), 13);
      expect(LudoEngine.ringIndexOf(1, 0), 26);
      expect(LudoEngine.ringIndexOf(2, 0), 39);
      expect(LudoEngine.ringIndexOf(3, 0), 0);
      expect(LudoEngine.ringIndexOf(0, 51), 12);
    });

    test('a normal roll advances the token without an extra turn', () {
      final LudoEngine engine = LudoEngine(
        playerCount: 4,
        tokens: List<List<int>>.generate(
          4,
          (int seat) => seat == 0 ? <int>[5, -1, -1, -1] : <int>[-1, -1, -1, -1],
          growable: false,
        ),
      );
      final MoveOutcome outcome = engine.apply(seat: 0, dice: 3, tokenIndex: 0);
      expect(outcome.tokens[0][0], 8);
      expect(outcome.extraTurn, isFalse);
    });

    test('a six grants an extra turn', () {
      final LudoEngine engine = LudoEngine(
        playerCount: 4,
        tokens: List<List<int>>.generate(
          4,
          (int seat) => seat == 0 ? <int>[5, -1, -1, -1] : <int>[-1, -1, -1, -1],
          growable: false,
        ),
      );
      final MoveOutcome outcome = engine.apply(seat: 0, dice: 6, tokenIndex: 0);
      expect(outcome.tokens[0][0], 11);
      expect(outcome.extraTurn, isTrue);
    });

    test('finished tokens cannot move again', () {
      final LudoEngine engine = LudoEngine(
        playerCount: 4,
        tokens: List<List<int>>.generate(
          4,
          (int seat) =>
              seat == 0 ? <int>[kHomeStep, -1, -1, -1] : <int>[-1, -1, -1, -1],
          growable: false,
        ),
      );
      final Iterable<MoveOption> moves = engine.legalMoves(0, 6);
      expect(moves.any((MoveOption m) => m.tokenIndex == 0), isFalse);
    });
  });

  group('Captures', () {
    test('landing on an opponent sends it home and grants a new roll', () {
      final LudoEngine engine = LudoEngine(
        playerCount: 4,
        tokens: List<List<int>>.generate(
          4,
          (int seat) {
            if (seat == 0) return <int>[2, -1, -1, -1];
            if (seat == 1) return <int>[42, -1, -1, -1];
            return <int>[-1, -1, -1, -1];
          },
          growable: false,
        ),
      );
      // Seat 0 position 2 → ring 15, dice 1 → ring 16, which is seat 1 pos 42.
      expect(LudoEngine.ringIndexOf(1, 42), 16);
      final MoveOutcome outcome = engine.apply(seat: 0, dice: 1, tokenIndex: 0);
      expect(outcome.captured, isTrue);
      expect(outcome.move.capturedSeat, 1);
      expect(outcome.tokens[1][0], -1);
      expect(outcome.tokens[0][0], 3);
      expect(outcome.extraTurn, isTrue);
    });

    test('safe cells never capture', () {
      // Ring 13 is seat 0's own start and a safe cell.
      final LudoEngine engine = LudoEngine(
        playerCount: 4,
        tokens: List<List<int>>.generate(
          4,
          (int seat) {
            if (seat == 0) return <int>[9, -1, -1, -1];
            if (seat == 1) return <int>[39, -1, -1, -1];
            return <int>[-1, -1, -1, -1];
          },
          growable: false,
        ),
      );
      expect(LudoEngine.ringIndexOf(1, 39), 13);
      final MoveOutcome outcome = engine.apply(seat: 0, dice: 3, tokenIndex: 0);
      expect(outcome.captured, isFalse);
      expect(outcome.tokens[1][0], 39);
      expect(outcome.extraTurn, isFalse);
    });
  });

  group('Home', () {
    test('a token walks into the home column and then home', () {
      final LudoEngine engine = LudoEngine(
        playerCount: 4,
        tokens: List<List<int>>.generate(
          4,
          (int seat) =>
              seat == 0 ? <int>[49, -1, -1, -1] : <int>[-1, -1, -1, -1],
          growable: false,
        ),
      );
      final MoveOutcome intoColumn =
          engine.apply(seat: 0, dice: 3, tokenIndex: 0);
      expect(intoColumn.tokens[0][0], 52);

      final MoveOutcome home = engine.apply(seat: 0, dice: 4, tokenIndex: 0);
      expect(home.tokens[0][0], kHomeStep);
      expect(home.reachedHome, isTrue);
    });

    test('overshooting the home cell is not a legal move', () {
      final LudoEngine engine = LudoEngine(
        playerCount: 4,
        tokens: List<List<int>>.generate(
          4,
          (int seat) =>
              seat == 0 ? <int>[53, -1, -1, -1] : <int>[-1, -1, -1, -1],
          growable: false,
        ),
      );
      expect(engine.legalMoves(0, 4), isEmpty);
    });

    test('all four tokens home wins the game', () {
      final LudoEngine engine = LudoEngine(
        playerCount: 4,
        tokens: List<List<int>>.generate(
          4,
          (int seat) => seat == 0
              ? <int>[kHomeStep, kHomeStep, kHomeStep, 53]
              : <int>[-1, -1, -1, -1],
          growable: false,
        ),
      );
      final MoveOutcome outcome = engine.apply(seat: 0, dice: 3, tokenIndex: 3);
      expect(outcome.winnerSeat, 0);
      expect(outcome.extraTurn, isFalse);
      expect(engine.hasWon(0), isTrue);
    });
  });

  group('Ranking', () {
    test('winner is always first, then the furthest ahead', () {
      final LudoEngine engine = LudoEngine(
        playerCount: 4,
        tokens: List<List<int>>.generate(
          4,
          (int seat) {
            switch (seat) {
              case 0:
                return <int>[10, 10, 10, 10];
              case 1:
                return <int>[kHomeStep, kHomeStep, kHomeStep, 40];
              case 2:
                return <int>[30, 30, 30, 30];
              default:
                return <int>[-1, -1, -1, -1];
            }
          },
          growable: false,
        ),
      );
      final List<int> order = engine.ranking(winnerSeat: 1);
      expect(order.first, 1);
      expect(order.last, 3);
    });
  });
}
