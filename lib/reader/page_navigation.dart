import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'reader_accent.dart';

class NavPage {
  const NavPage({required this.chapter, required this.preview, this.image});
  final String chapter;
  final String preview;
  final String? image;
}

String navPageLabel(bool ar, int page, int total) =>
    ar ? 'صفحة ${page} من ${total}' : 'Page ${page} of ${total}';

class PageScrubber extends StatefulWidget {
  const PageScrubber({
    super.key,
    required this.index,
    required this.pages,
    required this.chapters,
    required this.palette,
    required this.ar,
    required this.onJump,
    required this.onGoTo,
    required this.onPreview,
  });

  final int index;
  final List<NavPage> pages;
  final List<int> chapters;
  final ReadPalette palette;
  final bool ar;
  final ValueChanged<int> onJump;
  final VoidCallback onGoTo;
  final ValueChanged<int?> onPreview;

  @override
  State<PageScrubber> createState() => _PageScrubberState();
}

class _PageScrubberState extends State<PageScrubber> {
  int? _drag;
  int? _pointer;

  int get _count => widget.pages.length;
  double _fraction(int i) => _count <= 1 ? 0 : i / (_count - 1);

  void _update(double x, double width) {
    if (width <= 0) return;
    final f = ((x - 12) / width).clamp(0.0, 1.0);
    final next = (f * (_count - 1)).round();
    if (_drag != next) {
      setState(() => _drag = next);
      widget.onPreview(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    if (_count == 0) return const SizedBox.shrink();
    final current = (_drag ?? widget.index).clamp(0, _count - 1);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
          child: Material(
            color: p.chrome,
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 46,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    const SizedBox(width: 4),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final width = (box.maxWidth - 24).clamp(
                            1.0,
                            double.infinity,
                          );
                          return Semantics(
                            slider: true,
                            label: widget.ar
                                ? 'التنقل بين الصفحات'
                                : 'Page navigation',
                            value: navPageLabel(widget.ar, current + 1, _count),
                            increasedValue: navPageLabel(
                              widget.ar,
                              (current + 2).clamp(1, _count),
                              _count,
                            ),
                            decreasedValue: navPageLabel(
                              widget.ar,
                              current.clamp(1, _count),
                              _count,
                            ),
                            onIncrease: () {
                              if (widget.index < _count - 1)
                                widget.onJump(widget.index + 1);
                            },
                            onDecrease: () {
                              if (widget.index > 0)
                                widget.onJump(widget.index - 1);
                            },
                            child: Listener(
                              key: const ValueKey('reader-page-scrubber'),
                              behavior: HitTestBehavior.opaque,
                              onPointerDown: (e) {
                                if (_pointer != null) return;
                                _pointer = e.pointer;
                                _update(e.localPosition.dx, width);
                              },
                              onPointerMove: (e) {
                                if (e.pointer == _pointer)
                                  _update(e.localPosition.dx, width);
                              },
                              onPointerUp: (e) {
                                if (e.pointer != _pointer) return;
                                _update(e.localPosition.dx, width);
                                final target = _drag;
                                _pointer = null;
                                setState(() => _drag = null);
                                widget.onPreview(null);
                                if (target != null) widget.onJump(target);
                              },
                              onPointerCancel: (e) {
                                if (e.pointer != _pointer) return;
                                widget.onPreview(null);
                                setState(() {
                                  _pointer = null;
                                  _drag = null;
                                });
                              },
                              child: SizedBox(
                                height: 46,
                                child: CustomPaint(
                                  size: Size(box.maxWidth, 46),
                                  painter: _TrackPainter(
                                    fraction: _fraction(current),
                                    ticks: [
                                      for (final c in widget.chapters)
                                        _fraction(c),
                                    ],
                                    palette: p,
                                    accent: ReaderAccent.of(context),
                                    dragging: _drag != null,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    InkWell(
                      onTap: widget.onGoTo,
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        child: Text(
                          '${current + 1} / ${_count}',
                          style: TextStyle(
                            color: p.chromeText,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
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

class _TrackPainter extends CustomPainter {
  _TrackPainter({
    required this.accent,
    required this.fraction,
    required this.ticks,
    required this.palette,
    required this.dragging,
  });
  final double fraction;
  final List<double> ticks;
  final Color accent;
  final ReadPalette palette;
  final bool dragging;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final w = size.width - 24;
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3
      ..color = palette.rule;
    canvas.drawLine(Offset(12, y), Offset(12 + w, y), paint);
    paint.color = accent;
    canvas.drawLine(Offset(12, y), Offset(12 + w * fraction, y), paint);
    paint
      ..color = accent
      ..strokeWidth = 2;
    for (final t in ticks) {
      final x = 12 + w * t;
      canvas.drawLine(Offset(x, y - 7), Offset(x, y + 7), paint);
    }
    final center = Offset(12 + w * fraction, y);
    if (dragging)
      canvas.drawCircle(
        center,
        13,
        Paint()..color = accent.withValues(alpha: .18),
      );
    canvas.drawCircle(center, dragging ? 8 : 6, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(covariant _TrackPainter old) => true;
}

class PagePreviewBubble extends StatelessWidget {
  const PagePreviewBubble({
    super.key,
    required this.index,
    required this.pages,
    required this.palette,
    required this.ar,
  });
  final int index;
  final List<NavPage> pages;
  final ReadPalette palette;
  final bool ar;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final info = pages[index.clamp(0, pages.length - 1)];
    return Directionality(
      textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
      child: Material(
        color: p.chrome,
        elevation: 8,
        shadowColor: Colors.black45,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 270,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.rule),
          ),
          child: Row(
            children: [
              Container(
                width: 66,
                height: 72,
                decoration: BoxDecoration(
                  color: p.page,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: p.rule),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (info.image != null)
                      SizedBox(
                        height: 36,
                        child: Image.asset(info.image!, fit: BoxFit.cover),
                      ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: Text(
                          info.preview,
                          textDirection: TextDirection.ltr,
                          overflow: TextOverflow.clip,
                          style: TextStyle(
                            fontFamily: T.bookFont,
                            fontSize: info.image == null ? 7 : 6,
                            height: 1.25,
                            color: p.text,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      navPageLabel(ar, index + 1, pages.length),
                      style: TextStyle(
                        color: p.chromeText,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      info.chapter,
                      textDirection: TextDirection.ltr,
                      textAlign: ar ? TextAlign.right : TextAlign.left,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.chromeText,
                        fontFamily: T.latinUi,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      info.preview,
                      textDirection: TextDirection.ltr,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.muted,
                        fontFamily: T.bookFont,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class GoToPageDialog extends StatefulWidget {
  const GoToPageDialog({
    super.key,
    required this.current,
    required this.total,
    required this.palette,
    required this.ar,
  });
  final int current;
  final int total;
  final ReadPalette palette;
  final bool ar;

  @override
  State<GoToPageDialog> createState() => _GoToPageDialogState();
}

class _GoToPageDialogState extends State<GoToPageDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: '${widget.current + 1}',
  );
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _controller.text.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final normalized = _controller.text.trim().split('').map((c) {
      final code = c.codeUnitAt(0);
      if (code >= 0x0660 && code <= 0x0669) return '${code - 0x0660}';
      if (code >= 0x06F0 && code <= 0x06F9) return '${code - 0x06F0}';
      return c;
    }).join();
    final n = int.tryParse(normalized);
    if (n == null || n < 1 || n > widget.total) {
      setState(() {
        _error = widget.ar
            ? 'أدخل رقم صفحة من 1 إلى ${widget.total}'
            : 'Enter a page number from 1 to ${widget.total}';
      });
      return;
    }
    Navigator.of(context).pop(n - 1);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ar = widget.ar;
    final accent = ReaderAccent.of(context);
    return Directionality(
      textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
      child: Theme(
        data: ThemeData(
          useMaterial3: true,
          brightness: p.isDark ? Brightness.dark : Brightness.light,
          colorScheme: ColorScheme.fromSeed(
            seedColor: accent,
            brightness: p.isDark ? Brightness.dark : Brightness.light,
          ).copyWith(primary: accent, onPrimary: ReaderAccent.on(accent)),
          textSelectionTheme: TextSelectionThemeData(
            cursorColor: accent,
            selectionColor: accent.withValues(alpha: .4),
            selectionHandleColor: accent,
          ),
          fontFamily: T.uiFont,
        ),
        child: AlertDialog(
          backgroundColor: p.chrome,
          title: Text(
            ar ? 'انتقل إلى صفحة' : 'Go to page',
            style: TextStyle(color: p.chromeText, fontSize: 19),
          ),
          content: SizedBox(
            width: 300,
            child: TextField(
              key: const ValueKey('go-to-page-input'),
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.go,
              textDirection: TextDirection.ltr,
              inputFormatters: [LengthLimitingTextInputFormatter(6)],
              style: TextStyle(color: p.chromeText, fontSize: 18),
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                labelText: ar
                    ? 'رقم الصفحة (1–${widget.total})'
                    : 'Page number (1–${widget.total})',
                errorText: _error,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(ar ? 'إلغاء' : 'Cancel'),
            ),
            FilledButton(onPressed: _submit, child: Text(ar ? 'انتقل' : 'Go')),
          ],
        ),
      ),
    );
  }
}
