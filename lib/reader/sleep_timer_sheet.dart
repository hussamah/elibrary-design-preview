import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'reader_accent.dart';

String sleepTimeLabel(double seconds) {
  final total = seconds.ceil().clamp(0, 999999);
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h > 0)
    return h.toString() + ':' + m.toString().padLeft(2, '0') + ':' + ss;
  return [m.toString().padLeft(2, '0'), ss].join(':');
}

// Positive values are minutes; 0 turns the timer off; -1 stops at chapter end.
class SleepTimerSheet extends StatefulWidget {
  const SleepTimerSheet({
    super.key,
    required this.palette,
    required this.ar,
    required this.active,
    required this.endOfChapter,
    this.selectedMinutes,
  });

  final ReadPalette palette;
  final bool ar;
  final bool active;
  final bool endOfChapter;
  final int? selectedMinutes;

  @override
  State<SleepTimerSheet> createState() => _SleepTimerSheetState();
}

class _SleepTimerSheetState extends State<SleepTimerSheet> {
  bool _custom = false;
  final _controller = TextEditingController(text: '20');
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int? _parse() {
    var text = _controller.text.trim();
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    for (var i = 0; i < 10; i++) {
      text = text
          .replaceAll(arabic[i], i.toString())
          .replaceAll(persian[i], i.toString());
    }
    final value = int.tryParse(text);
    if (value == null || value < 1 || value > 1440) return null;
    return value;
  }

  void _submit() {
    final value = _parse();
    if (value == null) {
      setState(() {
        _error = widget.ar
            ? 'أدخل عدد دقائق بين 1 و1440'
            : 'Enter minutes between 1 and 1440';
      });
      return;
    }
    Navigator.of(context).pop(value);
  }

  void _adjust(int delta) {
    final value = ((_parse() ?? 20) + delta).clamp(1, 1440);
    setState(() {
      _controller.text = value.toString();
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ar = widget.ar;
    final accent = ReaderAccent.of(context);
    final options = <(int, String)>[
      (15, ar ? '15 د' : '15 min'),
      (30, ar ? '30 د' : '30 min'),
      (45, ar ? '45 د' : '45 min'),
      (60, ar ? 'ساعة' : '1 hour'),
      (75, ar ? 'ساعة وربع' : '1 hr 15 min'),
      (90, ar ? 'ساعة ونص' : '1 hr 30 min'),
      (120, ar ? 'ساعتين' : '2 hours'),
      (-1, ar ? 'نهاية الفصل' : 'End of chapter'),
    ];

    Widget chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: accent,
      checkmarkColor: ReaderAccent.on(accent),
      labelStyle: TextStyle(
        color: selected ? ReaderAccent.on(accent) : p.chromeText,
        fontWeight: FontWeight.w600,
      ),
      backgroundColor: p.page,
      side: BorderSide(color: selected ? accent : p.rule),
    );

    return Directionality(
      textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Container(
            margin: const EdgeInsets.all(10),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            decoration: BoxDecoration(
              color: p.chrome,
              borderRadius: BorderRadius.circular(26),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.bedtime_rounded,
                          size: 18,
                          color: ReaderAccent.on(accent),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        ar ? 'مؤقت النوم' : 'Sleep timer',
                        style: TextStyle(
                          color: p.chromeText,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    ar
                        ? 'المؤقت يحسب الوقت الفعلي حتى أثناء إيقاف الصوت مؤقتاً'
                        : 'The timer uses elapsed clock time, even while audio is paused',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final option in options)
                        chip(
                          option.$2,
                          widget.active &&
                              ((option.$1 == -1 && widget.endOfChapter) ||
                                  (option.$1 > 0 &&
                                      widget.selectedMinutes == option.$1)),
                          () => Navigator.of(context).pop(option.$1),
                        ),
                      chip(
                        ar ? 'مخصص' : 'Custom',
                        _custom,
                        () => setState(() => _custom = !_custom),
                      ),
                    ],
                  ),
                  if (_custom) ...[
                    const SizedBox(height: 14),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            tooltip: ar
                                ? 'إنقاص دقيقة'
                                : 'Decrease by one minute',
                            onPressed: () => _adjust(-1),
                            icon: Icon(
                              Icons.remove_circle_outline,
                              color: p.chromeText,
                            ),
                          ),
                          SizedBox(
                            width: 120,
                            child: TextField(
                              key: const ValueKey('sleep-custom-minutes'),
                              controller: _controller,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(4),
                              ],
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: p.chromeText,
                                fontSize: 18,
                              ),
                              cursorColor: accent,
                              onChanged: (_) => setState(() => _error = null),
                              onSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: ar ? 'الدقائق' : 'Minutes',
                                labelStyle: TextStyle(color: p.muted),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: p.rule),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                    color: accent,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: ar
                                ? 'زيادة دقيقة'
                                : 'Increase by one minute',
                            onPressed: () => _adjust(1),
                            icon: Icon(
                              Icons.add_circle_outline,
                              color: p.chromeText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SliderTheme(
                      data: SliderThemeData(
                        activeTrackColor: accent,
                        thumbColor: accent,
                        inactiveTrackColor: p.rule,
                        overlayColor: accent.withValues(alpha: .18),
                      ),
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Slider(
                          min: 1,
                          max: 180,
                          value: (_parse() ?? 20).clamp(1, 180).toDouble(),
                          onChanged: (v) => setState(() {
                            _controller.text = v.round().toString();
                            _error = null;
                          }),
                        ),
                      ),
                    ),
                    if (_error != null)
                      Text(_error!, style: TextStyle(color: p.chromeText)),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: ReaderAccent.on(accent),
                      ),
                      onPressed: _submit,
                      child: Text(ar ? 'بدء المؤقت' : 'Start timer'),
                    ),
                  ],
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: widget.active
                        ? () => Navigator.of(context).pop(0)
                        : null,
                    style: TextButton.styleFrom(
                      foregroundColor: p.chromeText,
                      disabledForegroundColor: p.muted.withValues(alpha: .6),
                    ),
                    icon: const Icon(Icons.timer_off_outlined, size: 20),
                    label: Text(ar ? 'إيقاف المؤقت' : 'Turn off timer'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
