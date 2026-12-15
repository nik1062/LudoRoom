import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game/board_geometry.dart';
import '../models/room_state.dart';
import '../theme/app_theme.dart';

class BoardTokenSpot {
  const BoardTokenSpot({
    required this.seat,
    required this.index,
    required this.center,
    required this.movable,
    required this.inBase,
  });

  final int seat;
  final int index;
  final Offset center;
  final bool movable;
  final bool inBase;
}

/// Fully drawn 15x15 Ludo board with tappable tokens.
class LudoBoard extends StatelessWidget {
  const LudoBoard({
    super.key,
    required this.room,
    required this.movable,
    required this.turnSeat,
    required this.onTokenTap,
    this.enabled = true,
  });

  final RoomState room;
  final Set<int> movable;
  final int turnSeat;
  final ValueChanged<int> onTokenTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double side = math.min(constraints.maxWidth, constraints.maxHeight);
          final double cell = side / BoardGeometry.cells;
          final List<BoardTokenSpot> spots = _buildSpots(cell);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (TapUpDetails details) {
              if (!enabled || movable.isEmpty) return;
              double best = cell * 0.75;
              int? bestIndex;
              for (final BoardTokenSpot spot in spots) {
                if (spot.seat != turnSeat || !spot.movable) continue;
                final double distance = (spot.center - details.localPosition).distance;
                if (distance <= best) {
                  best = distance;
                  bestIndex = spot.index;
                }
              }
              if (bestIndex != null) onTokenTap(bestIndex);
            },
            child: CustomPaint(
              size: Size(side, side),
              painter: LudoBoardPainter(
                room: room,
                spots: spots,
                cell: cell,
              ),
            ),
          );
        },
      ),
    );
  }

  List<BoardTokenSpot> _buildSpots(double cell) {
    final List<BoardTokenSpot> raw = <BoardTokenSpot>[];
    for (final int seat in room.seats) {
      final List<int> tokens = seat < room.tokens.length
          ? room.tokens[seat]
          : const <int>[-1, -1, -1, -1];
      for (int i = 0; i < tokens.length; i++) {
        final int pos = tokens[i];
        raw.add(BoardTokenSpot(
          seat: seat,
          index: i,
          center: BoardGeometry.tokenCell(seat, i, pos) * cell,
          movable: seat == turnSeat && movable.contains(i),
          inBase: pos < 0,
        ));
      }
    }

    // Fan out tokens that share a cell so every token stays tappable.
    final Map<String, List<BoardTokenSpot>> groups = <String, List<BoardTokenSpot>>{};
    for (final BoardTokenSpot spot in raw) {
      if (spot.inBase) continue;
      final String key =
          '${(spot.center.dx / cell).round()}:${(spot.center.dy / cell).round()}';
      groups.putIfAbsent(key, () => <BoardTokenSpot>[]).add(spot);
    }
    final List<BoardTokenSpot> result = <BoardTokenSpot>[];
    for (final BoardTokenSpot spot in raw) {
      if (spot.inBase) {
        result.add(spot);
        continue;
      }
      final String key =
          '${(spot.center.dx / cell).round()}:${(spot.center.dy / cell).round()}';
      final List<BoardTokenSpot> group = groups[key]!;
      final int index = group.indexOf(spot);
      final Offset nudge =
          BoardGeometry.overlapNudge(index, group.length) * cell;
      result.add(BoardTokenSpot(
        seat: spot.seat,
        index: spot.index,
        center: spot.center + nudge,
        movable: spot.movable,
        inBase: false,
      ));
    }
    return result;
  }
}

class LudoBoardPainter extends CustomPainter {
  LudoBoardPainter({
    required this.room,
    required this.spots,
    required this.cell,
  });

  final RoomState room;
  final List<BoardTokenSpot> spots;
  final double cell;

  static const Color _boardPaper = Color(0xFFFFFDF7);
  static const Color _gridLine = Color(0xFFE6E0F7);
  static const Color _safeGrey = Color(0xFFB9B2D6);

  Rect _cellRect(Offset cellCoord) =>
      Rect.fromLTWH(cellCoord.dx * cell, cellCoord.dy * cell, cell, cell);

  @override
  void paint(Canvas canvas, Size size) {
    final RRect board = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height).deflate(cell * 0.05),
      Radius.circular(cell * 1.1),
    );

    canvas.drawRRect(board, Paint()..color = _boardPaper);
    canvas.save();
    canvas.clipRRect(board);

    _paintBases(canvas);
    _paintRing(canvas);
    _paintHomeColumns(canvas);
    _paintCentre(canvas);

    canvas.restore();

    canvas.drawRRect(
      board,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * 0.16
        ..color = AppColors.primary.withValues(alpha: 0.85),
    );

    _paintTokens(canvas);
  }

  void _paintBases(Canvas canvas) {
    for (int seat = 0; seat < 4; seat++) {
      final Rect box = BoardGeometry.bases[seat];
      final Rect baseRect = Rect.fromLTWH(
        box.left * cell,
        box.top * cell,
        box.width * cell,
        box.height * cell,
      );
      final Color color = AppColors.seat(seat);
      final bool active = room.seats.contains(seat);

      final RRect outer = RRect.fromRectAndRadius(
        baseRect.deflate(cell * 0.22),
        Radius.circular(cell * 0.7),
      );
      canvas.drawRRect(
        outer,
        Paint()..color = color.withValues(alpha: active ? 0.16 : 0.06),
      );
      canvas.drawRRect(
        outer,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = cell * 0.09
          ..color = color.withValues(alpha: active ? 0.9 : 0.25),
      );

      final RRect inner = RRect.fromRectAndRadius(
        baseRect.deflate(cell * 1.05),
        Radius.circular(cell * 0.4),
      );
      canvas.drawRRect(inner, Paint()..color = Colors.white.withValues(alpha: 0.85));

      for (int i = 0; i < 4; i++) {
        final Offset slot = BoardGeometry.baseSlots[seat][i] * cell;
        canvas.drawCircle(
          slot,
          cell * 0.42,
          Paint()..color = color.withValues(alpha: active ? 0.14 : 0.05),
        );
        canvas.drawCircle(
          slot,
          cell * 0.42,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = cell * 0.05
            ..color = color.withValues(alpha: active ? 0.45 : 0.15),
        );
      }
    }
  }

  void _paintRing(Canvas canvas) {
    for (int i = 0; i < BoardGeometry.ringPath.length; i++) {
      final Offset coord = BoardGeometry.ringPath[i];
      final Rect cellRect = _cellRect(coord).deflate(cell * 0.055);
      final RRect rrect = RRect.fromRectAndRadius(
        cellRect,
        Radius.circular(cell * 0.22),
      );

      int? startSeat;
      for (int s = 0; s < 4; s++) {
        if (BoardGeometry.kSeatStartValue[s] == i) startSeat = s;
      }
      final bool safe = LudoEngineSafe.isSafe(i);

      Color fill = Colors.white;
      Color stroke = _gridLine;
      if (startSeat != null && room.seats.contains(startSeat)) {
        fill = AppColors.seat(startSeat).withValues(alpha: 0.22);
        stroke = AppColors.seat(startSeat).withValues(alpha: 0.8);
      }
      canvas.drawRRect(rrect, Paint()..color = fill);
      canvas.drawRRect(
        rrect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = cell * 0.045
          ..color = stroke,
      );

      if (safe) {
        final Offset centre = cellRect.center;
        if (startSeat != null) {
          canvas.drawCircle(
            centre,
            cell * 0.16,
            Paint()..color = AppColors.seat(startSeat).withValues(alpha: 0.55),
          );
        } else {
          canvas.drawCircle(
            centre,
            cell * 0.11,
            Paint()..color = _safeGrey.withValues(alpha: 0.8),
          );
        }
      }
    }
  }

  void _paintHomeColumns(Canvas canvas) {
    for (int seat = 0; seat < 4; seat++) {
      if (!room.seats.contains(seat)) continue;
      final Color color = AppColors.seat(seat);
      final List<Offset> column = BoardGeometry.homeColumns[seat];
      for (final Offset coord in column) {
        final Rect rect = _cellRect(coord).deflate(cell * 0.055);
        final RRect rrect = RRect.fromRectAndRadius(
          rect,
          Radius.circular(cell * 0.22),
        );
        canvas.drawRRect(rrect, Paint()..color = color.withValues(alpha: 0.72));
        canvas.drawRRect(
          rrect,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = cell * 0.045
            ..color = Colors.white.withValues(alpha: 0.75),
        );
      }
    }
  }

  void _paintCentre(Canvas canvas) {
    final Rect area = Rect.fromLTWH(6 * cell, 6 * cell, 3 * cell, 3 * cell);
    final Offset centre = area.center;
    void triangle(Offset a, Offset b, int seat) {
      final Path path = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(centre.dx, centre.dy)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = AppColors.seat(seat).withValues(alpha: 0.85),
      );
    }

    triangle(area.topLeft, area.topRight, 1);
    triangle(area.bottomLeft, area.bottomRight, 3);
    triangle(area.topRight, area.bottomRight, 2);
    triangle(area.topLeft, area.bottomLeft, 0);

    canvas.drawCircle(centre, cell * 0.42, Paint()..color = Colors.white);
    canvas.drawCircle(
      centre,
      cell * 0.42,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * 0.06
        ..color = AppColors.primary.withValues(alpha: 0.5),
    );
    canvas.drawCircle(
      centre,
      cell * 0.16,
      Paint()..color = AppColors.accent,
    );

    canvas.drawRect(
      area,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * 0.06
        ..color = AppColors.primary.withValues(alpha: 0.5),
    );
  }

  void _paintTokens(Canvas canvas) {
    for (final BoardTokenSpot spot in spots) {
      final Color color = AppColors.seat(spot.seat);
      final double radius = cell * 0.40;

      if (spot.movable) {
        canvas.drawCircle(
          spot.center,
          radius * 1.35,
          Paint()..color = AppColors.accent.withValues(alpha: 0.55),
        );
        canvas.drawCircle(
          spot.center,
          radius * 1.18,
          Paint()..color = Colors.white.withValues(alpha: 0.9),
        );
      }

      canvas.drawCircle(
        spot.center + Offset(0, cell * 0.06),
        radius,
        Paint()..color = Colors.black.withValues(alpha: 0.16),
      );

      final Paint body = Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            Color.lerp(color, Colors.white, 0.28)!,
            color,
            Color.lerp(color, Colors.black, 0.18)!,
          ],
          stops: const <double>[0.0, 0.65, 1.0],
          center: const Alignment(-0.35, -0.4),
        ).createShader(Rect.fromCircle(center: spot.center, radius: radius));
      canvas.drawCircle(spot.center, radius, body);
      canvas.drawCircle(
        spot.center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = cell * 0.055
          ..color = Colors.white,
      );
      canvas.drawCircle(
        spot.center + Offset(-radius * 0.32, -radius * 0.34),
        radius * 0.22,
        Paint()..color = Colors.white.withValues(alpha: 0.55),
      );

      if (cell >= 20) {
        final TextPainter label = TextPainter(
          text: TextSpan(
            text: '${spot.index + 1}',
            style: TextStyle(
              color: Colors.white,
              fontSize: cell * 0.42,
              fontWeight: FontWeight.w800,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        label.paint(
          canvas,
          spot.center - Offset(label.width / 2, label.height / 2),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant LudoBoardPainter oldDelegate) =>
      oldDelegate.room.version != room.version ||
      oldDelegate.spots.length != spots.length ||
      oldDelegate.cell != cell;
}

/// Local copy of the safe-cell set avoids importing the engine into painters.
class LudoEngineSafe {
  const LudoEngineSafe._();
  static const Set<int> _cells = <int>{0, 8, 13, 21, 26, 34, 39, 47};
  static bool isSafe(int ringIndex) => _cells.contains(ringIndex);
}
