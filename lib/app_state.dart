import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets/library_session_native.dart'
    if (dart.library.js_interop) 'widgets/library_session_web.dart';
import 'reader/reader_accent.dart';

enum BookStatus { reading, next, finished }

/// A cover design: either a generated gradient cover (style index) or a custom pick.
class CoverDesign {
  const CoverDesign(this.style, this.c1, this.c2, this.ink, {this.pattern = 0});
  final int style;
  final Color c1;
  final Color c2;
  final Color ink;
  final int pattern;
}

class Book {
  Book({
    required this.id,
    required this.title,
    required this.author,
    required this.status,
    required this.cover,
    this.progress = 0,
    this.hasAudio = false,
  }) {
    _originalCover = cover;
  }

  final String id;
  final String title;
  final String author;
  BookStatus status;
  CoverDesign cover;
  late final CoverDesign _originalCover;
  CoverDesign get originalCover => _originalCover;
  Uint8List? coverImage;
  double progress;
  final bool hasAudio;
}

const coverChoices = <CoverDesign>[
  CoverDesign(
    0,
    Color(0xFF1F3A5F),
    Color(0xFF0E1E33),
    Color(0xFFF3E3B8),
    pattern: 1,
  ),
  CoverDesign(
    1,
    Color(0xFFF2E8D5),
    Color(0xFFE3D2B4),
    Color(0xFF2B2B2B),
    pattern: 2,
  ),
  CoverDesign(
    2,
    Color(0xFFE8743B),
    Color(0xFFB8431F),
    Color(0xFFFFF4E0),
    pattern: 0,
  ),
  CoverDesign(
    3,
    Color(0xFFD9CBA3),
    Color(0xFFB7A578),
    Color(0xFF1F2A24),
    pattern: 3,
  ),
  CoverDesign(
    4,
    Color(0xFF1C1C1E),
    Color(0xFF34302A),
    Color(0xFFE6C36A),
    pattern: 1,
  ),
  CoverDesign(
    5,
    Color(0xFF17324D),
    Color(0xFF0B1B2B),
    Color(0xFFF0C14B),
    pattern: 2,
  ),
  CoverDesign(
    6,
    Color(0xFF3B3A36),
    Color(0xFF232220),
    Color(0xFFEDE6D6),
    pattern: 0,
  ),
  CoverDesign(
    7,
    Color(0xFFE9E4D8),
    Color(0xFFCFC7B6),
    Color(0xFF8C2F2F),
    pattern: 3,
  ),
  CoverDesign(
    8,
    Color(0xFF7A1F2B),
    Color(0xFF4A0F18),
    Color(0xFFF6D58A),
    pattern: 1,
  ),
  CoverDesign(
    9,
    Color(0xFF2E5E4E),
    Color(0xFF173A2F),
    Color(0xFFF1E6C8),
    pattern: 2,
  ),
  CoverDesign(
    10,
    Color(0xFF5B4B8A),
    Color(0xFF312758),
    Color(0xFFF3E9FF),
    pattern: 0,
  ),
  CoverDesign(
    11,
    Color(0xFFC9A227),
    Color(0xFF8C6A12),
    Color(0xFF2A1F05),
    pattern: 3,
  ),
  CoverDesign(
    12,
    Color(0xFF274C77),
    Color(0xFF6096BA),
    Color(0xFFFFFFFF),
    pattern: 1,
  ),
  CoverDesign(
    13,
    Color(0xFFF5F1E8),
    Color(0xFFD8D2C4),
    Color(0xFF1D3557),
    pattern: 2,
  ),
  CoverDesign(
    14,
    Color(0xFF0F2027),
    Color(0xFF2C5364),
    Color(0xFFE0F7FA),
    pattern: 0,
  ),
  CoverDesign(
    15,
    Color(0xFFB5651D),
    Color(0xFF7A3E0E),
    Color(0xFFFFF1D6),
    pattern: 3,
  ),
];

class AppState extends ChangeNotifier {
  Locale locale = const Locale('ar');
  bool get isAr => locale.languageCode == 'ar';

  ReadTheme readTheme = ReadTheme.sepia;
  int highlightIndex = 0;
  final accent = ReaderAccentController();
  bool bookTilt = true;
  bool libraryLamp = true;
  bool libraryTopHidden = readLibraryTopHidden();

  void toggleLibraryTop() {
    libraryTopHidden = !libraryTopHidden;
    saveLibraryTopHidden(libraryTopHidden);
    notifyListeners();
  }

  void setBookTilt(bool value) {
    bookTilt = value;
    notifyListeners();
  }

  void toggleLibraryLamp() {
    libraryLamp = !libraryLamp;
    notifyListeners();
  }

  double fontSize = 19;

  late final List<Book> books = _seed();

  void toggleLocale() {
    locale = isAr ? const Locale('en') : const Locale('ar');
    notifyListeners();
  }

  void setReadTheme(ReadTheme t) {
    readTheme = t;
    notifyListeners();
  }

  void setHighlight(int i) {
    highlightIndex = i;
    accent.animateTo(highlightColors[i].color);
    notifyListeners();
  }

  @override
  void dispose() {
    accent.dispose();
    super.dispose();
  }

  void setFontSize(double s) {
    fontSize = s.clamp(14, 30);
    notifyListeners();
  }

  void setCover(Book b, CoverDesign c) {
    b.cover = c;
    b.coverImage = null;
    notifyListeners();
  }

  void setCoverImage(Book b, Uint8List bytes) {
    b.coverImage = bytes;
    notifyListeners();
  }

  void restoreCover(Book b) => setCover(b, b.originalCover);

  void refresh() => notifyListeners();

  List<Book> _seed() {
    const titles = [
      ['Alice in Wonderland', 'Lewis Carroll', BookStatus.reading, 0.42, true],
      ['The Lantern Road', 'Mara Ellison', BookStatus.reading, 0.18, false],
      ['Paper Moons', 'Jonas Reeve', BookStatus.next, 0.0, true],
      ['The Quiet Harbor', 'Lina Hart', BookStatus.finished, 1.0, false],
      ['Glass Orchard', 'Tomas Avery', BookStatus.next, 0.0, false],
      ['North of Summer', 'Clara Voss', BookStatus.reading, 0.67, true],
      ['The Ink Garden', 'Samuel Pike', BookStatus.finished, 1.0, false],
      ['Silver Thread', 'Nora Blake', BookStatus.next, 0.0, true],
      ['A Map of Echoes', 'Idris Coleman', BookStatus.next, 0.0, false],
      ['The Last Lighthouse', 'Eleanor Fry', BookStatus.reading, 0.31, true],
      ['Copper Sky', 'Victor Lang', BookStatus.finished, 1.0, false],
      ['Letters to June', 'Amelia Cross', BookStatus.next, 0.0, false],
      ['The Hidden Stair', 'Owen Marsh', BookStatus.finished, 1.0, true],
      ['Blue Hour', 'Sofia Lind', BookStatus.next, 0.0, false],
      ['The Fig Tree House', 'Daniel Rowe', BookStatus.reading, 0.08, false],
      ['Windward', 'Hannah Cole', BookStatus.finished, 1.0, false],
      ['Small Constellations', 'Peter Nash', BookStatus.next, 0.0, true],
      ['After the Rain', 'Julia Mercer', BookStatus.finished, 1.0, false],
      ['The Amber Window', 'Felix Ward', BookStatus.next, 0.0, false],
      ['Midnight Orchard', 'Rosa Klein', BookStatus.reading, 0.55, true],
    ];
    return [
      for (var i = 0; i < titles.length; i++)
        Book(
          id: 'b$i',
          title: titles[i][0] as String,
          author: titles[i][1] as String,
          status: titles[i][2] as BookStatus,
          progress: titles[i][3] as double,
          hasAudio: titles[i][4] as bool,
          cover: coverChoices[(i * 7 + 3) % coverChoices.length],
        ),
    ]..[0].cover = coverChoices[0];
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
