import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_room/game/board_geometry.dart';
import 'package:ludo_room/models/room_state.dart';
import 'package:ludo_room/theme/app_theme.dart';
import 'package:ludo_room/widgets/dice_widget.dart';
import 'package:ludo_room/widgets/ludo_board.dart';

RoomState _room({
  required List<List<int>> tokens,
  int version = 1,
  int? dice,
  int turn = 0,
}) =>
    RoomState(
      code: 'HOP123',
      hostId: 'me',
      status: 'playing',
      version: version,
      players: const <RoomPlayer>[
        RoomPlayer(uid: 'me', name: 'Rhea', seat: 0, ready: true),
        RoomPlayer(uid: 'bot', name: 'Kabir', seat: 2, ready: true, bot: true),
      ],
      tokens: tokens,
      turn: turn,
      dice: dice,
      awaitingMove: dice != null,
    );

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Center(
          child: SizedBox(width: 360, height: 360, child: child),
        ),
      ),
    );

void main() {
  testWidgets('token hops step-by-step through intermediate cells',
      (WidgetTester tester) async {
    final RoomState start = _room(
      version: 1,
      tokens: <List<int>>[
        <int>[0, -1, -1, -1],
        <int>[-1, -1, -1, -1],
        <int>[-1, -1, -1, -1],
        <int>[-1, -1, -1, -1],
      ],
    );

    await tester.pumpWidget(
      _wrap(
        LudoBoard(
          room: start,
          movable: const <int>{},
          turnSeat: 0,
          onTokenTap: (_) {},
        ),
      ),
    );

    // Advance seat 0 token 0 by 4 steps (0 -> 4).
    final RoomState moved = _room(
      version: 2,
      tokens: <List<int>>[
        <int>[4, -1, -1, -1],
        <int>[-1, -1, -1, -1],
        <int>[-1, -1, -1, -1],
        <int>[-1, -1, -1, -1],
      ],
    );

    await tester.pumpWidget(
      _wrap(
        LudoBoard(
          room: moved,
          movable: const <int>{},
          turnSeat: 0,
          onTokenTap: (_) {},
        ),
      ),
    );

    // Mid-animation (~310 ms into 4 * 155 ms = 620 ms): token should be at step ~2, not 4.
    await tester.pump(const Duration(milliseconds: 310));
    final CustomPaint paintMid = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(LudoBoard),
        matching: find.byType(CustomPaint),
      ),
    );
    final LudoBoardPainter painterMid = paintMid.painter! as LudoBoardPainter;
    final BoardTokenSpot spotMid = painterMid.spots.firstWhere(
      (BoardTokenSpot s) => s.seat == 0 && s.index == 0,
    );
    final double cell = 360 / BoardGeometry.cells;
    final Offset expectedDest = BoardGeometry.tokenCell(0, 0, 4) * cell;
    expect(spotMid.isAnimating, isTrue);
    expect((spotMid.center - expectedDest).distance, greaterThan(cell));

    // Finish remaining hop duration.
    await tester.pump(const Duration(milliseconds: 400));
    final CustomPaint paintEnd = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(LudoBoard),
        matching: find.byType(CustomPaint),
      ),
    );
    final LudoBoardPainter painterEnd = paintEnd.painter! as LudoBoardPainter;
    final BoardTokenSpot spotEnd = painterEnd.spots.firstWhere(
      (BoardTokenSpot s) => s.seat == 0 && s.index == 0,
    );
    expect(spotEnd.isAnimating, isFalse);
    expect((spotEnd.center - expectedDest).distance, lessThan(1.0));
  });

  testWidgets('capture animation triggers only after attacker lands',
      (WidgetTester tester) async {
    // Seat 0 token 0 at pos 2, seat 2 token 0 at pos 30 (which is seat 0's pos 4).
    // Note: seat 0 start=13, pos 4 => ring 17. Seat 2 start=39, ring 17 => (17 - 39 + 52) = 30.
    final RoomState before = _room(
      version: 1,
      tokens: <List<int>>[
        <int>[2, -1, -1, -1],
        <int>[-1, -1, -1, -1],
        <int>[30, -1, -1, -1],
        <int>[-1, -1, -1, -1],
      ],
    );

    await tester.pumpWidget(
      _wrap(
        LudoBoard(
          room: before,
          movable: const <int>{},
          turnSeat: 0,
          onTokenTap: (_) {},
        ),
      ),
    );

    final RoomState after = _room(
      version: 2,
      tokens: <List<int>>[
        <int>[4, -1, -1, -1],
        <int>[-1, -1, -1, -1],
        <int>[-1, -1, -1, -1],
        <int>[-1, -1, -1, -1],
      ],
    );

    await tester.pumpWidget(
      _wrap(
        LudoBoard(
          room: after,
          movable: const <int>{},
          turnSeat: 0,
          onTokenTap: (_) {},
        ),
      ),
    );

    // At 150ms (attacker still hopping 2 -> 4, total 310ms), captured token is NOT in base yet.
    await tester.pump(const Duration(milliseconds: 150));
    final CustomPaint paintHop = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(LudoBoard),
        matching: find.byType(CustomPaint),
      ),
    );
    final LudoBoardPainter painterHop = paintHop.painter! as LudoBoardPainter;
    final BoardTokenSpot victimDuringHop = painterHop.spots.firstWhere(
      (BoardTokenSpot s) => s.seat == 2 && s.index == 0,
    );
    expect(victimDuringHop.inBase, isFalse);
    expect(victimDuringHop.isAnimating, isFalse);

    // After attacker lands (310ms) + capture animation (260ms), victim is back in base.
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 300));
    final CustomPaint paintDone = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(LudoBoard),
        matching: find.byType(CustomPaint),
      ),
    );
    final LudoBoardPainter painterDone = paintDone.painter! as LudoBoardPainter;
    final BoardTokenSpot victimAfter = painterDone.spots.firstWhere(
      (BoardTokenSpot s) => s.seat == 2 && s.index == 0,
    );
    expect(victimAfter.inBase, isTrue);
  });

  testWidgets('DiceWidget tumbles when rolling and settles on server value',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        DiceWidget(
          value: null,
          rolling: true,
          enabled: false,
          onTap: () {},
          accentColor: AppColors.seat(0),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byType(DiceWidget), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        DiceWidget(
          value: 6,
          rolling: false,
          enabled: true,
          onTap: () {},
          accentColor: AppColors.seat(0),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.bySemanticsLabel('Dice shows 6'), findsOneWidget);
  });
}
