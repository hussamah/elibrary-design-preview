import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import 'book_cover.dart';

/// One wooden shelf row with books standing on it.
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
    final rnd = math.Random(seed * 31 + 7);
    final children = <Widget>[];
    for (var i = 0; i < books.length; i++) {
      final b = books[i];
      final hVar = 0.9 + rnd.nextDouble() * 0.1;
      final wVar = 0.86 + rnd.nextDouble() * 0.16;
      final lean = rnd.nextDouble() < 0.18 ? (rnd.nextBool() ? 0.06 : -0.05) : 0.0;
      children.add(_StandingBook(
        book: b,
        width: bookWidth * wVar,
        height: bookHeight * hVar,
        lean: lean,
        onTap: () => onTap(b),
        onLongPress: () => onLongPress(b),
      ));
      children.add(SizedBox(width: 6 + rnd.nextDouble() * 8));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: bookHeight + 18,
          child: Stack(
            children: [
              // Back wall shadow under the shelf above.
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
                      colors: [Colors.black.withValues(alpha: 0.45), Colors.black.withValues(alpha: 0)],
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
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: children,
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
    required this.book,
    required this.width,
    required this.height,
    required this.lean,
    required this.onTap,
    required this.onLongPress,
  });
  final Book book;
  final double width;
  final double height;
  final double lean;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  State<_StandingBook> createState() => _StandingBookState();
}

class _StandingBookState extends State<_StandingBook> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    Widget cover = BookCover(book: widget.book, width: widget.width, height: widget.height);
    if (widget.lean != 0) {
      cover = Transform(
        alignment: widget.lean > 0 ? Alignment.bottomLeft : Alignment.bottomRight,
        transform: Matrix4.rotationZ(widget.lean),
        child: cover,
      );
    }
    return Semantics(
      button: true,
      label: widget.book.title,
      child: GestureDetector(
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        child: AnimatedScale(
          scale: _down ? 0.96 : 1,
          duration: const Duration(milliseconds: 120),
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.only(left: widget.lean < 0 ? widget.height * 0.06 : 0),
            child: cover,
          ),
        ),
      ),
    );
  }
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
              colors: [Colors.black.withValues(alpha: 0.55), Colors.black.withValues(alpha: 0)],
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
        path.quadraticBezierTo(x + (nx - x) / 2, y + (rnd.nextDouble() - 0.5) * 3, nx, y + (rnd.nextDouble() - 0.5) * 1.5);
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
  bool shouldRepaint(covariant _WoodPainter oldDelegate) => oldDelegate.top != top;
}
