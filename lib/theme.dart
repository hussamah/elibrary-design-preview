import 'package:flutter/material.dart';

/// Design tokens for the preview.
class T {
  // Library (dark navy + wood)
  static const navy = Color(0xFF0B1420);
  static const navyDeep = Color(0xFF070D16);
  static const navyCard = Color(0xFF14202F);
  static const navyChip = Color(0xFF172433);
  static const navyLine = Color(0xFF223245);
  static const sky = Color(0xFF6FB7F0);
  static const skyDeep = Color(0xFF3E8FD0);
  static const textOnNavy = Color(0xFFF2F5F8);
  static const mutedOnNavy = Color(0xFF8C9AAB);

  static const woodTop = Color(0xFF8A5A36);
  static const woodMid = Color(0xFF6B4226);
  static const woodDark = Color(0xFF3E2414);
  static const woodEdge = Color(0xFF2A170C);

  // Accent used for primary actions
  static const amber = Color(0xFFF2B84B);

  static const uiFont = 'Cairo';
  static const bookFont = 'Literata';
  static const latinUi = 'Manrope';

  static const r12 = 12.0;
  static const r16 = 16.0;
  static const r20 = 20.0;
  static const r28 = 28.0;
}

enum ReadTheme { white, sepia, black }

class ReadPalette {
  const ReadPalette({
    required this.bg,
    required this.page,
    required this.surround,
    required this.text,
    required this.muted,
    required this.rule,
    required this.chrome,
    required this.chromeText,
    required this.backPage,
    required this.isDark,
  });

  final Color bg;
  final Color page;
  final Color surround;
  final Color text;
  final Color muted;
  final Color rule;
  final Color chrome;
  final Color chromeText;
  final Color backPage;
  final bool isDark;

  static const white = ReadPalette(
    bg: Color(0xFFF4F2EE),
    page: Color(0xFFFDFCFA),
    surround: Color(0xFFE9E6E0),
    text: Color(0xFF1E1C19),
    muted: Color(0xFF7A756C),
    rule: Color(0xFFE3DFD7),
    chrome: Color(0xFFFFFFFF),
    chromeText: Color(0xFF1E1C19),
    backPage: Color(0xFFF3F0EA),
    isDark: false,
  );

  static const sepia = ReadPalette(
    bg: Color(0xFFEADCC0),
    page: Color(0xFFF4E8D0),
    surround: Color(0xFFE2D1B1),
    text: Color(0xFF3B2C1E),
    muted: Color(0xFF8A7256),
    rule: Color(0xFFDCC9A6),
    chrome: Color(0xFFF8EEDA),
    chromeText: Color(0xFF3B2C1E),
    backPage: Color(0xFFEADCBE),
    isDark: false,
  );

  static const black = ReadPalette(
    bg: Color(0xFF0A0C0F),
    page: Color(0xFF121519),
    surround: Color(0xFF07090B),
    text: Color(0xFFD9D4CB),
    muted: Color(0xFF8B8780),
    rule: Color(0xFF24282E),
    chrome: Color(0xFF1A1E23),
    chromeText: Color(0xFFE6E1D8),
    backPage: Color(0xFF191C21),
    isDark: true,
  );

  static ReadPalette of(ReadTheme t) => switch (t) {
        ReadTheme.white => white,
        ReadTheme.sepia => sepia,
        ReadTheme.black => black,
      };
}

/// Highlight colours the reader can pick.
class HighlightColor {
  const HighlightColor(this.nameAr, this.nameEn, this.color);
  final String nameAr;
  final String nameEn;
  final Color color;
}

const highlightColors = <HighlightColor>[
  HighlightColor('بيج', 'Beige', Color(0xFFECCB7C)),
  HighlightColor('أصفر', 'Yellow', Color(0xFFFFE27A)),
  HighlightColor('أخضر', 'Green', Color(0xFFB9E6B0)),
  HighlightColor('أزرق', 'Blue', Color(0xFFB3D8FA)),
  HighlightColor('وردي', 'Pink', Color(0xFFF8C1D4)),
  HighlightColor('برتقالي', 'Orange', Color(0xFFFAC79A)),
];

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: T.uiFont,
    scaffoldBackgroundColor: T.navy,
    colorScheme: ColorScheme.fromSeed(
      seedColor: T.sky,
      brightness: Brightness.dark,
      surface: T.navy,
    ),
  );
  return base.copyWith(
    splashFactory: InkSparkle.splashFactory,
    textTheme: base.textTheme.apply(fontFamily: T.uiFont),
  );
}
