import 'package:flutter/material.dart';

import '../strings.dart';
import '../theme.dart';
import 'reader_accent.dart';

enum FmtAction {
  title,
  subtitle,
  content,
  small,
  bold,
  italic,
  underline,
  strike,
  textColor,
  bullet,
  numbered,
  alignLeft,
  alignCenter,
  alignRight,
  alignJustify,
  indentOut,
  indentIn,
  addAudio,
  addPicture,
  addTask,
}

class EditToolbar extends StatelessWidget {
  const EditToolbar({
    super.key,
    required this.strings,
    required this.onAction,
    required this.onMarker,
    required this.markerIndex,
    required this.axis,
    required this.activeKind,
    required this.bold,
    required this.italic,
    required this.underline,
    required this.strike,
    required this.align,
    required this.list,
    this.hasSelection = false,
    this.pageLabel = '',
    this.onPrevious,
    this.onNext,
  });

  final S strings;
  final void Function(FmtAction) onAction;
  final void Function(int?) onMarker;
  final int? markerIndex;
  final Axis axis;
  final BlockKindLabel activeKind;
  final bool bold, italic, underline, strike;
  final TextAlign? align;
  final bool hasSelection;
  final String pageLabel;
  final VoidCallback? onPrevious, onNext;
  final int list; // 0 none 1 bullet 2 numbered

  static const pens = <Color>[
    Color(0xFFFFE27A),
    Color(0xFFB9E6B0),
    Color(0xFFB3D8FA),
    Color(0xFFF8C1D4),
    Color(0xFFFAC79A),
  ];

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final children = <Widget>[
      _PenRow(onMarker: onMarker, markerIndex: markerIndex),
      const SizedBox(height: 10, width: 10),
      _Group(
        children: [
          _TxtBtn(
            label: s.title,
            active: activeKind == BlockKindLabel.title,
            onTap: () => onAction(FmtAction.title),
          ),
          _TxtBtn(
            label: s.subtitle,
            active: activeKind == BlockKindLabel.subtitle,
            onTap: () => onAction(FmtAction.subtitle),
          ),
          _TxtBtn(
            label: s.content,
            active: activeKind == BlockKindLabel.content,
            onTap: () => onAction(FmtAction.content),
          ),
          _TxtBtn(
            label: s.small,
            active: activeKind == BlockKindLabel.small,
            onTap: () => onAction(FmtAction.small),
          ),
        ],
      ),
      const SizedBox(height: 10, width: 10),
      _Group(
        children: [
          _IconBtn(
            icon: Icons.format_bold_rounded,
            active: bold,
            onTap: () => onAction(FmtAction.bold),
            tip: 'Bold',
          ),
          _IconBtn(
            icon: Icons.format_italic_rounded,
            active: italic,
            onTap: () => onAction(FmtAction.italic),
            tip: 'Italic',
          ),
          _IconBtn(
            icon: Icons.format_underlined_rounded,
            active: underline,
            onTap: () => onAction(FmtAction.underline),
            tip: 'Underline',
          ),
          _IconBtn(
            icon: Icons.format_strikethrough_rounded,
            active: strike,
            onTap: () => onAction(FmtAction.strike),
            tip: 'Strikethrough',
          ),
          _IconBtn(
            icon: Icons.format_color_text_rounded,
            active: false,
            onTap: () => onAction(FmtAction.textColor),
            tip: 'Text colour',
            accentDot: const Color(0xFFF2B84B),
          ),
        ],
      ),
      const SizedBox(height: 10, width: 10),
      _Group(
        children: [
          _IconBtn(
            icon: Icons.format_list_bulleted_rounded,
            active: list == 1,
            onTap: () => onAction(FmtAction.bullet),
            tip: 'Bullets',
          ),
          _IconBtn(
            icon: Icons.format_list_numbered_rounded,
            active: list == 2,
            onTap: () => onAction(FmtAction.numbered),
            tip: 'Numbered',
          ),
          _IconBtn(
            icon: Icons.format_align_left_rounded,
            active: align == TextAlign.left,
            onTap: () => onAction(FmtAction.alignLeft),
            tip: 'Left',
          ),
          _IconBtn(
            icon: Icons.format_align_center_rounded,
            active: align == TextAlign.center,
            onTap: () => onAction(FmtAction.alignCenter),
            tip: 'Center',
          ),
          _IconBtn(
            icon: Icons.format_align_right_rounded,
            active: align == TextAlign.right,
            onTap: () => onAction(FmtAction.alignRight),
            tip: 'Right',
          ),
          _IconBtn(
            icon: Icons.format_align_justify_rounded,
            active: align == TextAlign.justify || align == null,
            onTap: () => onAction(FmtAction.alignJustify),
            tip: 'Justify',
          ),
          _IconBtn(
            icon: Icons.format_indent_decrease_rounded,
            active: false,
            onTap: () => onAction(FmtAction.indentOut),
            tip: 'Outdent',
          ),
          _IconBtn(
            icon: Icons.format_indent_increase_rounded,
            active: false,
            onTap: () => onAction(FmtAction.indentIn),
            tip: 'Indent',
          ),
        ],
      ),
      const SizedBox(height: 10, width: 10),
      _AddBtn(
        icon: Icons.mic_none_rounded,
        label: s.addAudio,
        onTap: () => onAction(FmtAction.addAudio),
      ),
      const SizedBox(height: 6, width: 6),
      _AddBtn(
        icon: Icons.add_photo_alternate_outlined,
        label: s.addPicture,
        onTap: () => onAction(FmtAction.addPicture),
      ),
      const SizedBox(height: 6, width: 6),
      _AddBtn(
        icon: Icons.check_circle_outline_rounded,
        label: s.addTask,
        onTap: () => onAction(FmtAction.addTask),
      ),
    ];

    if (axis == Axis.horizontal) {
      final format = <Widget>[
        _IconBtn(
          icon: Icons.format_bold_rounded,
          active: bold,
          onTap: () => onAction(FmtAction.bold),
          tip: 'Bold',
        ),
        _IconBtn(
          icon: Icons.format_italic_rounded,
          active: italic,
          onTap: () => onAction(FmtAction.italic),
          tip: 'Italic',
        ),
        _IconBtn(
          icon: Icons.format_underlined_rounded,
          active: underline,
          onTap: () => onAction(FmtAction.underline),
          tip: 'Underline',
        ),
        _IconBtn(
          icon: Icons.format_strikethrough_rounded,
          active: strike,
          onTap: () => onAction(FmtAction.strike),
          tip: 'Strikethrough',
        ),
        _TxtBtn(
          label: s.title,
          active: activeKind == BlockKindLabel.title,
          onTap: () => onAction(FmtAction.title),
        ),
        _TxtBtn(
          label: s.subtitle,
          active: activeKind == BlockKindLabel.subtitle,
          onTap: () => onAction(FmtAction.subtitle),
        ),
        _TxtBtn(
          label: s.content,
          active: activeKind == BlockKindLabel.content,
          onTap: () => onAction(FmtAction.content),
        ),
        _TxtBtn(
          label: s.small,
          active: activeKind == BlockKindLabel.small,
          onTap: () => onAction(FmtAction.small),
        ),
        ...(children[6] as _Group).children,
        _IconBtn(
          icon: Icons.format_color_text_rounded,
          active: false,
          onTap: () => onAction(FmtAction.textColor),
          tip: 'Text colour',
          accentDot: const Color(0xFFF2B84B),
        ),
      ];
      final additions = children.whereType<_AddBtn>().toList();

      Widget row(Widget content, {double height = 44}) => SizedBox(
        height: height,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          primary: false,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: content,
        ),
      );

      return Directionality(
        textDirection: TextDirection.ltr,
        child: Container(
          decoration: const BoxDecoration(
            color: Color(0xFF1B1B1D),
            borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
            border: Border(top: BorderSide(color: Color(0xFF3A3A40))),
          ),
          padding: const EdgeInsets.only(top: 2, bottom: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 32,
                child: Directionality(
                  textDirection: s.ar ? TextDirection.rtl : TextDirection.ltr,
                  child: Row(
                    children: [
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          hasSelection
                              ? (s.ar
                                    ? 'اسحب لتحديد النص أو اضغط كلمة أخرى لتوسيع التحديد'
                                    : 'Drag to select, or tap another word to extend')
                              : (s.ar
                                    ? 'اضغط على كلمة أو اسحب لتحديد النص'
                                    : 'Tap a word or drag to select text'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFFD0D0D5),
                            fontFamily: T.uiFont,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: s.ar ? 'الصفحة السابقة' : 'Previous page',
                        onPressed: onPrevious,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 38,
                          height: 32,
                        ),
                        icon: Icon(
                          s.ar
                              ? Icons.chevron_right_rounded
                              : Icons.chevron_left_rounded,
                          color: const Color(0xFFE4E4E8),
                          size: 22,
                        ),
                      ),
                      Text(
                        pageLabel,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: Color(0xFFD0D0D5),
                          fontSize: 11.5,
                        ),
                      ),
                      IconButton(
                        tooltip: s.ar ? 'الصفحة التالية' : 'Next page',
                        onPressed: onNext,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 38,
                          height: 32,
                        ),
                        icon: Icon(
                          s.ar
                              ? Icons.chevron_left_rounded
                              : Icons.chevron_right_rounded,
                          color: const Color(0xFFE4E4E8),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                  ),
                ),
              ),
              row(
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _PenRow(onMarker: onMarker, markerIndex: markerIndex),
                    Container(
                      width: 1,
                      height: 26,
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      color: const Color(0xFF44444A),
                    ),
                    for (final add in additions)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: add,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              row(
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final item in format)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: item,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final panel = Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1B1B1D),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFF2C2C30)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.all(10),
      child: axis == Axis.vertical
          ? SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            )
          : Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: children.sublist(0, 7),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (final c in children.sublist(7).whereType<_AddBtn>())
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: c,
                        ),
                      ),
                  ],
                ),
              ],
            ),
    );
    return Directionality(textDirection: TextDirection.ltr, child: panel);
  }
}

enum BlockKindLabel { title, subtitle, content, small, other }

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: children,
    );
  }
}

class _PenRow extends StatelessWidget {
  const _PenRow({required this.onMarker, required this.markerIndex});
  final void Function(int?) onMarker;
  final int? markerIndex;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < EditToolbar.pens.length; i++)
          GestureDetector(
            onTap: () => onMarker(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 40,
              height: 44,
              decoration: BoxDecoration(
                color: markerIndex == i
                    ? const Color(0xFF3A3A3F)
                    : const Color(0xFF26262A),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: markerIndex == i
                      ? EditToolbar.pens[i]
                      : Colors.transparent,
                  width: 1.5,
                ),
              ),
              child: CustomPaint(painter: _PenPainter(EditToolbar.pens[i])),
            ),
          ),
        GestureDetector(
          onTap: () => onMarker(null),
          child: Container(
            width: 40,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFF26262A),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.format_color_reset_rounded,
              color: Color(0xFFBDBDC2),
              size: 20,
            ),
          ),
        ),
      ],
    );
  }
}

class _PenPainter extends CustomPainter {
  _PenPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    // marker body
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx - 6, 14, 12, 24),
      const Radius.circular(3),
    );
    canvas.drawRRect(body, Paint()..color = const Color(0xFFE9E9EC));
    canvas.drawRect(Rect.fromLTWH(cx - 6, 26, 12, 5), Paint()..color = color);
    // tip
    final tip = Path()
      ..moveTo(cx - 5, 14)
      ..lineTo(cx + 5, 14)
      ..lineTo(cx + 2, 6)
      ..lineTo(cx - 2, 6)
      ..close();
    canvas.drawPath(tip, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _PenPainter old) => old.color != color;
}

class _TxtBtn extends StatelessWidget {
  const _TxtBtn({
    required this.label,
    required this.active,
    required this.onTap,
  });
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = ReaderAccent.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        constraints: const BoxConstraints(minWidth: 62, minHeight: 42),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: active ? accent : const Color(0xFF2A2A2E),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          widthFactor: 1,
          child: Text(
            label,
            style: TextStyle(
              fontFamily: T.uiFont,
              color: active ? ReaderAccent.on(accent) : const Color(0xFFE4E4E8),
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
        ),
      ),
    );
  }
}

class _IconBtn extends StatelessWidget {
  const _IconBtn({
    required this.icon,
    required this.active,
    required this.onTap,
    required this.tip,
    this.accentDot,
  });
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  final String tip;
  final Color? accentDot;

  @override
  Widget build(BuildContext context) {
    final accent = ReaderAccent.of(context);
    return Tooltip(
      message: tip,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 44,
          height: 42,
          decoration: BoxDecoration(
            color: active ? accent : const Color(0xFF2A2A2E),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                icon,
                color: active
                    ? ReaderAccent.on(accent)
                    : const Color(0xFFE4E4E8),
                size: 22,
              ),
              if (accentDot != null)
                Positioned(
                  bottom: 6,
                  child: Container(
                    width: 16,
                    height: 3,
                    decoration: BoxDecoration(
                      color: active ? ReaderAccent.on(accent) : accent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddBtn extends StatelessWidget {
  const _AddBtn({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 42),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF2A2A2E),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: const Color(0xFFE4E4E8), size: 18),
            const SizedBox(width: 6),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    fontFamily: T.uiFont,
                    color: Color(0xFFE4E4E8),
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
