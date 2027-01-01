import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import 'book_parallax.dart';

class LibraryLamp extends StatelessWidget {
  const LibraryLamp({super.key, this.fromCeiling = false});
  final bool fromCeiling;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final lamp = BookParallax.lampOf(context);
    return Semantics(
      excludeSemantics: fromCeiling,
      button: true,
      toggled: state.libraryLamp,
      label: state.isAr
          ? (state.libraryLamp ? 'إطفاء المصباح' : 'تشغيل المصباح')
          : (state.libraryLamp ? 'Turn lamp off' : 'Turn lamp on'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: state.toggleLibraryLamp,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _LampPainter(
              lamp,
              state.libraryLamp,
              fromCeiling: fromCeiling,
            ),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _LampPainter extends CustomPainter {
  _LampPainter(this.lamp, this.on, {this.fromCeiling = false})
    : super(repaint: lamp);
  final bool fromCeiling;
  final ValueListenable<double>? lamp;
  final bool on;

  @override
  void paint(Canvas canvas, Size size) {
    final rawAngle = lamp?.value ?? 0;
    final chainLength = math.max(20.0, size.height - 32);
    final angle = fromCeiling
        ? rawAngle * math.min(1.0, 48 / chainLength)
        : rawAngle;
    final pivot = Offset(size.width / 2, 0);
    final length = math.max(20.0, size.height - 32);

    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);

    // Mounting cap and alternating chain links along a slightly curved chain.
    if (!fromCeiling)
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-6, 0, 12, 3),
          const Radius.circular(1.5),
        ),
        Paint()..color = const Color(0xFF9C805B),
      );

    Offset point(double t) {
      final a = angle * (.72 + .28 * t);
      return Offset(-math.sin(a) * length * t, math.cos(a) * length * t);
    }

    final links = math.max(3, (length / 5).round());
    final metal = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..color = on ? const Color(0xFFC5A574) : const Color(0xFF82909F);
    for (var i = 0; i < links; i++) {
      final a = point(i / links);
      final b = point((i + 1) / links);
      final mid = (a + b) / 2;
      final d = b - a;
      canvas.save();
      canvas.translate(mid.dx, mid.dy);
      canvas.rotate(math.atan2(-d.dx, d.dy));
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: i.isEven ? 3.6 : 1.8,
          height: d.distance + 1.5,
        ),
        metal,
      );
      canvas.restore();
    }

    final end = point(1);
    canvas.translate(end.dx, end.dy);
    canvas.rotate(-angle);

    if (on) {
      canvas.drawCircle(
        const Offset(0, 25),
        19,
        Paint()
          ..shader = ui.Gradient.radial(const Offset(0, 25), 19, [
            const Color(0xFFFFC978).withValues(alpha: .32),
            const Color(0xFFFFC978).withValues(alpha: 0),
          ]),
      );
    }

    canvas.drawRect(
      const Rect.fromLTWH(-2, -1, 4, 6),
      Paint()..color = const Color(0xFFB18B55),
    );

    final shade = Path()
      ..moveTo(-5, 4)
      ..lineTo(5, 4)
      ..quadraticBezierTo(9, 7, 11, 13)
      ..lineTo(18, 23)
      ..lineTo(-18, 23)
      ..lineTo(-11, 13)
      ..quadraticBezierTo(-9, 7, -5, 4)
      ..close();
    canvas.drawPath(
      shade,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-18, 0),
          const Offset(18, 0),
          on
              ? const [
                  Color(0xFF79512E),
                  Color(0xFFD5A765),
                  Color(0xFFF0CA8C),
                  Color(0xFFAE7D43),
                  Color(0xFF68452C),
                ]
              : const [
                  Color(0xFF46515E),
                  Color(0xFF7C8792),
                  Color(0xFF919CA7),
                  Color(0xFF65717E),
                  Color(0xFF3C4652),
                ],
          const [0, .3, .45, .7, 1],
        ),
    );

    canvas.drawOval(
      const Rect.fromLTWH(-18, 21, 36, 5),
      Paint()..color = on ? const Color(0xFFFFE6B5) : const Color(0xFF53606D),
    );
    canvas.drawOval(
      const Rect.fromLTWH(-7, 22, 14, 8),
      Paint()..color = on ? const Color(0xFFFFF1CD) : const Color(0xFF8797A5),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LampPainter oldDelegate) =>
      oldDelegate.lamp != lamp ||
      oldDelegate.on != on ||
      oldDelegate.fromCeiling != fromCeiling;
}

class LibraryLampGlow extends StatelessWidget {
  const LibraryLampGlow({super.key, this.foreground = false});
  final bool foreground;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final lamp = BookParallax.lampOf(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return IgnorePointer(
      child: RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: state.libraryLamp ? 1 : 0),
          duration: reduced ? Duration.zero : const Duration(milliseconds: 650),
          curve: Curves.easeInOut,
          builder: (context, value, _) => CustomPaint(
            painter: _GlowPainter(
              lamp,
              value,
              foreground,
              Directionality.of(context) == TextDirection.rtl,
            ),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.lamp, this.on, this.foreground, this.rtl)
    : super(repaint: lamp);
  final bool rtl;
  final ValueListenable<double>? lamp;
  final double on;
  final bool foreground;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final angle = lamp?.value ?? 0;
    final content = math.min(size.width, 900.0);
    final left = (size.width - content) / 2;
    final rtl = this.rtl;
    final xBase = rtl ? left + 30 : left + content - 30;
    final x = xBase - math.sin(angle) * 150;
    final center = Offset(x, 125);

    if (foreground) {
      if (on < 1) {
        canvas.drawRect(
          rect,
          Paint()
            ..color = const Color(0xFF071426).withValues(alpha: .30 * (1 - on)),
        );
      }
      if (on > 0) {
        final radius = math.max(260.0, size.height * .72);
        canvas.drawRect(
          rect,
          Paint()
            ..shader = ui.Gradient.radial(
              center,
              radius,
              [
                const Color(0xFFFFC77E).withValues(alpha: .10 * on),
                const Color(0xFFFFC77E).withValues(alpha: .035 * on),
                const Color(0xFFFFC77E).withValues(alpha: 0),
              ],
              const [0, .45, 1],
            ),
        );
      }
      return;
    }

    if (on <= 0) return;
    final radius = math.max(240.0, size.width * .95);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          radius,
          [
            const Color(0xFFFFBD70).withValues(alpha: .25 * on),
            const Color(0xFFFFBD70).withValues(alpha: .09 * on),
            const Color(0xFFFFBD70).withValues(alpha: 0),
          ],
          const [0, .4, 1],
        ),
    );
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(covariant _GlowPainter oldDelegate) =>
      oldDelegate.on != on ||
      oldDelegate.lamp != lamp ||
      oldDelegate.foreground != foreground ||
      oldDelegate.rtl != rtl;
}
