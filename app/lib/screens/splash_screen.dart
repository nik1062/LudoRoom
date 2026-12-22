import 'package:flutter/material.dart';
import 'package:ludo_room/state/app_state.dart';
import 'package:ludo_room/theme/app_theme.dart';

/// Dedicated animated GIF opening screen shown on every cold start.
///
/// Masks the GIF in a rounded-square clip on a deep teal-blue radial gradient,
/// waits for both the ~2.8s playback and [AppState.initialised], then replaces
/// itself via a fade transition so Back never returns here.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.nextBuilder,
  });

  final WidgetBuilder nextBuilder;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    _fade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.25, curve: Curves.easeOut),
    );
    _controller.addStatusListener(_onAnimationStatus);
    AppState.instance.addListener(_onAppStateChanged);
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_onAnimationStatus);
    AppState.instance.removeListener(_onAppStateChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _tryNavigate();
    }
  }

  void _onAppStateChanged() {
    if (_controller.status == AnimationStatus.completed) {
      _tryNavigate();
    }
  }

  void _tryNavigate() {
    if (_navigated || !mounted) return;
    if (!AppState.instance.initialised) return;
    _navigated = true;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (BuildContext ctx, Animation<double> _, Animation<double> _) =>
            widget.nextBuilder(ctx),
        transitionsBuilder: (
          BuildContext _,
          Animation<double> animation,
          Animation<double> _,
          Widget child,
        ) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 0.95,
            colors: <Color>[
              Color(0xFF134059),
              Color(0xFF0D2B3E),
              Color(0xFF071A26),
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: <Widget>[
              const Spacer(),
              FadeTransition(
                opacity: _fade,
                child: Container(
                  width: 220,
                  height: 220,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(36),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: AppColors.accent.withValues(alpha: 0.25),
                        blurRadius: 32,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(36),
                    child: Transform.scale(
                      scale: 1.06,
                      child: Image.asset(
                        'assets/images/splash_logo.gif',
                        width: 220,
                        height: 220,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Ludo Room',
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(64, 0, 64, 36),
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (BuildContext _, Widget? _) {
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: _controller.value,
                        minHeight: 3.5,
                        backgroundColor: Colors.white.withValues(alpha: 0.14),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppColors.accent,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
