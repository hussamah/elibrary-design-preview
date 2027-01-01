import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox;

/// Keeps the original page layout and lets the reader scroll above the player.
class PlayerScrollPage extends StatefulWidget {
  const PlayerScrollPage({
    super.key,
    required this.pageNumber,
    required this.inset,
    this.topInset = 0,
    required this.color,
    required this.active,
    required this.child,
  });

  final int pageNumber;
  final double inset;
  final double topInset;
  final Color color;
  final bool active;
  final Widget child;

  @override
  State<PlayerScrollPage> createState() => _PlayerScrollPageState();
}

class PlayerScrollScope extends InheritedWidget {
  const PlayerScrollScope({
    super.key,
    required this.state,
    required super.child,
  });

  final State<PlayerScrollPage> state;

  static void report(
    BuildContext context,
    RenderBox source,
    int? word,
    Rect? rect,
  ) {
    final scope = context.getInheritedWidgetOfExactType<PlayerScrollScope>();
    final state = scope?.state;
    if (state is _PlayerScrollPageState && state.mounted) {
      state._report(source, word, rect);
    }
  }

  @override
  bool updateShouldNotify(PlayerScrollScope oldWidget) =>
      state != oldWidget.state;
}

class _PlayerScrollPageState extends State<PlayerScrollPage> {
  final _controller = ScrollController();
  final _contentKey = GlobalKey();
  Rect? _wordRect;
  int? _word;
  bool _scheduled = false;
  final Set<int> _pointers = {};
  bool _userScrolled = false;

  bool get _hasOverlay => widget.inset > 0 || widget.topInset > 0;
  double get _maxScroll => widget.inset + widget.topInset;
  double _animatedTop = 0;

  @override
  void initState() {
    super.initState();
    _animatedTop = widget.topInset;
  }

  @override
  void didUpdateWidget(covariant PlayerScrollPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pageNumber != widget.pageNumber) {
      _wordRect = null;
      _word = null;
      _userScrolled = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_controller.hasClients) return;
        _controller.jumpTo(0);
        _schedule();
      });
    } else if (oldWidget.inset != widget.inset ||
        oldWidget.topInset != widget.topInset ||
        (widget.active && !oldWidget.active)) {
      _schedule();
    }
  }

  void _report(RenderBox source, int? word, Rect? rect) {
    final content = _contentKey.currentContext?.findRenderObject();
    Rect? next;
    if (rect != null &&
        content is RenderBox &&
        content.attached &&
        source.attached) {
      next = MatrixUtils.transformRect(source.getTransformTo(content), rect);
    }
    final changed =
        word != _word ||
        (next == null) != (_wordRect == null) ||
        (next != null &&
            _wordRect != null &&
            ((next.topLeft - _wordRect!.topLeft).distance > 1 ||
                (next.bottomRight - _wordRect!.bottomRight).distance > 1));
    _word = word;
    _wordRect = next;
    if (changed && word != null) {
      _userScrolled = false;
      _schedule();
    }
  }

  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _ensureVisible();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  double? _pendingTarget;

  void _ensureVisible() {
    if (!_controller.hasClients || !_controller.position.hasContentDimensions) {
      return;
    }
    final position = _controller.position;
    final current = _controller.offset;
    final reduced = MediaQuery.disableAnimationsOf(context);
    double? target;

    if (!_hasOverlay) {
      target = 0;
    } else {
      final word = _wordRect;
      if (widget.active &&
          word != null &&
          _pointers.isEmpty &&
          !_userScrolled) {
        final bottom = position.viewportDimension - widget.inset;
        final top = _animatedTop;
        if (word.bottom + top > current + bottom - 8) {
          target = word.bottom + top - bottom + 24;
        } else if (word.top + top < current + widget.topInset + 4) {
          target = word.top + top - widget.topInset - 32;
        }
      }
      final shown = target ?? current;
      if (shown > _maxScroll && (_pointers.isEmpty || !_userScrolled)) {
        target = _maxScroll;
      }
    }

    if (target == null) return;
    target = target.clamp(0.0, _maxScroll);
    if ((target - current).abs() < 1) return;
    if (reduced) {
      _controller.jumpTo(target.clamp(0.0, position.maxScrollExtent));
    } else {
      // The extra padding animates, so wait until its extent is available
      // before scrolling farther than the current maximum.
      if (target > position.maxScrollExtent + .5) {
        _pendingTarget = target;
        return;
      }
      _controller.animateTo(
        target,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return ColoredBox(
      color: widget.color,
      child: LayoutBuilder(
        builder: (context, box) => Listener(
          onPointerDown: (e) => _pointers.add(e.pointer),
          onPointerUp: (e) => _pointers.remove(e.pointer),
          onPointerCancel: (e) => _pointers.remove(e.pointer),
          child: TweenAnimationBuilder<Offset>(
            tween: _InsetsTween(
              begin: Offset(widget.topInset, widget.inset),
              end: Offset(widget.topInset, widget.inset),
            ),
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            onEnd: () {
              if (_pendingTarget != null || (_hasOverlay && widget.active)) {
                _pendingTarget = null;
                _schedule();
              }
            },
            child: SizedBox(
              key: _contentKey,
              width: box.maxWidth,
              height: box.maxHeight,
              child: PlayerScrollScope(state: this, child: widget.child),
            ),
            builder: (context, padding, child) {
              _animatedTop = padding.dx;
              final scrollable =
                  _hasOverlay || padding.dx > .1 || padding.dy > .1;
              return NotificationListener<ScrollStartNotification>(
                onNotification: (n) {
                  if (n.dragDetails != null) _userScrolled = true;
                  return false;
                },
                child: SingleChildScrollView(
                  controller: _controller,
                  primary: false,
                  physics: scrollable
                      ? const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        )
                      : const NeverScrollableScrollPhysics(),
                  child: Column(
                    children: [
                      SizedBox(height: padding.dx),
                      child!,
                      SizedBox(height: padding.dy),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _InsetsTween extends Tween<Offset> {
  _InsetsTween({super.begin, super.end});

  @override
  Offset lerp(double t) => Offset.lerp(begin!, end!, t)!;
}

class MeasureSize extends SingleChildRenderObjectWidget {
  const MeasureSize({super.key, required this.onChange, required super.child});
  final ValueChanged<Size> onChange;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasureSize(onChange);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderMeasureSize renderObject,
  ) {
    renderObject.onChange = onChange;
  }
}

class _RenderMeasureSize extends RenderProxyBox {
  _RenderMeasureSize(this.onChange);
  ValueChanged<Size> onChange;
  Size? _oldSize;

  @override
  void performLayout() {
    super.performLayout();
    if (_oldSize != size) {
      _oldSize = size;
      final measured = size;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (attached) onChange(measured);
      });
    }
  }
}
