import 'package:flutter/material.dart';

class LibraryFilters extends StatefulWidget {
  const LibraryFilters({
    super.key,
    required this.labels,
    required this.counts,
    required this.selected,
    required this.onSelected,
  });

  final List<String> labels;
  final List<int> counts;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  State<LibraryFilters> createState() => _LibraryFiltersState();
}

class _LibraryFiltersState extends State<LibraryFilters> {
  final _stack = GlobalKey();
  final List<GlobalKey> _tabs = List.generate(4, (_) => GlobalKey());
  final _scroll = ScrollController();
  Rect? _indicator;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _measure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final stack = _stack.currentContext?.findRenderObject();
      final tab = _tabs[widget.selected].currentContext?.findRenderObject();
      if (stack is! RenderBox || tab is! RenderBox || !tab.hasSize) return;
      final offset = tab.localToGlobal(Offset.zero, ancestor: stack);
      final rect = Rect.fromLTWH(offset.dx, 30, tab.size.width, 2);
      if (_indicator != rect) setState(() => _indicator = rect);
    });
  }

  void _select(int i) {
    widget.onSelected(i);
    final tab = _tabs[i].currentContext?.findRenderObject();
    if (tab == null || !_scroll.hasClients) return;
    // Scroll only the horizontal tab strip, never the library itself.
    final stack = _stack.currentContext?.findRenderObject();
    if (stack is RenderBox && tab is RenderBox) {
      final x = tab.localToGlobal(Offset.zero, ancestor: stack).dx;
      final rtl = Directionality.of(context) == TextDirection.rtl;
      final logical = rtl ? stack.size.width - x - tab.size.width : x;
      final viewport = _scroll.position.viewportDimension;
      var target = _scroll.offset;
      if (logical - 12 < target) target = logical - 12;
      if (logical + tab.size.width + 12 > target + viewport) {
        target = logical + tab.size.width + 12 - viewport;
      }
      target = target.clamp(0.0, _scroll.position.maxScrollExtent);
      if (target != _scroll.offset) {
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    _measure();
    final reduced = MediaQuery.disableAnimationsOf(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return SizedBox(
      height: 36,
      child: NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          _measure();
          return false;
        },
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) {
            final fade = bounds.width > 0
                ? (14 / bounds.width).clamp(0.0, .1)
                : 0.0;
            return LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: const [
                Colors.transparent,
                Colors.black,
                Colors.black,
                Colors.transparent,
              ],
              stops: [0, fade, 1 - fade, 1],
            ).createShader(bounds);
          },
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.hardEdge,
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: SizeChangedLayoutNotifier(
                child: Stack(
                  key: _stack,
                  clipBehavior: Clip.none,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < widget.labels.length; i++)
                          Padding(
                            padding: EdgeInsetsDirectional.only(
                              end: i == widget.labels.length - 1 ? 0 : 22,
                            ),
                            child: Semantics(
                              button: true,
                              selected: widget.selected == i,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _select(i),
                                child: SizedBox(
                                  height: 36,
                                  child: Center(
                                    widthFactor: 1,
                                    child: Padding(
                                      padding: const EdgeInsets.only(bottom: 5),
                                      child: Row(
                                        key: _tabs[i],
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          AnimatedDefaultTextStyle(
                                            duration: reduced
                                                ? Duration.zero
                                                : const Duration(
                                                    milliseconds: 260,
                                                  ),
                                            style: TextStyle(
                                              fontFamily: 'Cairo',
                                              fontSize: 13.5,
                                              height: 1.35,
                                              fontWeight: widget.selected == i
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: widget.selected == i
                                                  ? const Color(0xFFF0CD91)
                                                  : const Color(0xFFA7B1BF),
                                            ),
                                            child: Text(
                                              widget.labels[i],
                                              maxLines: 1,
                                              softWrap: false,
                                            ),
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            widget.counts[i].toString(),
                                            textDirection: TextDirection.ltr,
                                            style: const TextStyle(
                                              fontFamily: 'Manrope',
                                              fontSize: 9,
                                              height: 1.1,
                                              fontWeight: FontWeight.w500,
                                              color: Color(0xFF8793A3),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (_indicator != null)
                      AnimatedPositioned(
                        duration: reduced
                            ? Duration.zero
                            : const Duration(milliseconds: 320),
                        curve: Curves.easeInOutCubic,
                        left: _indicator!.left,
                        bottom: 1,
                        width: _indicator!.width,
                        height: 2,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(2),
                            gradient: LinearGradient(
                              begin: rtl
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              end: rtl
                                  ? Alignment.centerLeft
                                  : Alignment.centerRight,
                              colors: const [
                                Color(0xFFD9A95E),
                                Color(0xFFFFE0A6),
                                Color(0xFFD9A95E),
                              ],
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x99E8B968),
                                blurRadius: 9,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
