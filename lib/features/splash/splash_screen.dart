import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/config.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../main.dart' show appStarted;
import '../auth/auth_screen.dart';
import '../shell/home_shell.dart';

/// Title-only splash: a black screen where the letters of DAZZLINGWINS sweep in one by one,
/// then a chrome shine runs across them (DAZZLING in silver, WINS in gold). No logo.
/// Stays at least [AppConfig.splashMinimum] while the session loads.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onReady});
  final Future<Widget> Function(BuildContext context) onReady;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

/// The two words and their metal colours (dark edge, mid, highlight).
const splashWords = <(String, List<Color>)>[
  ('DAZZLING', [Color(0xFF6E6E78), Color(0xFFD9DBE2), Colors.white]),
  ('WINS', [Color(0xFF8A6A1F), AppColors.gold, Color(0xFFFFF3C4)]),
];

/// When letter [index] of [count] starts and ends its entrance, as fractions of the intro.
(double, double) letterWindow(int index, int count) {
  const span = 0.42; // each letter takes 42% of the intro; the rest is the stagger
  final start = count <= 1 ? 0.0 : index * (1 - span) / (count - 1);
  return (start, math.min(1.0, start + span));
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..forward();
  late final AnimationController _shine = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));

  @override
  void initState() {
    super.initState();
    // The shine starts once every letter has landed, then repeats.
    _intro.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) _shine.repeat();
    });
    _go();
  }

  Future<void> _go() async {
    final results = await Future.wait<Object?>([
      widget.onReady(context).catchError((Object _) => const AuthScreen()),
      Future<void>.delayed(AppConfig.splashMinimum),
    ]);
    if (!mounted) return;
    var next = results.first as Widget;
    // A Google sign-in may have completed while the splash was showing.
    if (next is AuthScreen && Session.instance.isSignedIn) {
      await AppState.instance.refreshAll().timeout(const Duration(seconds: 6), onTimeout: () {});
      next = const HomeShell();
    }
    if (!mounted) return;
    appStarted.value = true;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 650),
      pageBuilder: (_, __, ___) => next,
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: child),
    ));
  }

  @override
  void dispose() {
    _intro.dispose();
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = AppTheme.display(44, weight: FontWeight.w900, color: Colors.white, height: 1).copyWith(letterSpacing: 1.5);
    final total = splashWords.fold<int>(0, (n, w) => n + w.$1.length);
    var index = 0;
    final words = <Widget>[];
    for (final (word, metal) in splashWords) {
      final letters = <Widget>[];
      for (final ch in word.split('')) {
        final (from, to) = letterWindow(index++, total);
        final t = CurvedAnimation(parent: _intro, curve: Interval(from, to, curve: Curves.easeOutCubic));
        letters.add(AnimatedBuilder(
          animation: t,
          builder: (_, child) => Opacity(
            opacity: t.value,
            child: Transform.translate(offset: Offset((1 - t.value) * -18, 0), child: child),
          ),
          child: Text(ch, style: style),
        ));
      }
      words.add(_Shine(animation: _shine, colors: metal, child: Row(mainAxisSize: MainAxisSize.min, children: letters)));
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Semantics(
              label: 'DazzlingWins',
              excludeSemantics: true,
              // A forward slant, like a fast logotype.
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.skewX(-0.18),
                child: Row(mainAxisSize: MainAxisSize.min, children: words),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints the child's letters with a metal gradient whose bright band sweeps left to right.
class _Shine extends StatelessWidget {
  const _Shine({required this.animation, required this.colors, required this.child});
  final Animation<double> animation;
  final List<Color> colors;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (_, child) {
          // The band travels from off the left edge to off the right edge.
          final x = -2.0 + animation.value * 4.0;
          return ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (rect) => LinearGradient(
              begin: Alignment(x - 1, -0.6),
              end: Alignment(x + 1, 0.6),
              colors: [colors[0], colors[1], colors[2], colors[1], colors[0]],
              stops: const [0.0, 0.35, 0.5, 0.65, 1.0],
              tileMode: TileMode.clamp,
            ).createShader(rect),
            child: child,
          );
        },
      );
}
