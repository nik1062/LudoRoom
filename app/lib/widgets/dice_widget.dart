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
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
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
      _controller.repeat();
    } else if (!widget.rolling && _controller.isAnimating) {
      _controller
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? _) {
        final bool spinning = widget.rolling;
        final double angle = spinning ? _controller.value * math.pi * 4 : 0;
        final int face = spinning
            ? 1 + ((_controller.value * 6).floor() % 6)
            : (widget.value ?? 0);
        return Semantics(
          button: widget.enabled,
          label: face == 0 ? 'Roll dice' : 'Dice shows $face',
          child: GestureDetector(
            onTap: widget.enabled ? widget.onTap : null,
            child: AnimatedOpacity(
              opacity: widget.enabled ? 1 : 0.45,
              duration: const Duration(milliseconds: 200),
              child: Transform.rotate(
                angle: angle,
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
                          alpha: widget.enabled ? 0.28 : 0.10,
                        ),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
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
