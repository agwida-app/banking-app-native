import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'common.dart';

/// Full-screen welcome shown once each time the user enters the app: the logo
/// pops in while a gold ring draws around it, the greeting is written in
/// beneath it, then everything fades away to reveal the home screen.
/// Tapping anywhere skips it.
class WelcomeOverlay extends StatefulWidget {
  final AppColors colors;
  final String? name;
  final VoidCallback onDone;
  const WelcomeOverlay({super.key, required this.colors, required this.name, required this.onDone});

  @override
  State<WelcomeOverlay> createState() => _WelcomeOverlayState();
}

class _WelcomeOverlayState extends State<WelcomeOverlay> with SingleTickerProviderStateMixin {
  static const _total = Duration(milliseconds: 2600);

  late final AnimationController _c = AnimationController(vsync: this, duration: _total);

  // Timeline (fractions of the 2.6s run).
  late final Animation<double> _logoScale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.2, end: 1.12).chain(CurveTween(curve: Curves.easeOutCubic)), weight: 70),
    TweenSequenceItem(tween: Tween(begin: 1.12, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 30),
  ]).animate(CurvedAnimation(parent: _c, curve: const Interval(0.0, 0.32)));
  late final Animation<double> _logoTurn =
      Tween(begin: -0.35, end: 0.0).animate(CurvedAnimation(parent: _c, curve: const Interval(0.0, 0.32, curve: Curves.easeOutBack)));
  late final Animation<double> _logoFade = CurvedAnimation(parent: _c, curve: const Interval(0.0, 0.15, curve: Curves.easeOut));
  late final Animation<double> _ring = CurvedAnimation(parent: _c, curve: const Interval(0.12, 0.5, curve: Curves.easeInOutCubic));
  late final Animation<double> _glow = CurvedAnimation(parent: _c, curve: const Interval(0.45, 0.65, curve: Curves.easeOut));
  late final Animation<double> _title = CurvedAnimation(parent: _c, curve: const Interval(0.35, 0.62, curve: Curves.easeOut));
  late final Animation<double> _subtitle = CurvedAnimation(parent: _c, curve: const Interval(0.5, 0.75, curve: Curves.easeOut));
  late final Animation<double> _exit = CurvedAnimation(parent: _c, curve: const Interval(0.86, 1.0, curve: Curves.easeIn));

  bool _done = false;

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(_finish);
  }

  void _finish() {
    if (_done) return;
    _done = true;
    widget.onDone();
  }

  void _skip() {
    if (_c.value < 0.86) _c.animateTo(1.0, duration: const Duration(milliseconds: 260)).whenComplete(_finish);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final name = (widget.name ?? '').trim();
    final greeting = name.isEmpty ? 'أهلاً بك' : 'أهلاً بك، ${name.split(' ').first}';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _skip,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final exit = _exit.value;
          return Opacity(
            opacity: 1 - exit,
            child: Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.2),
                  radius: 1.1,
                  colors: [Color.lerp(colors.bg, colors.gold, 0.10 * _glow.value)!, colors.bg],
                ),
              ),
              child: Center(
                child: Transform.scale(
                  scale: 1 + 0.06 * exit,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 170,
                        height: 170,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // Soft halo that blooms once the ring closes.
                            Container(
                              width: 150,
                              height: 150,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(color: colors.gold.withValues(alpha: 0.35 * _glow.value), blurRadius: 40, spreadRadius: 4),
                                ],
                              ),
                            ),
                            CustomPaint(size: const Size(170, 170), painter: _RingPainter(progress: _ring.value, color: colors.gold)),
                            Opacity(
                              opacity: _logoFade.value,
                              child: Transform.rotate(
                                angle: _logoTurn.value * math.pi,
                                child: Transform.scale(scale: _logoScale.value, child: const AppLogo(size: 132)),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 26),
                      _Reveal(
                        value: _title.value,
                        child: Text(greeting,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: colors.text)),
                      ),
                      const SizedBox(height: 8),
                      Opacity(
                        opacity: _subtitle.value,
                        child: Transform.translate(
                          offset: Offset(0, 10 * (1 - _subtitle.value)),
                          child: Text('إدارة بطاقاتك',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: colors.gold, letterSpacing: 0.3)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Writes the child in from right to left (Arabic reading order) with a soft edge.
class _Reveal extends StatelessWidget {
  final double value;
  final Widget child;
  const _Reveal({required this.value, required this.child});

  @override
  Widget build(BuildContext context) {
    if (value <= 0) return Opacity(opacity: 0, child: child);
    if (value >= 1) return child;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => LinearGradient(
        begin: Alignment.centerRight,
        end: Alignment.centerLeft,
        colors: const [Colors.white, Colors.white, Colors.transparent],
        stops: [0, value, math.min(1, value + 0.12)],
      ).createShader(rect),
      child: Transform.translate(offset: Offset(0, 6 * (1 - value)), child: child),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;
  _RingPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 3 * math.pi / 2,
        colors: [color.withValues(alpha: 0.2), color, color],
        stops: const [0, 0.6, 1],
      ).createShader(rect);
    canvas.drawArc(rect.deflate(4), -math.pi / 2, 2 * math.pi * progress, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.color != color;
}
