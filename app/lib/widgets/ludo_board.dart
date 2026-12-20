import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
    this.finished = false,
    this.scale = 1.0,
    this.hidden = false,
  });

  final int seat;
  final int index;
  final Offset center;
  final bool movable;
  final bool inBase;
  final bool finished;
  final double scale;
  final bool hidden;
}

class _ActiveMoveAnim {
  const _ActiveMoveAnim({
    required this.attackerSeat,
    required this.attackerIndex,
    required this.pathPositions,
    this.victimSeat,
    this.victimIndex,
    this.victimOldPos,
  });

  final int attackerSeat;
  final int attackerIndex;
  final List<int> pathPositions;
  final int? victimSeat;
  final int? victimIndex;
  final int? victimOldPos;

  bool get hasCapture =>
      victimSeat != null && victimIndex != null && victimOldPos != null;

  int get hopCount => math.max(1, pathPositions.length - 1);

  bool get isSniperCut => hasCapture && hopCount >= 6;
}

class _BoardOverlayEffects {
  const _BoardOverlayEffects({
    this.pacManCenter,
    this.pacManSeat,
    this.pacManAngle = 0,
    this.pacManMouth = 0,
    this.aimCenter,
    this.aimProgress = 0,
    this.trailStart,
    this.trailEnd,
    this.trailColor,
    this.trailOpacity = 0,
  });

  final Offset? pacManCenter;
  final int? pacManSeat;
  final double pacManAngle;
  final double pacManMouth;
  final Offset? aimCenter;
  final double aimProgress;
  final Offset? trailStart;
  final Offset? trailEnd;
  final Color? trailColor;
  final double trailOpacity;
}

/// Fully drawn 15x15 Ludo board with tappable tokens and step/cut animations.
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

class _LudoBoardState extends State<LudoBoard> with TickerProviderStateMixin {
  late final AnimationController _pulseController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  late final AnimationController _moveController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );

  _ActiveMoveAnim? _anim;
  int _lastHopHaptic = -1;
  bool _cutHapticFired = false;

  @override
  void initState() {
    super.initState();
    if (widget.enabled && widget.movable.isNotEmpty) {
      _pulseController.forward(from: 0);
    }
    _moveController.addListener(_onMoveTick);
    _moveController.addStatusListener((AnimationStatus status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() {
          _anim = null;
          _lastHopHaptic = -1;
          _cutHapticFired = false;
        });
      }
    });
  }

  void _onMoveTick() {
    final _ActiveMoveAnim? anim = _anim;
    if (anim == null) return;
    final double t = _moveController.value;
    final double hopShare = anim.hasCapture ? 0.45 : 1.0;

    if (t <= hopShare) {
      final double ht = (t / hopShare).clamp(0.0, 1.0);
      final int step = (ht * anim.hopCount).floor();
      if (step > _lastHopHaptic && step <= anim.hopCount) {
        _lastHopHaptic = step;
        HapticFeedback.selectionClick();
      }
    } else if (anim.hasCapture && !_cutHapticFired && t >= 0.62) {
      _cutHapticFired = true;
      if (anim.isSniperCut) {
        HapticFeedback.heavyImpact();
      } else {
        HapticFeedback.mediumImpact();
      }
    }
  }

  @override
  void didUpdateWidget(covariant LudoBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled &&
        widget.movable.isNotEmpty &&
        (oldWidget.movable.isEmpty ||
            oldWidget.turnSeat != widget.turnSeat ||
            !oldWidget.enabled)) {
      _pulseController.forward(from: 0);
    } else if (!widget.enabled || widget.movable.isEmpty) {
      _pulseController
        ..stop()
        ..value = 0;
    }
    _detectTokenAnimation(oldWidget.room.tokens, widget.room.tokens);
  }

  void _detectTokenAnimation(
    List<List<int>> oldTokens,
    List<List<int>> newTokens,
  ) {
    int? attackerSeat;
    int? attackerIndex;
    int? attackerOld;
    int? attackerNew;

    int? victimSeat;
    int? victimIndex;
    int? victimOld;

    for (int s = 0; s < math.min(oldTokens.length, newTokens.length); s++) {
      final List<int> o = oldTokens[s];
      final List<int> n = newTokens[s];
      for (int i = 0; i < math.min(o.length, n.length); i++) {
        if (o[i] == n[i]) continue;
        if (o[i] >= 0 && n[i] < 0) {
          victimSeat = s;
          victimIndex = i;
          victimOld = o[i];
        } else if (n[i] > o[i] || (o[i] < 0 && n[i] >= 0)) {
          attackerSeat = s;
          attackerIndex = i;
          attackerOld = o[i];
          attackerNew = n[i];
        }
      }
    }

    if (attackerSeat == null ||
        attackerIndex == null ||
        attackerOld == null ||
        attackerNew == null) {
      return;
    }

    final List<int> path = <int>[];
    if (attackerOld < 0) {
      path.add(attackerOld);
      path.add(attackerNew);
    } else {
      for (int p = attackerOld; p <= attackerNew; p++) {
        path.add(p);
      }
    }

    final _ActiveMoveAnim next = _ActiveMoveAnim(
      attackerSeat: attackerSeat,
      attackerIndex: attackerIndex,
      pathPositions: path,
      victimSeat: victimSeat,
      victimIndex: victimIndex,
      victimOldPos: victimOld,
    );

    final int hopMs = next.hopCount * 240;
    final int reverseMs = next.hasCapture && !next.isSniperCut
        ? math.min(950, math.max(350, (next.victimOldPos ?? 0) * 24))
        : 0;
    final int totalMs = next.hasCapture
        ? hopMs + (next.isSniperCut ? 1450 : 1200 + reverseMs)
        : math.max(360, hopMs);

    _lastHopHaptic = 0;
    _cutHapticFired = false;
    _anim = next;
    _moveController.duration = Duration(milliseconds: totalMs);
    _moveController.forward(from: 0);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _moveController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double side =
              math.min(constraints.maxWidth, constraints.maxHeight);
          final double cell = side / BoardGeometry.cells;
          return AnimatedBuilder(
            animation:
                Listenable.merge(<Listenable>[_pulseController, _moveController]),
            builder: (BuildContext context, Widget? _) {
              final _BoardBuildResult built = _buildAnimatedSpots(cell);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (TapUpDetails details) {
                  if (!widget.enabled || widget.movable.isEmpty) return;
                  double best = cell * 0.75;
                  int? bestIndex;
                  for (final BoardTokenSpot spot in built.spots) {
                    if (spot.seat != widget.turnSeat || !spot.movable) continue;
                    final double distance =
                        (spot.center - details.localPosition).distance;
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
                    spots: built.spots,
                    cell: cell,
                    pulse: _pulseController.value,
                    effects: built.effects,
                    animating: _anim != null,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  _BoardBuildResult _buildAnimatedSpots(double cell) {
    final _ActiveMoveAnim? anim = _anim;
    final double t = _moveController.value;

    final List<BoardTokenSpot> raw = <BoardTokenSpot>[];
    for (final int seat in widget.room.seats) {
      final List<int> tokens = seat < widget.room.tokens.length
          ? widget.room.tokens[seat]
          : const <int>[-1, -1, -1, -1];
      for (int i = 0; i < tokens.length; i++) {
        final int pos = tokens[i];
        raw.add(BoardTokenSpot(
          seat: seat,
          index: i,
          center: BoardGeometry.tokenCell(seat, i, pos) * cell,
          movable: seat == widget.turnSeat && widget.movable.contains(i),
          inBase: pos < 0,
          finished: pos >= BoardGeometry.kHomeStepValue,
        ));
      }
    }

    // Fan out stationary tokens that share a cell so every token stays tappable.
    final Map<String, List<BoardTokenSpot>> groups =
        <String, List<BoardTokenSpot>>{};
    for (final BoardTokenSpot spot in raw) {
      if (spot.inBase || spot.finished) continue;
      final bool isAnimParticipant = anim != null &&
          ((spot.seat == anim.attackerSeat &&
                  spot.index == anim.attackerIndex) ||
              (anim.hasCapture &&
                  spot.seat == anim.victimSeat &&
                  spot.index == anim.victimIndex));
      if (isAnimParticipant) continue;
      final String key =
          '${(spot.center.dx / cell).round()}:${(spot.center.dy / cell).round()}';
      groups.putIfAbsent(key, () => <BoardTokenSpot>[]).add(spot);
    }

    final List<BoardTokenSpot> spots = <BoardTokenSpot>[];
    for (final BoardTokenSpot spot in raw) {
      final bool isAttacker = anim != null &&
          spot.seat == anim.attackerSeat &&
          spot.index == anim.attackerIndex;
      final bool isVictim = anim != null &&
          anim.hasCapture &&
          spot.seat == anim.victimSeat &&
          spot.index == anim.victimIndex;

      if (spot.inBase || spot.finished || isAttacker || isVictim) {
        spots.add(spot);
        continue;
      }
      final String key =
          '${(spot.center.dx / cell).round()}:${(spot.center.dy / cell).round()}';
      final List<BoardTokenSpot> group = groups[key]!;
      final int index = group.indexOf(spot);
      final Offset nudge =
          BoardGeometry.overlapNudge(index, group.length) * cell;
      spots.add(BoardTokenSpot(
        seat: spot.seat,
        index: spot.index,
        center: spot.center + nudge,
        movable: spot.movable,
        inBase: false,
        finished: false,
      ));
    }

    if (anim == null || !_moveController.isAnimating) {
      return _BoardBuildResult(spots: spots);
    }

    // Override animated attacker (and victim, if any) positions.
    _BoardOverlayEffects effects = const _BoardOverlayEffects();
    final List<Offset> pathPx = <Offset>[
      for (final int p in anim.pathPositions)
        BoardGeometry.tokenCell(anim.attackerSeat, anim.attackerIndex, p) * cell,
    ];

    if (!anim.hasCapture) {
      final Offset hopped = _sampleHop(pathPx, t, cell);
      _replaceSpot(
        spots,
        anim.attackerSeat,
        anim.attackerIndex,
        hopped,
        scale: 1.0 + math.sin((t * anim.hopCount % 1.0) * math.pi) * 0.14,
      );
      return _BoardBuildResult(spots: spots);
    }

    // Capture animation (either Pac-Man for 1-5 hops or Sniper-Bullet for 6 hops).
    final Offset targetPx = BoardGeometry.tokenCell(
          anim.victimSeat!,
          anim.victimIndex!,
          anim.victimOldPos!,
        ) *
        cell;
    final Offset victimHomePx = BoardGeometry.tokenCell(
          anim.victimSeat!,
          anim.victimIndex!,
          -1,
        ) *
        cell;

    if (anim.isSniperCut) {
      // Phase 1 (0.00..0.42): Attacker hops to 1 cell before victim while aim logo locks on.
      // Phase 2 (0.42..0.58): Fast sniper dash into victim.
      // Phase 3 (0.58..0.82): Victim shoots like a bullet with fading trail to above home.
      // Phase 4 (0.82..1.00): Victim drops from above onto home slot.
      final List<Offset> approachPath = pathPx.length >= 2
          ? pathPx.sublist(0, pathPx.length - 1)
          : pathPx;
      final Offset preTarget = approachPath.last;
      final Offset dashDir = targetPx - preTarget;
      final Offset knockEnd = Offset(
        victimHomePx.dx,
        victimHomePx.dy - cell * 2.2,
      );

      if (t < 0.42) {
        final double ht = (t / 0.42).clamp(0.0, 1.0);
        final Offset pos = _sampleHop(approachPath, ht, cell);
        _replaceSpot(spots, anim.attackerSeat, anim.attackerIndex, pos);
        _replaceSpot(spots, anim.victimSeat!, anim.victimIndex!, targetPx);
        effects = _BoardOverlayEffects(
          aimCenter: targetPx,
          aimProgress: ht,
        );
      } else if (t < 0.58) {
        final double dt = Curves.easeInExpo.transform(((t - 0.42) / 0.16).clamp(0.0, 1.0));
        final Offset pos = Offset.lerp(preTarget, targetPx, dt)!;
        _replaceSpot(
          spots,
          anim.attackerSeat,
          anim.attackerIndex,
          pos,
          scale: 1.0 + math.sin(dt * math.pi) * 0.22,
        );
        _replaceSpot(spots, anim.victimSeat!, anim.victimIndex!, targetPx);
        effects = _BoardOverlayEffects(
          aimCenter: targetPx,
          aimProgress: 1.0,
          trailStart: preTarget,
          trailEnd: pos,
          trailColor: AppColors.seat(anim.attackerSeat),
          trailOpacity: 0.65,
        );
      } else if (t < 0.82) {
        final double bt = Curves.easeOutCubic.transform(((t - 0.58) / 0.24).clamp(0.0, 1.0));
        final Offset bulletPos = Offset.lerp(targetPx, knockEnd, bt)!;
        _replaceSpot(
          spots,
          anim.attackerSeat,
          anim.attackerIndex,
          targetPx + Offset(dashDir.dx * 0.08 * (1 - bt), dashDir.dy * 0.08 * (1 - bt)),
        );
        _replaceSpot(
          spots,
          anim.victimSeat!,
          anim.victimIndex!,
          bulletPos,
          scale: 0.92,
        );
        effects = _BoardOverlayEffects(
          trailStart: targetPx,
          trailEnd: bulletPos,
          trailColor: AppColors.seat(anim.victimSeat!),
          trailOpacity: (1.0 - bt * 0.85).clamp(0.0, 1.0),
        );
      } else {
        final double dropT = Curves.bounceOut.transform(((t - 0.82) / 0.18).clamp(0.0, 1.0));
        final Offset dropPos = Offset.lerp(knockEnd, victimHomePx, dropT)!;
        _replaceSpot(spots, anim.attackerSeat, anim.attackerIndex, targetPx);
        _replaceSpot(spots, anim.victimSeat!, anim.victimIndex!, dropPos);
      }
    } else {
      // Pac-Man Cut (1-5 tile hop) + Ludo King reverse-path return:
      // 1) 0.00..0.32: Hop to 1 cell before victim.
      // 2) 0.32..0.44: Become Pac-Man & lunge onto victim cell with mouth wide open.
      // 3) 0.44..0.60: Victim gets pulled into Pac-Man's open mouth & eaten.
      // 4) 0.60..0.72: Victim is ejected out from Pac-Man's back onto the track.
      // 5) 0.72..1.00: Victim zips backwards along the exact path it came from to home.
      final List<Offset> approachPath = pathPx.length >= 2
          ? pathPx.sublist(0, pathPx.length - 1)
          : pathPx;
      final Offset preTarget = approachPath.last;
      final double faceAngle = math.atan2(
        targetPx.dy - preTarget.dy,
        targetPx.dx - preTarget.dx,
      );
      final Offset mouthDir = Offset(math.cos(faceAngle), math.sin(faceAngle));
      final Offset backDir = -mouthDir;

      // Build victim's exact reverse path: victimOldPos -> ... -> 0 -> -1.
      final List<Offset> reversePath = <Offset>[];
      for (int p = anim.victimOldPos!; p >= 0; p--) {
        reversePath.add(
          BoardGeometry.tokenCell(anim.victimSeat!, anim.victimIndex!, p) * cell,
        );
      }
      reversePath.add(victimHomePx);

      if (t < 0.32) {
        final double ht = (t / 0.32).clamp(0.0, 1.0);
        final Offset pos = _sampleHop(approachPath, ht, cell);
        _replaceSpot(spots, anim.attackerSeat, anim.attackerIndex, pos);
        _replaceSpot(spots, anim.victimSeat!, anim.victimIndex!, targetPx);
      } else if (t < 0.44) {
        // Become Pac-Man BEFORE eating and lunge onto victim cell.
        final double lt = ((t - 0.32) / 0.12).clamp(0.0, 1.0);
        final Offset pacPos = Offset.lerp(preTarget, targetPx, lt)!;
        _replaceSpot(
          spots,
          anim.attackerSeat,
          anim.attackerIndex,
          pacPos,
          hidden: true,
        );
        _replaceSpot(spots, anim.victimSeat!, anim.victimIndex!, targetPx);
        effects = _BoardOverlayEffects(
          pacManCenter: pacPos,
          pacManSeat: anim.attackerSeat,
          pacManAngle: faceAngle,
          pacManMouth: 0.35 + lt * 0.95,
        );
      } else if (t < 0.60) {
        // Victim goes into Pac-Man's open mouth and gets eaten.
        final double et = ((t - 0.44) / 0.16).clamp(0.0, 1.0);
        final Offset mouthEntry = targetPx + mouthDir * (cell * 0.36);
        final Offset pulled = Offset.lerp(mouthEntry, targetPx, et)!;
        _replaceSpot(
          spots,
          anim.attackerSeat,
          anim.attackerIndex,
          targetPx,
          hidden: true,
        );
        _replaceSpot(
          spots,
          anim.victimSeat!,
          anim.victimIndex!,
          pulled,
          scale: (1.0 - et * 0.85).clamp(0.15, 1.0),
          hidden: et > 0.88,
        );
        effects = _BoardOverlayEffects(
          pacManCenter: targetPx,
          pacManSeat: anim.attackerSeat,
          pacManAngle: faceAngle,
          pacManMouth: 1.3 * (1.0 - et * 0.85),
        );
      } else if (t < 0.72) {
        // Eject victim out from Pac-Man's back.
        final double bt = ((t - 0.60) / 0.12).clamp(0.0, 1.0);
        final Offset backExit = targetPx + backDir * (cell * 0.65 * bt);
        _replaceSpot(
          spots,
          anim.attackerSeat,
          anim.attackerIndex,
          targetPx,
          hidden: bt < 0.65,
        );
        _replaceSpot(
          spots,
          anim.victimSeat!,
          anim.victimIndex!,
          backExit,
          scale: 0.4 + bt * 0.55,
        );
        if (bt < 0.65) {
          effects = _BoardOverlayEffects(
            pacManCenter: targetPx,
            pacManSeat: anim.attackerSeat,
            pacManAngle: faceAngle,
            pacManMouth: 0.15,
            trailStart: targetPx,
            trailEnd: backExit,
            trailColor: AppColors.seat(anim.victimSeat!),
            trailOpacity: 0.7,
          );
        }
      } else {
        // Follow back the exact path it came from all the way to home base.
        final double rt = ((t - 0.72) / 0.28).clamp(0.0, 1.0);
        final Offset backPos = _sampleLinearPath(reversePath, rt);
        _replaceSpot(spots, anim.attackerSeat, anim.attackerIndex, targetPx);
        _replaceSpot(
          spots,
          anim.victimSeat!,
          anim.victimIndex!,
          backPos,
          scale: 0.92,
        );
      }
    }

    return _BoardBuildResult(spots: spots, effects: effects);
  }

  Offset _sampleLinearPath(List<Offset> path, double t) {
    if (path.isEmpty) return Offset.zero;
    if (path.length == 1) return path.first;
    final int segments = path.length - 1;
    final double scaled = (t.clamp(0.0, 1.0)) * segments;
    final int idx = math.min(segments - 1, scaled.floor());
    final double localT = scaled - idx;
    return Offset.lerp(path[idx], path[idx + 1], localT)!;
  }

  Offset _sampleHop(List<Offset> path, double t, double cell) {
    if (path.isEmpty) return Offset.zero;
    if (path.length == 1) return path.first;
    final int segments = path.length - 1;
    final double scaled = (t.clamp(0.0, 1.0)) * segments;
    final int idx = math.min(segments - 1, scaled.floor());
    final double localT = scaled - idx;
    final Offset linear = Offset.lerp(path[idx], path[idx + 1], localT)!;
    final double hopLift = -math.sin(localT * math.pi) * cell * 0.42;
    return linear + Offset(0, hopLift);
  }

  void _replaceSpot(
    List<BoardTokenSpot> spots,
    int seat,
    int index,
    Offset center, {
    double scale = 1.0,
    bool hidden = false,
  }) {
    for (int i = 0; i < spots.length; i++) {
      if (spots[i].seat == seat && spots[i].index == index) {
        spots[i] = BoardTokenSpot(
          seat: seat,
          index: index,
          center: center,
          movable: spots[i].movable,
          inBase: false,
          finished: spots[i].finished,
          scale: scale,
          hidden: hidden,
        );
        return;
      }
    }
  }
}

class _BoardBuildResult {
  const _BoardBuildResult({
    required this.spots,
    this.effects = const _BoardOverlayEffects(),
  });

  final List<BoardTokenSpot> spots;
  final _BoardOverlayEffects effects;
}

class LudoBoardPainter extends CustomPainter {
  LudoBoardPainter({
    required this.room,
    required this.spots,
    required this.cell,
    this.pulse = 0,
    this.effects = const _BoardOverlayEffects(),
    this.animating = false,
  });

  final RoomState room;
  final List<BoardTokenSpot> spots;
  final double cell;
  final double pulse;
  final _BoardOverlayEffects effects;
  final bool animating;

  static const Color _boardPaper = Color(0xFFFFFDF7);
  static const Color _gridLine = Color(0xFFE6E0F7);
  static const Color _safeGrey = Color(0xFF9F96C5);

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

    _paintTrail(canvas);
    _paintTokens(canvas);
    _paintPacMan(canvas);
    _paintAimReticle(canvas);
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
        final Color starColor = startSeat != null
            ? AppColors.seat(startSeat).withValues(alpha: 0.72)
            : _safeGrey.withValues(alpha: 0.75);
        _drawStar(canvas, cellRect.center, cell * 0.24, starColor);
      }
    }
  }

  void _drawStar(Canvas canvas, Offset center, double outerR, Color color) {
    final double innerR = outerR * 0.45;
    final Path path = Path();
    for (int i = 0; i < 10; i++) {
      final double r = i.isEven ? outerR : innerR;
      final double angle = -math.pi / 2 + (i * math.pi / 5);
      final Offset p = center + Offset(math.cos(angle) * r, math.sin(angle) * r);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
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

  void _paintTrail(Canvas canvas) {
    if (effects.trailStart == null ||
        effects.trailEnd == null ||
        effects.trailOpacity <= 0) {
      return;
    }
    final Color c = effects.trailColor ?? AppColors.accent;
    final Paint glow = Paint()
      ..shader = LinearGradient(
        colors: <Color>[
          c.withValues(alpha: 0.0),
          c.withValues(alpha: effects.trailOpacity * 0.85),
        ],
      ).createShader(Rect.fromPoints(effects.trailStart!, effects.trailEnd!))
      ..strokeWidth = cell * 0.34
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(effects.trailStart!, effects.trailEnd!, glow);
  }

  void _paintTokens(Canvas canvas) {
    for (final BoardTokenSpot spot in spots) {
      if (spot.hidden) continue;
      final Color color = AppColors.seat(spot.seat);
      final double baseRadius = spot.finished ? cell * 0.25 : cell * 0.38;
      final double radius = baseRadius * spot.scale;

      if (spot.movable) {
        final double beat = math.sin(pulse * math.pi * 2).abs();
        final double ringScale = 1.32 + beat * 0.22;
        canvas.drawCircle(
          spot.center,
          radius * ringScale,
          Paint()..color = AppColors.accent.withValues(alpha: 0.55 - beat * 0.18),
        );
        canvas.drawCircle(
          spot.center,
          radius * 1.18,
          Paint()..color = Colors.white.withValues(alpha: 0.95),
        );
      }

      // Base ring shadow
      canvas.drawCircle(
        spot.center + Offset(0, cell * 0.05),
        radius,
        Paint()..color = Colors.black.withValues(alpha: 0.25),
      );

      // Pin base disc
      canvas.drawCircle(spot.center, radius, Paint()..color = color);
      canvas.drawCircle(
        spot.center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = cell * 0.05
          ..color = Colors.black26,
      );

      // Teardrop / pin head above center
      final Offset head = spot.center + Offset(0, -radius * 0.36);
      final Path pin = Path()
        ..moveTo(spot.center.dx, spot.center.dy + radius * 0.52)
        ..quadraticBezierTo(
          spot.center.dx - radius * 0.85,
          head.dy + radius * 0.25,
          head.dx,
          head.dy - radius * 0.65,
        )
        ..quadraticBezierTo(
          spot.center.dx + radius * 0.85,
          head.dy + radius * 0.25,
          spot.center.dx,
          spot.center.dy + radius * 0.52,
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

  void _paintPacMan(Canvas canvas) {
    if (effects.pacManCenter == null || effects.pacManSeat == null) return;
    final Offset c = effects.pacManCenter!;
    final double r = cell * 0.56;
    final Color color = AppColors.seat(effects.pacManSeat!);
    final double mouth = effects.pacManMouth.clamp(0.05, 1.3);

    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      effects.pacManAngle + mouth / 2,
      math.pi * 2 - mouth,
      true,
      Paint()..color = color,
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      effects.pacManAngle + mouth / 2,
      math.pi * 2 - mouth,
      true,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * 0.05
        ..color = Colors.white,
    );
    // Eye
    final Offset eye = c +
        Offset(
          math.cos(effects.pacManAngle - 0.8) * r * 0.42,
          math.sin(effects.pacManAngle - 0.8) * r * 0.42,
        );
    canvas.drawCircle(eye, r * 0.14, Paint()..color = Colors.white);
  }

  void _paintAimReticle(Canvas canvas) {
    if (effects.aimCenter == null) return;
    final Offset c = effects.aimCenter!;
    final double r = cell * (0.68 - effects.aimProgress * 0.14);
    final Paint stroke = Paint()
      ..color = Colors.redAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell * 0.06;

    canvas.drawCircle(c, r, stroke);
    canvas.drawCircle(c, r * 0.52, stroke);
    canvas.drawLine(c - Offset(r * 1.2, 0), c + Offset(r * 1.2, 0), stroke);
    canvas.drawLine(c - Offset(0, r * 1.2), c + Offset(0, r * 1.2), stroke);
  }

  @override
  bool shouldRepaint(covariant LudoBoardPainter oldDelegate) =>
      animating ||
      oldDelegate.room.version != room.version ||
      oldDelegate.spots.length != spots.length ||
      oldDelegate.cell != cell ||
      oldDelegate.pulse != pulse;
}

/// Local copy of the safe-cell set avoids importing the engine into painters.
class LudoEngineSafe {
  const LudoEngineSafe._();
  static const Set<int> _cells = <int>{0, 8, 13, 21, 26, 34, 39, 47};
  static bool isSafe(int ringIndex) => _cells.contains(ringIndex);
}
