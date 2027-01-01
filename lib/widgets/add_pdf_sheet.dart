import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';

class AddPdfSheet extends StatefulWidget {
  const AddPdfSheet({super.key});

  @override
  State<AddPdfSheet> createState() => _AddPdfSheetState();
}

class _AddPdfSheetState extends State<AddPdfSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress;
  int _stage = 0; // initial, mock picker, importing
  bool _manualScanned = false;
  bool _detectedScanned = false;
  String _title = '';
  String _author = '';
  bool _finished = false;

  bool get _scanned => _manualScanned || _detectedScanned;

  @override
  void initState() {
    super.initState();
    _progress =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 3200),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed) _finish();
        });
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _pick(bool scanned) {
    setState(() {
      _stage = 2;
      _detectedScanned = scanned;
      _title = scanned ? 'The Secret Garden' : 'Treasure Island';
      _author = scanned ? 'Frances Hodgson Burnett' : 'Robert Louis Stevenson';
    });
    _progress.forward(from: 0);
  }

  void _finish() {
    if (_finished || !mounted) return;
    _finished = true;
    final state = AppScope.of(context);
    final book = Book(
      id: 'import-${DateTime.now().microsecondsSinceEpoch}',
      title: _title,
      author: _author,
      status: BookStatus.next,
      cover: coverChoices[(state.books.length * 3 + 2) % coverChoices.length],
    );
    state.books.insert(0, book);
    state.refresh();
    Navigator.of(context).pop(book);
  }

  @override
  Widget build(BuildContext context) {
    final ar = AppScope.of(context).isAr;
    return Directionality(
      textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
      child: Container(
        margin: const EdgeInsets.all(10),
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          20 + MediaQuery.paddingOf(context).bottom,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFF111C2A),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: T.navyLine),
        ),
        child: SingleChildScrollView(
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: T.navyLine,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  _stage == 1
                      ? (ar ? 'اختار ملف PDF' : 'Choose a PDF file')
                      : (ar ? 'إضافة كتاب' : 'Add a book'),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: T.textOnNavy,
                  ),
                ),
                const SizedBox(height: 16),
                if (_stage == 0) ...[
                  FilledButton.icon(
                    key: const ValueKey('add-pdf'),
                    onPressed: () => setState(() => _stage = 1),
                    style: FilledButton.styleFrom(
                      backgroundColor: T.sky,
                      foregroundColor: const Color(0xFF062033),
                      minimumSize: const Size.fromHeight(54),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(Icons.picture_as_pdf_rounded),
                    label: Text(
                      ar ? 'إضافة ملف PDF' : 'Add PDF file',
                      style: const TextStyle(
                        fontFamily: T.uiFont,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    ar ? 'نصي أو مصوّر، التطبيق يعرف نوعه وحده' : 'Text or scanned, the app detects the type automatically',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: T.mutedOnNavy, fontSize: 13),
                  ),
                ],
                if (_stage == 1) ...[
                  Text(
                    ar
                        ? 'ملفات تجريبية لمعاينة الاستيراد'
                        : 'Sample files for the import preview',
                    style: const TextStyle(color: T.mutedOnNavy, fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                  _file(
                    'treasure_island.pdf',
                    ar ? 'ملف PDF تجريبي' : 'Sample PDF file',
                    () => _pick(false),
                  ),
                  const SizedBox(height: 8),
                  _file(
                    'the_secret_garden_scan.pdf',
                    ar ? 'ملف PDF تجريبي' : 'Sample PDF file',
                    () => _pick(true),
                  ),
                ],
                if (_stage == 2)
                  AnimatedBuilder(
                    animation: _progress,
                    builder: (context, _) {
                      final v = _progress.value;
                      final detecting = v < .18 && !_manualScanned;
                      final processed = detecting
                          ? 0.0
                          : ((v - .18) / .82).clamp(0.0, 1.0);
                      final page = (3 + processed * 117).floor().clamp(3, 120);
                      final label = detecting
                          ? (ar ? 'جاري فحص ملف PDF…' : 'Checking PDF…')
                          : _scanned
                          ? (ar
                                ? 'PDF مصوّر، جاري استخراج النص من الصفحات (OCR) ${page}/120'
                                : 'Scanned PDF, extracting text from pages (OCR) ${page}/120')
                          : (ar
                                ? 'PDF نصي ✓ جاري الاستيراد'
                                : 'Text PDF ✓ Importing');
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.picture_as_pdf_rounded,
                                color: T.sky,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _title,
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(
                                    color: T.textOnNavy,
                                    fontFamily: T.bookFont,
                                    fontSize: 17,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          Text(
                            label,
                            style: const TextStyle(
                              color: T.textOnNavy,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: v,
                              minHeight: 7,
                              backgroundColor: T.navyLine,
                              color: T.sky,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${(v * 100).round()}%',
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                              color: T.mutedOnNavy,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                if (_stage != 1) ...[
                  const SizedBox(height: 10),
                  Material(
                    color: Colors.transparent,
                    child: SwitchListTile(
                      key: const ValueKey('pdf-scanned-override'),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        ar ? 'هذا الملف مصوّر' : 'This file is scanned',
                        style: const TextStyle(
                          color: T.mutedOnNavy,
                          fontSize: 13,
                        ),
                      ),
                      value: _manualScanned,
                      onChanged: (value) {
                        setState(() => _manualScanned = value);
                        if (_stage == 2 && !_finished)
                          _progress.forward(from: 0);
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _file(String name, String subtitle, VoidCallback onTap) {
    return Material(
      color: T.navyChip,
      borderRadius: BorderRadius.circular(16),
      child: ListTile(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: T.navyLine),
        ),
        leading: const Icon(Icons.picture_as_pdf_rounded, color: T.sky),
        title: Text(
          name,
          textDirection: TextDirection.ltr,
          style: const TextStyle(color: T.textOnNavy, fontSize: 14),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: T.mutedOnNavy, fontSize: 12),
        ),
        onTap: onTap,
      ),
    );
  }
}
