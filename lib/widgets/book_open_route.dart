import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../screens/reader_screen.dart';
import '../theme.dart';
import 'book_cover.dart';
import 'shelf.dart';

class BookOpenRoute extends PageRouteBuilder<void> {
  BookOpenRoute({required BuildContext context, required this.book})
    : reduced = MediaQuery.disableAnimationsOf(context),
      super(
        opaque: false,
        barrierColor: Colors.transparent,
        transitionDuration: Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context) ? 180 : 1200,
        ),
        reverseTransitionDuration: Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context) ? 180 : 1200,
        ),
        pageBuilder: (context, animation, secondaryAnimation) =>
            _BookOpenTransition(book: book),
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            child,
      );

  final Book book;
  final bool reduced;
  bool _closing = false;
  bool _disposed = false;

  @override
  TickerFuture didPush() {
    final result = super.didPush();
    if (!reduced) {
      // Hold the initial shelf position until the lightweight first frame
      // has actually been rendered.
      controller!.stop();
    }
    return result;
  }

  void startOpening() {
    if (_closing || _disposed || reduced) return;
    controller!.forward(from: 0);
  }

  void pauseOpening() {
    if (_closing || _disposed) return;
    controller!.stop();
    controller!.value = 950 / 1200;
  }

  void resumeOpening() {
    if (_closing || _disposed) return;
    controller!.forward();
  }

  @override
  bool didPop(void result) {
    _closing = true;
    return super.didPop(result);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class _BookOpenTransition extends StatefulWidget {
  const _BookOpenTransition({required this.book});
  final Book book;

  @override
  State<_BookOpenTransition> createState() => _BookOpenTransitionState();
}

class _BookOpenTransitionState extends State<_BookOpenTransition> {
  late final BookOrigin? _initial = BookShelfAnchors.origin(widget.book.id);
  Widget? _reader;
  Animation<double>? _animation;
  BookOpenRoute? _route;
  bool _started = false;

  void _afterFrames(int count, VoidCallback callback) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (count <= 1) {
        callback();
      } else {
        _afterFrames(count - 1, callback);
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context)! as BookOpenRoute;
    _route = route;
    if (route.reduced) {
      _reader ??= RepaintBoundary(child: ReaderScreen(book: widget.book));
    }
    final a = route.animation!;
    if (_animation != a) {
      _animation?.removeStatusListener(_status);
      _animation?.removeListener(_progress);
      _animation = a;
      a.addStatusListener(_status);
      a.addListener(_progress);
    }
    if (!_started && !route.reduced) {
      _started = true;
      _afterFrames(2, route.startOpening);
    }
  }

  void _progress() {
    final route = _route;
    final a = _animation;
    if (route != null &&
        a != null &&
        !route.reduced &&
        !route._closing &&
        a.value > 0 &&
        BookShelfAnchors.hidden.value != widget.book.id) {
      BookShelfAnchors.setHidden(widget.book.id, true);
    }
    if (route == null ||
        a == null ||
        route.reduced ||
        route._closing ||
        _reader != null ||
        a.value < 950 / 1200) {
      return;
    }

    // Build and lay out the reader only after flight and cover opening.
    // Pause on the fully opened page so no expansion frames are skipped.
    _reader = RepaintBoundary(child: ReaderScreen(book: widget.book));
    route.pauseOpening();
    setState(() {});
    _afterFrames(2, route.resumeOpening);
  }

  void _status(AnimationStatus status) {
    // Restarting from zero at the beginning of opening also reports dismissed.
    // Restore the shelf book only after the closing animation finishes.
    if (status == AnimationStatus.dismissed && (_route?._closing ?? false)) {
      final wasHidden = BookShelfAnchors.hidden.value == widget.book.id;
      BookShelfAnchors.setHidden(widget.book.id, false);
      if (wasHidden && !MediaQuery.disableAnimationsOf(context)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          BookShelfAnchors.land(widget.book.id);
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    // Leave the original book visible until the flying book starts moving.
  }

  @override
  void dispose() {
    _animation?.removeStatusListener(_status);
    _animation?.removeListener(_progress);
    final id = widget.book.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      BookShelfAnchors.setHidden(id, false);
    });
    super.dispose();
  }

  double _phase(double ms, double start, double end) =>
      ((ms - start) / (end - start)).clamp(0.0, 1.0);

  Matrix4 _matrix(
    double ux,
    double uy,
    double vx,
    double vy,
    double x,
    double y,
  ) => Matrix4.fromList(<double>[
    ux,
    uy,
    0,
    0,
    vx,
    vy,
    0,
    0,
    0,
    0,
    1,
    0,
    x,
    y,
    0,
    1,
  ]);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final palette = ReadPalette.of(state.readTheme);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final animation = _animation!;

    if (reduced) {
      return FadeTransition(opacity: animation, child: _reader);
    }

    final book = widget.book;
    return LayoutBuilder(
      builder: (context, constraints) {
        final screen = constraints.biggest;
        final full = Offset.zero & screen;
        var targetW = math.min(screen.width * .68, 350.0);
        var targetH = targetW * 1.46;
        if (targetH > screen.height * .66) {
          targetH = screen.height * .66;
          targetW = targetH / 1.46;
        }
        final target = Rect.fromCenter(
          center: Offset(screen.width / 2, screen.height / 2),
          width: targetW,
          height: targetH,
        );

        final cover = RepaintBoundary(
          child: BookCover(
            book: book,
            width: targetW,
            height: targetH,
            progressBar: false,
            shadows: false,
          ),
        );
        final firstPage = RepaintBoundary(
          child: Container(
            color: palette.page,
            padding: const EdgeInsets.fromLTRB(22, 28, 22, 20),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'CHAPTER I',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: T.bookFont,
                      color: palette.muted,
                      fontSize: 12,
                      letterSpacing: 2,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Down the Rabbit-Hole',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: T.bookFont,
                      color: palette.text,
                      fontSize: 25,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Expanded(
                    child: Text(
                      'Alice was beginning to get very tired of sitting by her sister on the bank, and of having nothing to do: once or twice she had peeped into the book her sister was reading…',
                      overflow: TextOverflow.fade,
                      style: TextStyle(
                        fontFamily: T.bookFont,
                        color: palette.text,
                        fontSize: 17,
                        height: 1.6,
                        fontWeight: FontWeight.w400,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        return AnimatedBuilder(
          animation: animation,
          child: _reader ?? const SizedBox.shrink(),
          builder: (context, reader) {
            final ms = animation.value * 1200;
            final flightRaw = _phase(ms, 0, 450);
            // Opening starts gently, just as the closing flight does.
            final flight = (_route?._closing ?? false)
                ? Curves.easeOutCubic.transform(flightRaw)
                : Curves.easeInOutCubic.transform(flightRaw);
            final open = Curves.easeInOutCubic.transform(_phase(ms, 450, 950));
            final expand = Curves.easeInOutCubic.transform(
              _phase(ms, 950, 1200),
            );

            final origin = BookShelfAnchors.origin(book.id) ?? _initial;
            final start =
                origin?.rect ??
                Rect.fromCenter(
                  center: target.center + const Offset(0, 80),
                  width: targetW * .5,
                  height: targetH * .5,
                );

            var rect = Rect.lerp(start, target, flight)!;
            // Lift the book slightly before it settles in the centre.
            rect = rect.shift(Offset(0, -math.sin(math.pi * flightRaw) * 24));
            // Fit the open spread on the screen as the cover swings left.
            const maxAngle = math.pi * .78;
            final spreadRatio = -math.cos(maxAngle);
            final openedW = math.min(
              targetW,
              (screen.width - 24) / (1 + spreadRatio),
            );
            final openedH = targetH * openedW / targetW;
            final openedLeft =
                (screen.width - openedW * (1 + spreadRatio)) / 2 +
                openedW * spreadRatio;
            final opened = Rect.fromLTWH(
              openedLeft,
              (screen.height - openedH) / 2,
              openedW,
              openedH,
            );
            if (open > 0) rect = Rect.lerp(target, opened, open)!;

            final perspective = 1 - flight;
            final side = rect.width * (origin?.sideRatio ?? .17) * perspective;
            final depth =
                rect.height * (origin?.depthRatio ?? .07) * perspective;
            final frontW = math.max(1.0, rect.width - side);
            final frontH = math.max(1.0, rect.height - depth);

            final angle = maxAngle * open;
            final showInside = angle.abs() > math.pi / 2;

            Widget fitted(Widget child) => FittedBox(
              alignment: Alignment.topLeft,
              fit: BoxFit.fill,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(width: targetW, height: targetH, child: child),
            );

            final coverMatrix = Matrix4.identity()
              ..setEntry(3, 2, .00035)
              ..rotateY(angle);

            final pageRect = ms < 950
                ? Rect.fromLTWH(
                    rect.left + side,
                    rect.top + depth,
                    frontW,
                    frontH,
                  )
                : Rect.lerp(
                    Rect.fromLTWH(rect.left, rect.top, rect.width, rect.height),
                    full,
                    expand,
                  )!;

            final done = animation.status == AnimationStatus.completed;

            return Material(
              type: MaterialType.transparency,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: .48 * flight),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      ignoring: !done,
                      child: Transform(
                        transform: expand > 0 && !done
                            ? Matrix4.fromList(<double>[
                                pageRect.width / screen.width,
                                0,
                                0,
                                0,
                                0,
                                pageRect.height / screen.height,
                                0,
                                0,
                                0,
                                0,
                                1,
                                0,
                                pageRect.left,
                                pageRect.top,
                                0,
                                1,
                              ])
                            : Matrix4.identity(),
                        child: Opacity(
                          opacity: done || expand > 0 ? 1 : 0,
                          child: reader,
                        ),
                      ),
                    ),
                  ),
                  if (!done && expand > 0)
                    Positioned.fromRect(
                      rect: opened,
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: 1 - expand,
                          child: Transform(
                            alignment: Alignment.centerLeft,
                            transform: coverMatrix,
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    book.cover.c2,
                                    book.cover.c1,
                                    Color.lerp(
                                      book.cover.c1,
                                      Colors.black,
                                      .25,
                                    )!,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (!done) ...[
                    Positioned.fromRect(
                      key: const ValueKey('book-flight'),
                      rect: expand > 0 ? pageRect : rect,
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: 1 - expand,
                          child: expand > 0
                              ? DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: palette.page,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: .25,
                                        ),
                                        blurRadius: 24,
                                        offset: const Offset(0, 12),
                                      ),
                                    ],
                                  ),
                                  child: fitted(firstPage),
                                )
                              : Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Positioned(
                                      left: side,
                                      top: depth,
                                      width: frontW,
                                      height: frontH,
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            3,
                                          ),
                                          color: palette.page,
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(
                                                alpha: .25 + .30 * flight,
                                              ),
                                              blurRadius: 5 + 30 * flight,
                                              spreadRadius: 4 * flight,
                                              offset: Offset(
                                                0,
                                                3 + 20 * flight,
                                              ),
                                            ),
                                          ],
                                        ),
                                        child: open > 0
                                            ? fitted(firstPage)
                                            : null,
                                      ),
                                    ),
                                    if (perspective > .001) ...[
                                      Positioned(
                                        left: 0,
                                        top: 0,
                                        width: 1,
                                        height: frontH,
                                        child: Transform(
                                          alignment: Alignment.topLeft,
                                          transform: _matrix(
                                            side,
                                            depth,
                                            0,
                                            1,
                                            0,
                                            0,
                                          ),
                                          child: ColoredBox(
                                            color: Color.lerp(
                                              book.cover.c1,
                                              Colors.black,
                                              .25,
                                            )!,
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        left: 0,
                                        top: 0,
                                        width: frontW,
                                        height: 1,
                                        child: Transform(
                                          alignment: Alignment.topLeft,
                                          transform: _matrix(
                                            1,
                                            0,
                                            side,
                                            depth,
                                            0,
                                            0,
                                          ),
                                          child: const ColoredBox(
                                            color: Color(0xFFE8DDC5),
                                          ),
                                        ),
                                      ),
                                    ],
                                    Positioned(
                                      left: side,
                                      top: depth,
                                      width: frontW,
                                      height: frontH,
                                      child: Transform(
                                        alignment: Alignment.centerLeft,
                                        transform: coverMatrix,
                                        child: showInside
                                            ? Transform(
                                                alignment: Alignment.center,
                                                transform: Matrix4.rotationY(
                                                  math.pi,
                                                ),
                                                child: Container(
                                                  decoration: BoxDecoration(
                                                    border: Border.all(
                                                      color: Colors.white
                                                          .withValues(
                                                            alpha: .18,
                                                          ),
                                                    ),
                                                    gradient: LinearGradient(
                                                      colors: [
                                                        Color.lerp(
                                                          book.cover.c1,
                                                          Colors.black,
                                                          .25,
                                                        )!,
                                                        book.cover.c1,
                                                        book.cover.c2,
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              )
                                            : fitted(cover),
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}
