import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Brand colours taken from the logo.
const _navyDeep = Color(0xFF070E24);
const _navy = Color(0xFF0E2560);

/// Full-screen welcome shown each time the user enters the app, in the style
/// of a brand intro: the logo's gold card badge pops in alone, the rest of
/// the logo unfolds out of it and holds, then the logo folds
/// back into the badge and the whole screen fades away to the home screen.
/// Tapping anywhere skips it.
class WelcomeOverlay extends StatefulWidget {
  final VoidCallback onDone;
  const WelcomeOverlay({super.key, required this.onDone});

  @override
  State<WelcomeOverlay> createState() => _WelcomeOverlayState();
}

class _WelcomeOverlayState extends State<WelcomeOverlay> with SingleTickerProviderStateMixin {
  static const _total = Duration(milliseconds: 3200);
  static const _logoSize = 260.0;

  // Where the gold card badge sits inside the logo image (fractions of its size).
  static const _badgeCenter = Offset(0.5, 0.75);
  static const _badgeRadius = 0.13;
  static const _fullRadius = 0.82;

  late final AnimationController _c = AnimationController(vsync: this, duration: _total);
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
    if (_c.value < 0.9) _c.animateTo(1.0, duration: const Duration(milliseconds: 250)).whenComplete(_finish);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _seg(double t, double a, double b, [Curve curve = Curves.linear]) => curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  /// Radius of the visible part of the logo, as a fraction of its size.
  double _revealRadius(double t) {
    if (t < 0.15) return _badgeRadius * _seg(t, 0.0, 0.15, Curves.easeOutBack);
    if (t < 0.24) return _badgeRadius;
    if (t < 0.50) return _badgeRadius + (_fullRadius - _badgeRadius) * _seg(t, 0.24, 0.50, Curves.easeInOutCubic);
    if (t < 0.74) return _fullRadius;
    if (t < 0.88) return _fullRadius - (_fullRadius - _badgeRadius) * _seg(t, 0.74, 0.88, Curves.easeInOutCubic);
    return _badgeRadius;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _skip,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final r = _revealRadius(t);
          // 0 while only the badge shows, 1 while the full logo is unfolded.
          final unfold = _seg(t, 0.24, 0.50, Curves.easeInOutCubic) * (1 - _seg(t, 0.74, 0.88, Curves.easeInOutCubic));
          final badgePulse = 1 + 0.08 * math.sin(math.pi * _seg(t, 0.15, 0.24));
          final scale = (0.92 + 0.08 * _seg(t, 0.24, 0.50, Curves.easeOutCubic)) * badgePulse;
          final out = _seg(t, 0.88, 1.0, Curves.easeIn);

          return Opacity(
            opacity: 1 - out,
            child: Container(
              decoration: const BoxDecoration(
                gradient: RadialGradient(center: Alignment(0, -0.1), radius: 1.0, colors: [_navy, _navyDeep]),
              ),
              child: Center(
                child: Transform.translate(
                  // While it is alone the badge sits at the centre of the
                  // screen; once unfolded the whole logo is centred.
                  offset: Offset(0, -_logoSize * (_badgeCenter.dy - 0.5) * (1 - unfold)),
                  child: Transform.scale(
                    scale: scale * (1 - 0.35 * out),
                    child: SizedBox(
                      width: _logoSize,
                      height: _logoSize,
                      child: ClipPath(
                        clipper: _CircleReveal(center: _badgeCenter, radius: r),
                        child: Image.asset('assets/images/logo.png', fit: BoxFit.contain, filterQuality: FilterQuality.medium),
                      ),
                    ),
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

/// Circular window onto the logo, centred on the gold card badge.
class _CircleReveal extends CustomClipper<Path> {
  final Offset center;
  final double radius;
  const _CircleReveal({required this.center, required this.radius});

  @override
  Path getClip(Size size) => Path()
    ..addOval(Rect.fromCircle(
      center: Offset(center.dx * size.width, center.dy * size.height),
      radius: math.max(0, radius) * size.width,
    ));

  @override
  bool shouldReclip(_CircleReveal old) => old.radius != radius || old.center != center;
}
