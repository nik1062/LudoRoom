import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game/board_geometry.dart';
import '../models/room_state.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

class BoardTokenSpot {
  const BoardTokenSpot({
    required this.seat,
    required this.index,
    required this.center,
    required this.movable,
    required this.inBase,
    this.scale = 1.0,
    this.liftDy = 0.0,
    this.isAnimating = false,
  });

  final int seat;
  final int index;
  final Offset center;
  final bool movable;
  final bool inBase;
  final double scale;
  final double liftDy;
  final bool isAnimating;
}

class _CapturedToken {
  const _CapturedToken({
    required this.seat,
    required this.tokenIndex,
    required this.fromPos,
  });

  final int seat;
  final int tokenIndex;
  final int fromPos;
}

class _PendingMove {
  const _PendingMove({
    required this.seat,
    required this.tokenIndex,
    required this.fromPos,
    required this.toPos,
    required this.captures,
    required this.targetTokens,
  });

  final int seat;
  final int tokenIndex;
  final int fromPos;
  final int toPos;
  final List<_CapturedToken> captures;
  final List<List<int>> targetTokens;
}

enum _AnimPhase { hopping, capturing }

/// Fully drawn 15x15 Ludo board with step-by-step hopping tokens.
class LudoBoard extends StatefulWidget {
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
  State<LudoBoard> createState() => _LudoBoardState();
}

class _LudoBoardState extends State<LudoBoard>
    with SingleTickerProviderStateMixin {
  static const int _msPerStep = 155;
  static const int _msOpenBase = 220;
  static const int _msCapture = 260;

  late final AnimationController _animController;

  late List<List<int>> _displayTokens;
  late List<List<int>> _lastQueuedTokens;
  final Queue<_PendingMove> _pendingQueue = Queue<_PendingMove>();

  _PendingMove? _activeMove;
  _AnimPhase? _phase;
  int _lastStepNotified = -1;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(vsync: this)
      ..addListener(_onAnimTick)
      ..addStatusListener(_onAnimStatus);
    _displayTokens = _cloneTokens(widget.room.tokens);
    _lastQueuedTokens = _cloneTokens(widget.room.tokens);
  }

  @override
  void didUpdateWidget(covariant LudoBoard oldWidget) {
    super.didUpdateWidget(oldWidget);

    final bool newRoomOrReset = widget.room.code != oldWidget.room.code ||
        widget.room.version < oldWidget.room.version ||
        _isFreshBoard(widget.room.tokens);

    if (newRoomOrReset) {
      _resetAnimations(widget.room.tokens);
      return;
    }

    final List<List<int>> nextTokens = widget.room.tokens;
    if (_tokensEqual(_lastQueuedTokens, nextTokens)) return;

    // Diff against the last queued state to detect a forward token move and any captures.
    int? movedSeat;
    int? movedIndex;
    int? fromPos;
    int? toPos;
    final List<_CapturedToken> captures = <_CapturedToken>[];

    for (int s = 0; s < 4; s++) {
      final List<int> prevSeat =
          s < _lastQueuedTokens.length ? _lastQueuedTokens[s] : const <int>[-1, -1, -1, -1];
      final List<int> nextSeat =
          s < nextTokens.length ? nextTokens[s] : const <int>[-1, -1, -1, -1];
      for (int i = 0; i < 4; i++) {
        final int p = i < prevSeat.length ? prevSeat[i] : -1;
        final int n = i < nextSeat.length ? nextSeat[i] : -1;
        if (p == n) continue;
        if (n > p && (p >= 0 || n >= 0)) {
          movedSeat = s;
          movedIndex = i;
          fromPos = p;
          toPos = n;
        } else if (p >= 0 && n < 0) {
          captures.add(_CapturedToken(seat: s, tokenIndex: i, fromPos: p));
        }
      }
    }

    if (movedSeat != null && movedIndex != null && fromPos != null && toPos != null) {
      _pendingQueue.add(_PendingMove(
        seat: movedSeat,
        tokenIndex: movedIndex,
        fromPos: fromPos,
        toPos: toPos,
        captures: captures,
        targetTokens: _cloneTokens(nextTokens),
      ));
      _lastQueuedTokens = _cloneTokens(nextTokens);
      if (_activeMove == null) {
        _startNextAnimation();
      }
    } else {
      // Non-move sync (e.g. reconnect snapshot) when idle.
      _lastQueuedTokens = _cloneTokens(nextTokens);
      if (_activeMove == null && _pendingQueue.isEmpty) {
        _displayTokens = _cloneTokens(nextTokens);
      }
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _resetAnimations(List<List<int>> tokens) {
    _animController.stop();
    _pendingQueue.clear();
    _activeMove = null;
    _phase = null;
    _lastStepNotified = -1;
    _displayTokens = _cloneTokens(tokens);
    _lastQueuedTokens = _cloneTokens(tokens);
  }

  void _startNextAnimation() {
    if (_pendingQueue.isEmpty) {
      _activeMove = null;
      _phase = null;
      _lastStepNotified = -1;
      if (mounted) setState(() {});
      return;
    }

    final _PendingMove next = _pendingQueue.removeFirst();
    _activeMove = next;
    _phase = _AnimPhase.hopping;
    _lastStepNotified = -1;

    final int steps = next.fromPos < 0 ? 1 : (next.toPos - next.fromPos).clamp(1, 57);
    final int durationMs = next.fromPos < 0 ? _msOpenBase : steps * _msPerStep;

    _animController.duration = Duration(milliseconds: durationMs);
    _animController.forward(from: 0);
  }

  void _onAnimTick() {
    if (_phase == _AnimPhase.hopping && _activeMove != null) {
      final _PendingMove move = _activeMove!;
      final int steps = move.fromPos < 0 ? 1 : (move.toPos - move.fromPos).clamp(1, 57);
      final int currentStep =
          (_animController.value * steps).floor().clamp(0, steps - 1);
      if (currentStep != _lastStepNotified) {
        _lastStepNotified = currentStep;
        AppState.instance.feedbackStep();
      }
    }
    if (mounted) setState(() {});
  }

  void _onAnimStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    final _PendingMove? move = _activeMove;
    if (move == null) return;

    if (_phase == _AnimPhase.hopping) {
      // Attacker has landed on toPos.
      _displayTokens[move.seat][move.tokenIndex] = move.toPos;

      if (move.captures.isNotEmpty) {
        // Trigger capture bounce animation AFTER landing.
        _phase = _AnimPhase.capturing;
        AppState.instance.feedbackCapture();
        _animController.duration = const Duration(milliseconds: _msCapture);
        _animController.forward(from: 0);
        return;
      }

      _displayTokens = _cloneTokens(move.targetTokens);
      _startNextAnimation();
    } else if (_phase == _AnimPhase.capturing) {
      _displayTokens = _cloneTokens(move.targetTokens);
      _startNextAnimation();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isAnimating = _activeMove != null;
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double side = math.min(constraints.maxWidth, constraints.maxHeight);
          final double cell = side / BoardGeometry.cells;
          final List<BoardTokenSpot> spots = _buildSpots(cell, isAnimating);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (TapUpDetails details) {
              if (!widget.enabled || isAnimating || widget.movable.isEmpty) {
                return;
              }
              double best = cell * 0.75;
              int? bestIndex;
              for (final BoardTokenSpot spot in spots) {
                if (spot.seat != widget.turnSeat || !spot.movable) continue;
                final double distance = (spot.center - details.localPosition).distance;
                if (distance <= best) {
                  best = distance;
                  bestIndex = spot.index;
                }
              }
              if (bestIndex != null) widget.onTokenTap(bestIndex);
            },
            child: CustomPaint(
              size: Size(side, side),
              painter: LudoBoardPainter(
                room: widget.room,
                spots: spots,
                cell: cell,
                animValue: isAnimating ? _animController.value : -1,
                movableKey: widget.movable.join(','),
              ),
            ),
          );
        },
      ),
    );
  }

  List<BoardTokenSpot> _buildSpots(double cell, bool isAnimating) {
    final _PendingMove? active = _activeMove;
    final List<BoardTokenSpot> raw = <BoardTokenSpot>[];
    final List<BoardTokenSpot> animatedSpots = <BoardTokenSpot>[];

    for (final int seat in widget.room.seats) {
      final List<int> tokens = seat < _displayTokens.length
          ? _displayTokens[seat]
          : const <int>[-1, -1, -1, -1];
      for (int i = 0; i < tokens.length; i++) {
        // Check if this token is currently hopping.
        if (active != null &&
            _phase == _AnimPhase.hopping &&
            active.seat == seat &&
            active.tokenIndex == i) {
          animatedSpots.add(_buildHopSpot(active, cell));
          continue;
        }

        // Check if this token is currently flying back to base after capture.
        if (active != null && _phase == _AnimPhase.capturing) {
          final _CapturedToken? cap = active.captures.cast<_CapturedToken?>().firstWhere(
                (_CapturedToken? c) => c != null && c.seat == seat && c.tokenIndex == i,
                orElse: () => null,
              );
          if (cap != null) {
            animatedSpots.add(_buildCaptureSpot(cap, cell));
            continue;
          }
        }

        final int pos = tokens[i];
        raw.add(BoardTokenSpot(
          seat: seat,
          index: i,
          center: BoardGeometry.tokenCell(seat, i, pos) * cell,
          movable: !isAnimating &&
              seat == widget.turnSeat &&
              widget.movable.contains(i),
          inBase: pos < 0,
        ));
      }
    }

    // Fan out static tokens that share a cell so every token stays tappable.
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

    // Draw animated tokens last so they hop cleanly above static tokens.
    result.addAll(animatedSpots);
    return result;
  }

  BoardTokenSpot _buildHopSpot(_PendingMove move, double cell) {
    final double t = _animController.value.clamp(0.0, 1.0);
    final int fromStep;
    final int toStep;
    final double localT;

    if (move.fromPos < 0) {
      fromStep = -1;
      toStep = move.toPos;
      localT = t;
    } else {
      final int totalSteps = (move.toPos - move.fromPos).clamp(1, 57);
      final double scaled = t * totalSteps;
      final int stepIdx = scaled.floor().clamp(0, totalSteps - 1);
      localT = (scaled - stepIdx).clamp(0.0, 1.0);
      fromStep = move.fromPos + stepIdx;
      toStep = fromStep + 1;
    }

    final Offset start = BoardGeometry.tokenCell(move.seat, move.tokenIndex, fromStep) * cell;
    final Offset end = BoardGeometry.tokenCell(move.seat, move.tokenIndex, toStep) * cell;
    final double eased = Curves.easeInOut.transform(localT);
    final Offset pos = Offset.lerp(start, end, eased)!;

    // Hop arc peaks at midpoint of each single-tile step.
    final double arc = math.sin(localT * math.pi);
    final double scale = move.fromPos < 0 ? 1.0 + 0.22 * arc : 1.0 + 0.18 * arc;
    final double liftDy = move.fromPos < 0 ? -cell * 0.42 * arc : -cell * 0.32 * arc;

    return BoardTokenSpot(
      seat: move.seat,
      index: move.tokenIndex,
      center: pos,
      movable: false,
      inBase: false,
      scale: scale,
      liftDy: liftDy,
      isAnimating: true,
    );
  }

  BoardTokenSpot _buildCaptureSpot(_CapturedToken cap, double cell) {
    final double t = _animController.value.clamp(0.0, 1.0);
    final Offset start =
        BoardGeometry.tokenCell(cap.seat, cap.tokenIndex, cap.fromPos) * cell;
    final Offset end =
        BoardGeometry.tokenCell(cap.seat, cap.tokenIndex, -1) * cell;
    final double eased = Curves.easeInOutCubic.transform(t);
    final Offset pos = Offset.lerp(start, end, eased)!;
    final double arc = math.sin(t * math.pi);

    return BoardTokenSpot(
      seat: cap.seat,
      index: cap.tokenIndex,
      center: pos,
      movable: false,
      inBase: false,
      scale: 1.0 + 0.22 * arc,
      liftDy: -cell * 0.45 * arc,
      isAnimating: true,
    );
  }

  static List<List<int>> _cloneTokens(List<List<int>> src) {
    return List<List<int>>.generate(4, (int s) {
      if (s >= src.length) return <int>[-1, -1, -1, -1];
      return List<int>.from(src[s]);
    });
  }

  static bool _tokensEqual(List<List<int>> a, List<List<int>> b) {
    if (a.length != b.length) return false;
    for (int s = 0; s < a.length; s++) {
      if (a[s].length != b[s].length) return false;
      for (int i = 0; i < a[s].length; i++) {
        if (a[s][i] != b[s][i]) return false;
      }
    }
    return true;
  }

  static bool _isFreshBoard(List<List<int>> tokens) {
    for (final List<int> seat in tokens) {
      for (final int pos in seat) {
        if (pos >= 0) return false;
      }
    }
    return true;
  }
}

class LudoBoardPainter extends CustomPainter {
  LudoBoardPainter({
    required this.room,
    required this.spots,
    required this.cell,
    this.animValue = -1,
    this.movableKey = '',
  });

  final RoomState room;
  final List<BoardTokenSpot> spots;
  final double cell;
  final double animValue;
  final String movableKey;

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
        baseRect,
        Radius.circular(cell * 0.25),
      );
      canvas.drawRRect(
        outer,
        Paint()..color = color.withValues(alpha: active ? 0.96 : 0.65),
      );
      canvas.drawRRect(
        outer,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = cell * 0.05
          ..color = Colors.black26,
      );

      final RRect inner = RRect.fromRectAndRadius(
        baseRect.deflate(cell * 0.95),
        Radius.circular(cell * 0.28),
      );
      canvas.drawRRect(inner, Paint()..color = Colors.white);

      for (int i = 0; i < 4; i++) {
        final Offset slot = BoardGeometry.baseSlots[seat][i] * cell;
        canvas.drawCircle(
          slot,
          cell * 0.44,
          Paint()..color = color.withValues(alpha: active ? 0.95 : 0.6),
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
      final double baseRadius = cell * 0.38;
      final double radius = baseRadius * spot.scale;
      final Offset liftedCenter = spot.center + Offset(0, spot.liftDy);

      if (spot.movable) {
        canvas.drawCircle(
          liftedCenter,
          radius * 1.42,
          Paint()..color = AppColors.accent.withValues(alpha: 0.6),
        );
        canvas.drawCircle(
          liftedCenter,
          radius * 1.2,
          Paint()..color = Colors.white.withValues(alpha: 0.95),
        );
      }

      // Ground shadow (stays on the tile while the token lifts during a hop).
      canvas.drawCircle(
        spot.center + Offset(0, cell * (spot.isAnimating ? 0.09 : 0.05)),
        baseRadius * (spot.isAnimating ? 0.88 : 1.0),
        Paint()
          ..color = Colors.black.withValues(alpha: spot.isAnimating ? 0.18 : 0.25),
      );

      // Pin base disc
      canvas.drawCircle(liftedCenter, radius, Paint()..color = color);
      canvas.drawCircle(
        liftedCenter,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = cell * 0.05
          ..color = Colors.black26,
      );

      // Teardrop / pin head above center
      final Offset head = liftedCenter + Offset(0, -radius * 0.36);
      final Path pin = Path()
        ..moveTo(liftedCenter.dx, liftedCenter.dy + radius * 0.52)
        ..quadraticBezierTo(
          liftedCenter.dx - radius * 0.85,
          head.dy + radius * 0.25,
          head.dx,
          head.dy - radius * 0.65,
        )
        ..quadraticBezierTo(
          liftedCenter.dx + radius * 0.85,
          head.dy + radius * 0.25,
          liftedCenter.dx,
          liftedCenter.dy + radius * 0.52,
        )
        ..close();

      canvas.drawPath(pin, Paint()..color = Colors.white);
      canvas.drawPath(
        pin,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = cell * 0.045
          ..color = Color.lerp(color, Colors.black, 0.25)!,
      );
      canvas.drawCircle(
        head + Offset(0, -radius * 0.05),
        radius * 0.42,
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(covariant LudoBoardPainter oldDelegate) =>
      oldDelegate.room.version != room.version ||
      oldDelegate.spots.length != spots.length ||
      oldDelegate.cell != cell ||
      oldDelegate.animValue != animValue ||
      oldDelegate.movableKey != movableKey;
}

/// Local copy of the safe-cell set avoids importing the engine into painters.
class LudoEngineSafe {
  const LudoEngineSafe._();
  static const Set<int> _cells = <int>{0, 8, 13, 21, 26, 34, 39, 47};
  static bool isSafe(int ringIndex) => _cells.contains(ringIndex);
}
