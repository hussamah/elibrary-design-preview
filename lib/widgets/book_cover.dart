import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';

/// A generated book cover (no copyrighted artwork).
class BookCover extends StatelessWidget {
  const BookCover({
    super.key,
    required this.book,
    required this.width,
    required this.height,
    this.progressBar = true,
    this.shadows = true,
  });

  final Book book;
  final double width;
  final double height;
  final bool progressBar;
  final bool shadows;

  @override
  Widget build(BuildContext context) {
    final c = book.cover;
    final titleSize = (width * 0.135).clamp(9.0, 22.0);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.only(
          topRight: Radius.circular(3),
          bottomRight: Radius.circular(3),
          topLeft: Radius.circular(1.5),
          bottomLeft: Radius.circular(1.5),
        ),
        boxShadow: !shadows
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 10,
                  offset: const Offset(4, 6),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 2,
                  offset: const Offset(1, 1),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.only(
          topRight: Radius.circular(3),
          bottomRight: Radius.circular(3),
          topLeft: Radius.circular(1.5),
          bottomLeft: Radius.circular(1.5),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [c.c1, c.c2],
                ),
              ),
            ),
            CustomPaint(painter: _CoverPattern(c)),
            // Spine shading on the left edge.
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: width * 0.07,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.black.withValues(alpha: 0.38),
                      Colors.white.withValues(alpha: 0.10),
                      Colors.black.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
            // Gloss
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [
                      Colors.white.withValues(alpha: 0.10),
                      Colors.white.withValues(alpha: 0.0),
                      Colors.black.withValues(alpha: 0.12),
                    ],
                    stops: const [0, 0.5, 1],
                  ),
                ),
              ),
            ),
            if (book.coverImage != null) ...[
              Positioned.fill(
                child: Image.memory(
                  book.coverImage!,
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.medium,
                  semanticLabel: book.title,
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: width * .07,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.black.withValues(alpha: .35),
                        Colors.white.withValues(alpha: .10),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [
                        Colors.white.withValues(alpha: .10),
                        Colors.transparent,
                        Colors.black.withValues(alpha: .12),
                      ],
                    ),
                  ),
                ),
              ),
            ] else
              Padding(
                padding: EdgeInsets.fromLTRB(
                  width * 0.13,
                  height * 0.08,
                  width * 0.08,
                  height * 0.07,
                ),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Column(
                    crossAxisAlignment: c.style % 2 == 0
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      Text(
                        book.author.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: c.style % 2 == 0
                            ? TextAlign.left
                            : TextAlign.center,
                        style: TextStyle(
                          fontFamily: T.latinUi,
                          fontSize: (width * 0.062).clamp(6.0, 10.0),
                          letterSpacing: 1.1,
                          fontWeight: FontWeight.w600,
                          color: c.ink.withValues(alpha: 0.85),
                        ),
                      ),
                      SizedBox(height: height * 0.05),
                      Text(
                        book.title,
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                        textAlign: c.style % 2 == 0
                            ? TextAlign.left
                            : TextAlign.center,
                        style: TextStyle(
                          fontFamily: c.style % 3 == 0 ? T.bookFont : T.latinUi,
                          fontSize:
                              book.title.split(' ').any((w) => w.length > 9)
                              ? titleSize * 0.82
                              : titleSize,
                          height: 1.05,
                          fontWeight: c.style % 3 == 0
                              ? FontWeight.w600
                              : FontWeight.w800,
                          color: c.ink,
                        ),
                      ),
                      const Spacer(),
                      if (book.hasAudio)
                        Align(
                          alignment: Alignment.centerRight,
                          child: Icon(
                            Icons.headphones_rounded,
                            size: (width * 0.14).clamp(9.0, 18.0),
                            color: c.ink.withValues(alpha: 0.8),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            if (progressBar && book.progress > 0 && book.progress < 1)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  height: 3.5,
                  color: Colors.black.withValues(alpha: 0.35),
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: book.progress,
                    child: Container(color: T.sky),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CoverPattern extends CustomPainter {
  _CoverPattern(this.c);
  final CoverDesign c;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = c.ink.withValues(alpha: 0.28);
    final w = size.width, h = size.height;
    switch (c.pattern) {
      case 1:
        // thin frame
        canvas.drawRect(Rect.fromLTWH(w * 0.1, h * 0.05, w * 0.82, h * 0.9), p);
        canvas.drawCircle(Offset(w * 0.62, h * 0.66), w * 0.2, p);
        canvas.drawCircle(
          Offset(w * 0.62, h * 0.66),
          w * 0.13,
          p..color = c.ink.withValues(alpha: 0.18),
        );
        break;
      case 2:
        // concentric arcs from bottom
        for (var i = 1; i <= 4; i++) {
          canvas.drawArc(
            Rect.fromCircle(
              center: Offset(w * 0.5, h * 1.02),
              radius: w * 0.18 * i,
            ),
            math.pi,
            math.pi,
            false,
            p,
          );
        }
        break;
      case 3:
        // diagonal lines band
        canvas.save();
        canvas.clipRect(Rect.fromLTWH(0, h * 0.62, w, h * 0.22));
        for (var x = -h; x < w + h; x += 7) {
          canvas.drawLine(
            Offset(x, h * 0.84),
            Offset(x + h * 0.22, h * 0.62),
            p..strokeWidth = 1.2,
          );
        }
        canvas.restore();
        break;
      default:
        // big soft circle
        canvas.drawCircle(
          Offset(w * 0.75, h * 0.3),
          w * 0.42,
          Paint()..color = Colors.white.withValues(alpha: 0.07),
        );
        canvas.drawLine(
          Offset(w * 0.13, h * 0.56),
          Offset(w * 0.55, h * 0.56),
          p,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _CoverPattern oldDelegate) => oldDelegate.c != c;
}
