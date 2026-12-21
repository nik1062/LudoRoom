import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Big animated dice. Tap to roll while it is your turn.
class DiceWidget extends StatefulWidget {
  const DiceWidget({
    super.key,
    required this.value,
    required this.onTap,
    this.rolling = false,
    this.enabled = true,
    this.size = 84,
  });

  final int? value;
  final bool rolling;
  final bool enabled;
  final VoidCallback onTap;
  final double size;

  @override
  State<DiceWidget> createState() => _DiceWidgetState();
}

class _DiceWidgetState extends State<DiceWidget>
    with TickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  late final AnimationController _landController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  @override
  void initState() {
    super.initState();
    if (widget.rolling) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant DiceWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.rolling && !_controller.isAnimating) {
      _landController.stop();
      _landController.value = 0;
      _controller.repeat();
    } else if (!widget.rolling && _controller.isAnimating) {
      _controller
        ..stop()
        ..value = 0;
      _landController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _landController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_controller, _landController]),
      builder: (BuildContext context, Widget? _) {
        final bool spinning = widget.rolling;
        final double t = _controller.value;
        final double landT = _landController.value;

        // Launch into the air, tumble, and land with a subtle bounce.
        final double arc = spinning ? math.sin(t * math.pi) : 0.0;
        final double landBounce = (!spinning && _landController.isAnimating)
            ? math.sin(landT * math.pi)
            : 0.0;

        final double liftY = spinning
            ? -arc * widget.size * 0.42
            : landBounce * 4.0;
        final double scale = spinning
            ? 1.0 + arc * 0.24
            : 1.0 - landBounce * 0.08;
        final double angleZ = spinning ? t * math.pi * 4 : 0.0;
        final double tiltX = spinning ? math.sin(t * math.pi * 2) * 0.45 : 0.0;
        final double tiltY = spinning ? math.cos(t * math.pi * 2) * 0.45 : 0.0;

        final int face = spinning
            ? 1 + ((t * 6).floor() % 6)
            : (widget.value ?? 0);

        final Matrix4 transform = Matrix4.identity()
          ..setEntry(3, 2, 0.002)
          ..translateByDouble(0.0, liftY, 0.0, 1.0)
          ..scaleByDouble(scale, scale, 1.0, 1.0)
          ..rotateX(tiltX)
          ..rotateY(tiltY)
          ..rotateZ(angleZ);

        // Keep rolled numbers crisp and readable even while awaiting move.
        final double opacity = (widget.enabled || spinning || face != 0)
            ? 1.0
            : 0.45;

        return Semantics(
          button: widget.enabled,
          label: face == 0 ? 'Roll dice' : 'Dice shows $face',
          child: GestureDetector(
            onTap: widget.enabled ? widget.onTap : null,
            child: AnimatedOpacity(
              opacity: opacity,
              duration: const Duration(milliseconds: 180),
              child: Transform(
                alignment: Alignment.center,
                transform: transform,
                child: Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(widget.size * 0.24),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.25),
                      width: 2,
                    ),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: AppColors.primary.withValues(
                          alpha: spinning
                              ? 0.16
                              : (widget.enabled ? 0.28 : 0.14),
                        ),
                        blurRadius: spinning ? 24 : 18,
                        offset: Offset(0, spinning ? 16 : 8),
                      ),
                    ],
                  ),
                  child: face == 0
                      ? Icon(
                          Icons.casino_outlined,
                          size: widget.size * 0.5,
                          color: AppColors.primary.withValues(alpha: 0.6),
                        )
                      : CustomPaint(
                          painter: DiceFacePainter(face: face),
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
  const DiceFacePainter({required this.face, this.pipColor = AppColors.textPrimary});

  final int face;
  final Color pipColor;

  static const List<Offset> _grid = <Offset>[
    Offset(0.28, 0.28),
    Offset(0.5, 0.28),
    Offset(0.72, 0.28),
    Offset(0.28, 0.5),
    Offset(0.5, 0.5),
    Offset(0.72, 0.5),
    Offset(0.28, 0.72),
    Offset(0.5, 0.72),
    Offset(0.72, 0.72),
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
    final double radius = size.width * 0.085;
    final Paint paint = Paint()..color = pipColor;
    for (final int index in pips) {
      final Offset position = _grid[index];
      canvas.drawCircle(
        Offset(position.dx * size.width, position.dy * size.height),
        radius,
        paint,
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.24),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.25),
        ),
      ),
      child: CustomPaint(painter: DiceFacePainter(face: value)),
    );
  }
}
