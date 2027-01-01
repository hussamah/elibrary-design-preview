import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import 'book_cover.dart';

/// One wooden shelf row with 3D books standing on it.
class ShelfRow extends StatelessWidget {
  const ShelfRow({
    super.key,
    required this.books,
    required this.bookWidth,
    required this.bookHeight,
    required this.onTap,
    required this.onLongPress,
    this.seed = 0,
  });

  final List<Book> books;
  final double bookWidth;
  final double bookHeight;
  final void Function(Book) onTap;
  final void Function(Book) onLongPress;
  final int seed;

  static const plankHeight = 16.0;
  static const lipHeight = 12.0;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: bookHeight + 28,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 26,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.45),
                        Colors.black.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final rnd = math.Random(seed * 31 + 7);
                        // Keep the same book size on a partially filled last shelf.
                        final slot = math.max(
                          1.0,
                          math.min(
                            bookWidth + 10,
                            constraints.maxWidth / math.max(1, books.length),
                          ),
                        );
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final b in books)
                              _StandingBook(
                                key: ValueKey(b.id),
                                book: b,
                                slotWidth: slot,
                                width:
                                    (slot - 7) *
                                    (0.90 + rnd.nextDouble() * 0.10),
                                height:
                                    bookHeight *
                                    (0.90 + rnd.nextDouble() * 0.10),
                                lean: (rnd.nextDouble() - 0.5) * 0.055,
                                angle: 0.43 + rnd.nextDouble() * 0.10,
                                thickness: 0.27 + rnd.nextDouble() * 0.09,
                                onTap: () => onTap(b),
                                onLongPress: () => onLongPress(b),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const WoodPlank(),
      ],
    );
  }
}

class _StandingBook extends StatefulWidget {
  const _StandingBook({
    super.key,
    required this.book,
    required this.slotWidth,
    required this.width,
    required this.height,
    required this.lean,
    required this.angle,
    required this.thickness,
    required this.onTap,
    required this.onLongPress,
  });
  final Book book;
  final double slotWidth;
  final double width;
  final double height;
  final double lean;
  final double angle;
  final double thickness;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  State<_StandingBook> createState() => _StandingBookState();
}

class _StandingBookState extends State<_StandingBook> {
  bool _down = false;
  bool _hover = false;

  Matrix4 _face(List<double> o, List<double> u, List<double> v) {
    return Matrix4.fromList(<double>[
      u[0],
      u[1],
      u[2],
      0,
      v[0],
      v[1],
      v[2],
      0,
      0,
      0,
      1,
      0,
      o[0],
      o[1],
      o[2],
      1,
    ]);
  }

  Offset _project(Matrix4 m, double x, double y) {
    final s = m.storage;
    final w = s[3] * x + s[7] * y + s[15];
    return Offset(
      (s[0] * x + s[4] * y + s[12]) / w,
      (s[1] * x + s[5] * y + s[13]) / w,
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.book;
    final c = b.cover;
    final w = widget.width;
    final h = widget.height;
    final d = w * widget.thickness;
    final boxW = widget.slotWidth;
    final boxH = h + 20;
    final active = _down || _hover;

    final front = SizedBox(
      width: w,
      height: h,
      child: Stack(
        fit: StackFit.expand,
        children: [
          BookCover(book: b, width: w, height: h, shadows: false),
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.16),
                  width: 0.7,
                ),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  stops: const [0, 0.28, 0.48, 0.72, 1],
                  colors: [
                    Colors.white.withValues(alpha: 0.20),
                    Colors.white.withValues(alpha: 0.07),
                    Colors.white.withValues(alpha: 0.0),
                    Colors.black.withValues(alpha: 0.04),
                    Colors.black.withValues(alpha: 0.24),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final spine = CustomPaint(size: Size(d, h), painter: _SpinePainter(c));
    final top = CustomPaint(size: Size(w, d), painter: _PageEdgesPainter(c));

    final faces = [spine, top, front];
    final faceMatrices = [
      // Left spine: local x runs from the back towards the front.
      _face([0, 0, d], [0, 0, -1], [0, 1, 0]),
      // Top page block: local y runs from the back towards the front.
      _face([0, 0, d], [1, 0, 0], [0, 0, -1]),
      _face([0, 0, 0], [1, 0, 0], [0, 1, 0]),
    ];
    final faceSizes = [Size(d, h), Size(w, d), Size(w, h)];

    return Semantics(
      button: true,
      label: b.title,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          child: SizedBox(
            width: boxW,
            height: boxH,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: active ? 1 : 0),
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              builder: (context, lift, _) {
                final yaw = -(widget.angle - lift * 0.13);
                final scene = Matrix4.translationValues(w / 2, h / 2, 0)
                  ..multiply(Matrix4.identity()..setEntry(3, 2, 0.0011))
                  ..multiply(Matrix4.rotationZ(widget.lean * (1 - lift * 0.5)))
                  ..multiply(Matrix4.rotationX(0.30 + lift * 0.03))
                  ..multiply(Matrix4.rotationY(yaw))
                  ..multiply(Matrix4.translationValues(-w / 2, -h / 2, 0));

                final transformed = [
                  for (final f in faceMatrices)
                    Matrix4.copy(scene)..multiply(f),
                ];
                var minX = double.infinity, maxX = -double.infinity;
                var minY = double.infinity, maxY = -double.infinity;
                for (var i = 0; i < transformed.length; i++) {
                  final fs = faceSizes[i];
                  for (final p in [
                    Offset.zero,
                    Offset(fs.width, 0),
                    Offset(0, fs.height),
                    Offset(fs.width, fs.height),
                  ]) {
                    final q = _project(transformed[i], p.dx, p.dy);
                    minX = math.min(minX, q.dx);
                    maxX = math.max(maxX, q.dx);
                    minY = math.min(minY, q.dy);
                    maxY = math.max(maxY, q.dy);
                  }
                }

                // Fit within the slot, including the area needed for a lift.
                final fit = math.min(
                  1.0,
                  math.min((boxW - 3) / (maxX - minX), h / (maxY - minY)),
                );
                final shownW = (maxX - minX) * fit;
                final dx = (boxW - shownW) / 2 - minX * fit;
                final dy = boxH - maxY * fit - 5 * lift;
                final outer = Matrix4.translationValues(dx, dy, 0)
                  ..multiply(Matrix4.diagonal3Values(fit, fit, 1));

                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Cast shadow on the back of the bookcase.
                    Positioned(
                      left: (boxW - shownW) / 2 + 4,
                      bottom: 3,
                      width: shownW,
                      height: (maxY - minY) * fit - 4,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.48),
                                blurRadius: 12 + lift * 6,
                                spreadRadius: -2,
                                offset: Offset(5 + lift * 3, 3),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Soft contact shadow where the book meets the wooden shelf.
                    Positioned(
                      left: (boxW - shownW) / 2 - 2,
                      bottom: -7,
                      width: shownW + 6,
                      height: 13,
                      child: const IgnorePointer(
                        child: CustomPaint(painter: _ContactShadowPainter()),
                      ),
                    ),
                    for (var i = 0; i < faces.length; i++)
                      Positioned(
                        left: 0,
                        top: 0,
                        width: faceSizes[i].width,
                        height: faceSizes[i].height,
                        child: Transform(
                          transform: Matrix4.copy(outer)
                            ..multiply(transformed[i]),
                          child: faces[i],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _SpinePainter extends CustomPainter {
  const _SpinePainter(this.c);
  final CoverDesign c;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final dark = Color.lerp(c.c2, Colors.black, 0.48)!;
    final mid = Color.lerp(c.c1, Colors.black, 0.22)!;
    final light = Color.lerp(c.c1, Colors.white, 0.18)!;
    final path = Path()
      ..moveTo(0, 1.5)
      ..quadraticBezierTo(size.width * 0.5, -0.5, size.width, 0)
      ..lineTo(size.width, size.height)
      ..quadraticBezierTo(
        size.width * 0.4,
        size.height + 0.5,
        0,
        size.height - 1.5,
      )
      ..close();
    canvas.save();
    canvas.clipPath(path);
    canvas.drawRect(
      r,
      Paint()
        ..shader = LinearGradient(
          colors: [dark, mid, light, mid, dark],
          stops: const [0, 0.25, 0.62, 0.86, 1],
        ).createShader(r),
    );
    final band = Paint()..color = c.ink.withValues(alpha: 0.48);
    for (final y in [0.09, 0.12, 0.87, 0.90]) {
      canvas.drawRect(
        Rect.fromLTWH(
          0,
          size.height * y,
          size.width,
          math.max(0.8, size.height * 0.009),
        ),
        band,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SpinePainter oldDelegate) => oldDelegate.c != c;
}

class _PageEdgesPainter extends CustomPainter {
  const _PageEdgesPainter(this.c);
  final CoverDesign c;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..color = Color.lerp(c.c1, Colors.black, 0.25)!);
    final board = (size.height * 0.11).clamp(1.2, 3.0);
    final paper = Rect.fromLTRB(
      size.width * 0.025,
      board,
      size.width - 1.2,
      size.height - board,
    );
    canvas.drawRect(
      paper,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFFB9AA8D),
            Color(0xFFF1E7D0),
            Color(0xFFE4D8BE),
            Color(0xFFF8F0DF),
          ],
          stops: [0, 0.18, 0.7, 1],
        ).createShader(paper),
    );
    final line = Paint()
      ..color = const Color(0xFF8F8066).withValues(alpha: 0.55)
      ..strokeWidth = 0.55;
    const count = 9;
    for (var i = 1; i < count; i++) {
      final y = paper.top + paper.height * i / count;
      canvas.drawLine(Offset(paper.left, y), Offset(paper.right, y), line);
    }
    canvas.drawRect(
      Rect.fromLTWH(0, size.height - board, size.width, board),
      Paint()..color = Color.lerp(c.c1, Colors.white, 0.22)!,
    );
  }

  @override
  bool shouldRepaint(covariant _PageEdgesPainter oldDelegate) =>
      oldDelegate.c != c;
}

class _ContactShadowPainter extends CustomPainter {
  const _ContactShadowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height * 0.48);
    canvas.scale(size.width / 2, size.height / 2);
    canvas.drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black.withValues(alpha: 0.78),
            Colors.black.withValues(alpha: 0.42),
            Colors.black.withValues(alpha: 0),
          ],
          stops: const [0, 0.5, 1],
        ).createShader(const Rect.fromLTRB(-1, -1, 1, 1)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ContactShadowPainter oldDelegate) => false;
}

/// Wooden plank: top surface + front lip with grain.
class WoodPlank extends StatelessWidget {
  const WoodPlank({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: ShelfRow.plankHeight,
          width: double.infinity,
          child: CustomPaint(painter: _WoodPainter(top: true)),
        ),
        SizedBox(
          height: ShelfRow.lipHeight,
          width: double.infinity,
          child: CustomPaint(painter: _WoodPainter(top: false)),
        ),
        Container(
          height: 10,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.55),
                Colors.black.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _WoodPainter extends CustomPainter {
  _WoodPainter({required this.top});
  final bool top;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final colors = top
        ? const [Color(0xFF9A6840), T.woodTop, Color(0xFF5A3620)]
        : const [Color(0xFF6A4126), Color(0xFF4E2E1A), T.woodEdge];
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ).createShader(rect),
    );
    final rnd = math.Random(top ? 3 : 9);
    final grain = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 9; i++) {
      final y = rnd.nextDouble() * size.height;
      grain
        ..strokeWidth = 0.6 + rnd.nextDouble() * 1.1
        ..color = (rnd.nextBool() ? Colors.black : const Color(0xFFC08A55))
            .withValues(alpha: 0.10 + rnd.nextDouble() * 0.12);
      final path = Path()..moveTo(0, y);
      var x = 0.0;
      while (x < size.width) {
        final nx = x + 30 + rnd.nextDouble() * 60;
        path.quadraticBezierTo(
          x + (nx - x) / 2,
          y + (rnd.nextDouble() - 0.5) * 3,
          nx,
          y + (rnd.nextDouble() - 0.5) * 1.5,
        );
        x = nx;
      }
      canvas.drawPath(path, grain);
    }
    if (top) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, 1.2),
        Paint()..color = const Color(0xFFD2A06A).withValues(alpha: 0.45),
      );
    } else {
      canvas.drawRect(
        Rect.fromLTWH(0, size.height - 1.5, size.width, 1.5),
        Paint()..color = Colors.black.withValues(alpha: 0.5),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WoodPainter oldDelegate) =>
      oldDelegate.top != top;
}
