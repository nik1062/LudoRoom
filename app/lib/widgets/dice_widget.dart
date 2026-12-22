import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Tactile 3D glossy dice with pulsing active-turn cue and tumble/settle animation.
class DiceWidget extends StatefulWidget {
  const DiceWidget({
    super.key,
    required this.value,
    required this.onTap,
    this.rolling = false,
    this.enabled = true,
    this.size = 84,
    this.accentColor,
  });

  final int? value;
  final bool rolling;
  final bool enabled;
  final VoidCallback onTap;
  final double size;
  final Color? accentColor;

  @override
  State<DiceWidget> createState() => _DiceWidgetState();
}

class _DiceWidgetState extends State<DiceWidget> with TickerProviderStateMixin {
  static const List<int> _tumbleFaces = <int>[2, 5, 1, 4, 6, 3];

  late final AnimationController _rollController;
  late final AnimationController _settleController;
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _rollController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _settleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.rolling) {
      _rollController.repeat();
    } else if (widget.enabled) {
      _pulseController.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant DiceWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.rolling && !_rollController.isAnimating) {
      _settleController.stop();
      _pulseController.stop();
      _rollController.repeat();
    } else if (!widget.rolling && oldWidget.rolling) {
      _rollController
        ..stop()
        ..value = 0;
      if (widget.value != null) {
        AppState.instance.feedbackDiceLand();
        _settleController.forward(from: 0);
      }
      if (widget.enabled) {
        _pulseController.forward(from: 0);
      }
    } else if (!widget.rolling) {
      if (widget.enabled && !oldWidget.enabled) {
        _pulseController.forward(from: 0);
      } else if (!widget.enabled && _pulseController.isAnimating) {
        _pulseController
          ..stop()
          ..value = 0;
      }
    }
  }

  @override
  void dispose() {
    _rollController.dispose();
    _settleController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color accent = widget.accentColor ?? AppColors.primary;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[
        _rollController,
        _settleController,
        _pulseController,
      ]),
      builder: (BuildContext context, Widget? _) {
        final bool spinning = widget.rolling;
        final bool settling = _settleController.isAnimating;

        double angle = 0;
        double scaleX = 1.0;
        double scaleY = 1.0;
        double bounceY = 0;

        if (spinning) {
          final double t = _rollController.value;
          angle = t * math.pi * 4;
          final double squash = math.sin(t * math.pi * 2);
          scaleX = 1.0 + 0.12 * squash;
          scaleY = 1.0 - 0.08 * squash;
          bounceY = -6.0 * math.sin(t * math.pi * 2).abs();
        } else if (settling) {
          final double t = _settleController.value;
          final double decay = 1.0 - t;
          angle = math.sin(t * math.pi * 3) * 0.14 * decay;
          final double pop = math.sin(t * math.pi);
          scaleX = 1.0 + 0.12 * pop;
          scaleY = 1.0 - 0.06 * math.sin(t * math.pi * 2) * decay;
          bounceY = -4.0 * pop;
        }

        final int face = spinning
            ? _tumbleFaces[(_rollController.value * _tumbleFaces.length).floor() %
                _tumbleFaces.length]
            : (widget.value ?? 0);

        final double pulse = (widget.enabled && !spinning)
            ? math.sin(_pulseController.value * math.pi)
            : 0.0;
        final double boxSize = widget.size;
        final double radius = boxSize * 0.24;

        return Semantics(
          button: widget.enabled,
          label: face == 0 ? 'Roll dice' : 'Dice shows $face',
          child: GestureDetector(
            onTap: widget.enabled ? widget.onTap : null,
            child: AnimatedOpacity(
              opacity: widget.enabled || spinning ? 1.0 : 0.48,
              duration: const Duration(milliseconds: 200),
              child: Container(
                padding: EdgeInsets.all(boxSize * 0.06),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius + boxSize * 0.05),
                  color: accent.withValues(
                    alpha: widget.enabled
                        ? (isDark ? 0.22 : 0.14)
                        : (isDark ? 0.10 : 0.06),
                  ),
                  border: Border.all(
                    color: accent.withValues(
                      alpha: widget.enabled ? (0.45 + 0.45 * pulse) : 0.20,
                    ),
                    width: widget.enabled ? 2.0 : 1.2,
                  ),
                  boxShadow: widget.enabled && !spinning
                      ? <BoxShadow>[
                          BoxShadow(
                            color: accent.withValues(alpha: 0.22 + 0.24 * pulse),
                            blurRadius: 12 + 8 * pulse,
                            spreadRadius: 1 + 2 * pulse,
                          ),
                        ]
                      : null,
                ),
                child: Transform.translate(
                  offset: Offset(0, bounceY),
                  child: Transform.rotate(
                    angle: angle,
                    child: Transform.scale(
                      scaleX: scaleX,
                      scaleY: scaleY,
                      child: Container(
                        width: boxSize,
                        height: boxSize,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(radius),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[
                              Color(0xFFFFFFFF),
                              Color(0xFFF6F7FC),
                              Color(0xFFE4E7F2),
                            ],
                            stops: <double>[0.0, 0.58, 1.0],
                          ),
                          border: Border.all(
                            color: const Color(0xFFD0D5E6),
                            width: 1.5,
                          ),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: widget.enabled ? 0.28 : 0.14,
                              ),
                              blurRadius: 12,
                              offset: const Offset(0, 6),
                            ),
                            BoxShadow(
                              color: Colors.white.withValues(alpha: 0.85),
                              blurRadius: 2,
                              offset: const Offset(0, -1),
                            ),
                          ],
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            // Subtle top-edge glossy bevel highlight
                            Positioned(
                              top: 2,
                              left: boxSize * 0.12,
                              right: boxSize * 0.12,
                              child: Container(
                                height: boxSize * 0.08,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(boxSize),
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: <Color>[
                                      Colors.white.withValues(alpha: 0.9),
                                      Colors.white.withValues(alpha: 0.0),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (face == 0)
                              Center(
                                child: Icon(
                                  Icons.casino_outlined,
                                  size: boxSize * 0.48,
                                  color: accent.withValues(alpha: 0.65),
                                ),
                              )
                            else
                              CustomPaint(
                                painter: DiceFacePainter(face: face),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class DiceFacePainter extends CustomPainter {
  const DiceFacePainter({required this.face, this.pipColor});

  final int face;
  final Color? pipColor;

  static const Color _redPip = Color(0xFFD92638);
  static const Color _darkPip = Color(0xFF1D2235);

  static const List<Offset> _grid = <Offset>[
    Offset(0.27, 0.27),
    Offset(0.5, 0.27),
    Offset(0.73, 0.27),
    Offset(0.27, 0.5),
    Offset(0.5, 0.5),
    Offset(0.73, 0.5),
    Offset(0.27, 0.73),
    Offset(0.5, 0.73),
    Offset(0.73, 0.73),
  ];

  static const Map<int, List<int>> _pips = <int, List<int>>{
    1: <int>[4],
    2: <int>[0, 8],
    3: <int>[0, 4, 8],
    4: <int>[0, 2, 6, 8],
    5: <int>[0, 2, 4, 6, 8],
    6: <int>[0, 2, 3, 5, 6, 8],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final List<int> pips = _pips[face] ?? const <int>[];
    final double radius =
        face == 1 ? size.width * 0.115 : size.width * 0.088;
    final Color baseColor =
        pipColor ?? ((face == 1 || face == 6) ? _redPip : _darkPip);

    final Paint recessPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.22);
    final Paint pipPaint = Paint()..color = baseColor;
    final Paint highlightPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35);

    for (final int index in pips) {
      final Offset pos = _grid[index];
      final Offset center = Offset(pos.dx * size.width, pos.dy * size.height);

      // Subtle inner recess shadow (top-left) and rim catchlight (bottom-right).
      canvas.drawCircle(
        center + Offset(-radius * 0.10, -radius * 0.10),
        radius * 1.03,
        recessPaint,
      );
      canvas.drawCircle(center, radius, pipPaint);
      canvas.drawCircle(
        center + Offset(radius * 0.24, radius * 0.24),
        radius * 0.22,
        highlightPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant DiceFacePainter oldDelegate) =>
      oldDelegate.face != face || oldDelegate.pipColor != pipColor;
}

/// Small inline dice used in the move log and player pills.
class MiniDice extends StatelessWidget {
  const MiniDice({super.key, required this.value, this.size = 28});

  final int value;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFFFFFFFF), Color(0xFFE7EAF3)],
        ),
        borderRadius: BorderRadius.circular(size * 0.24),
        border: Border.all(
          color: const Color(0xFFD0D5E6),
        ),
      ),
      child: CustomPaint(painter: DiceFacePainter(face: value)),
    );
  }
}
