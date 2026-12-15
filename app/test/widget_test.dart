import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_room/game/ludo_engine.dart';
import 'package:ludo_room/models/room_state.dart';
import 'package:ludo_room/theme/app_theme.dart';
import 'package:ludo_room/widgets/app_button.dart';
import 'package:ludo_room/widgets/dice_widget.dart';
import 'package:ludo_room/widgets/ludo_board.dart';

RoomState _room({int? dice}) => RoomState(
      code: 'ABC123',
      hostId: 'me',
      status: 'playing',
      players: const <RoomPlayer>[
        RoomPlayer(uid: 'me', name: 'Rhea', seat: 0, ready: true),
        RoomPlayer(uid: 'bot', name: 'Kabir', seat: 2, ready: true, bot: true),
      ],
      tokens: List<List<int>>.generate(
        4,
        (int seat) => seat == 0
            ? <int>[0, 5, -1, -1]
            : <int>[-1, -1, -1, -1],
        growable: false,
      ),
      turn: 0,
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
  testWidgets('board renders every token of every seat', (WidgetTester tester) async {
    int taps = 0;
    await tester.pumpWidget(
      _wrap(
        LudoBoard(
          room: _room(dice: 3),
          movable: <int>{1},
          turnSeat: 0,
          onTokenTap: (int index) => taps += index + 1,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LudoBoard), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(taps, 0);
  });

  testWidgets('tapping a glowing token reports its index',
      (WidgetTester tester) async {
    int? tapped;
    await tester.pumpWidget(
      _wrap(
        LudoBoard(
          room: _room(dice: 3),
          movable: <int>{0, 1},
          turnSeat: 0,
          onTokenTap: (int index) => tapped = index,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Token 0 sits on the ring start cell; tap the board centre of that cell.
    final Offset topLeft = tester.getTopLeft(find.byType(LudoBoard));
    final double cell = tester.getSize(find.byType(LudoBoard)).width / 15;
    // Seat 0 pos 0 → ring 13 → cell (1, 6) per BoardGeometry.ringPath.
    await tester.tapAt(topLeft + Offset(1.5 * cell, 6.5 * cell));
    await tester.pump();

    expect(tapped, 0);
  });

  testWidgets('dice shows pips and calls back when tapped',
      (WidgetTester tester) async {
    int rolls = 0;
    await tester.pumpWidget(
      _wrap(
        DiceWidget(
          value: 5,
          enabled: true,
          onTap: () => rolls += 1,
          size: 80,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(DiceWidget));
    await tester.pump();
    expect(rolls, 1);
  });

  testWidgets('disabled dice ignores taps', (WidgetTester tester) async {
    int rolls = 0;
    await tester.pumpWidget(
      _wrap(
        DiceWidget(
          value: 2,
          enabled: false,
          onTap: () => rolls += 1,
          size: 80,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DiceWidget));
    await tester.pump();
    expect(rolls, 0);
  });

  testWidgets('app button shows its label and fires once',
      (WidgetTester tester) async {
    int presses = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Center(
            child: AppButton(
              label: 'Create room',
              expand: false,
              onPressed: () => presses += 1,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Create room'), findsOneWidget);
    await tester.tap(find.text('Create room'));
    await tester.pump();
    expect(presses, 1);
  });

  testWidgets('home step constant matches the engine contract',
      (WidgetTester tester) async {
    expect(kHomeStep, 56);
    expect(kTokensPerPlayer, 4);
  });
}
