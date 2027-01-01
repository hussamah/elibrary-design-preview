import 'dart:async';
import 'dart:ui' as ui;

import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../strings.dart';
import 'reader_screen.dart';
import '../theme.dart';
import '../widgets/add_pdf_sheet.dart';
import '../widgets/book_cover.dart';
import '../widgets/book_open_route.dart';
import '../widgets/shelf.dart';
import '../widgets/book_parallax.dart';
import '../widgets/library_lamp.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _topHide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final Animation<double> _topAnimation = CurvedAnimation(
    parent: _topHide,
    curve: Curves.easeInOutCubic,
  );
  bool _topInitialized = false;

  int _filter = 0;
  bool _searching = false;
  String _query = '';
  final _searchCtrl = TextEditingController();

  Timer? _prewarmTimer;
  bool _prewarmScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final hidden = AppScope.of(context).libraryTopHidden;
    if (!_topInitialized || MediaQuery.disableAnimationsOf(context)) {
      _topInitialized = true;
      _topHide.value = hidden ? 1 : 0;
    } else if (hidden) {
      _topHide.forward();
    } else {
      _topHide.reverse();
    }
    if (_prewarmScheduled) return;
    _prewarmScheduled = true;
    _prewarmTimer = Timer(const Duration(milliseconds: 700), () {
      if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
      final state = AppScope.of(context);
      ReaderScreen.prewarm(context, state.books);
    });
  }

  @override
  void dispose() {
    _topHide.dispose();
    _prewarmTimer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Book> _filtered(List<Book> all) {
    Iterable<Book> r = all;
    switch (_filter) {
      case 1:
        r = r.where((b) => b.status == BookStatus.reading);
      case 2:
        r = r.where((b) => b.status == BookStatus.next);
      case 3:
        r = r.where((b) => b.status == BookStatus.finished);
    }
    if (_query.trim().isNotEmpty) {
      final q = _query.toLowerCase();
      r = r.where(
        (b) =>
            b.title.toLowerCase().contains(q) ||
            b.author.toLowerCase().contains(q),
      );
    }
    return r.toList();
  }

  void _open(Book b) {
    if (ModalRoute.of(context)?.isCurrent == false) return;
    Navigator.of(context).push(BookOpenRoute(context: context, book: b));
  }

  void _bookMenu(Book b) {
    HapticFeedback.lightImpact();
    _showBookSheet(b);
  }

  void _showBookSheet(Book b, {bool changeCover = false}) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _BookSheet(
        book: b,
        onOpen: () => _open(b),
        initialPicking: changeCover,
      ),
    );
  }

  Future<void> _addSheet() async {
    final book = await showModalBottomSheet<Book>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => const AddPdfSheet(),
    );
    if (book != null && mounted) {
      setState(() {
        _filter = 0;
        _query = '';
        _searchCtrl.clear();
        _searching = false;
      });
      final ar = AppScope.of(context).isAr;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ar ? 'تمت إضافة الكتاب إلى مكتبتك' : 'Book added to your library',
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S.of(state);
    final books = _filtered(state.books);
    final counts = [
      state.books.length,
      state.books.where((b) => b.status == BookStatus.reading).length,
      state.books.where((b) => b.status == BookStatus.next).length,
      state.books.where((b) => b.status == BookStatus.finished).length,
    ];
    final labels = [s.all, s.readingNow, s.upNext, s.finished];

    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final contentW = w > 900 ? 900.0 : w;
        final perShelfTarget = contentW < 420
            ? 4
            : contentW < 640
            ? 5
            : contentW < 900
            ? 7
            : 8;
        final bookW =
            ((contentW - 28 - (perShelfTarget - 1) * 10) / perShelfTarget)
                .clamp(64.0, 118.0);
        final bookH = bookW * 1.52;
        final perShelf = ((contentW - 28 + 6) / (bookW + 9)).floor().clamp(
          3,
          12,
        );

        final rows = <List<Book>>[];
        for (var i = 0; i < books.length; i += perShelf) {
          rows.add(books.sublist(i, (i + perShelf).clamp(0, books.length)));
        }

        return BookParallax(
          child: Stack(
            children: [
              // Background: navy with a soft vignette and faint wall texture.
              Positioned.fill(
                child: Builder(
                  builder: (context) {
                    final tilt = BookParallax.maybeOf(context)!;
                    return ValueListenableBuilder<Offset>(
                      valueListenable: tilt,
                      child: const RepaintBoundary(child: _NavyWall()),
                      builder: (context, value, child) => Transform.translate(
                        offset: Offset(-value.dx * 2, -value.dy * 1.5),
                        child: Transform.scale(scale: 1.02, child: child),
                      ),
                    );
                  },
                ),
              ),
              const Positioned.fill(child: LibraryLampGlow()),
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _topAnimation,
                  builder: (context, _) {
                    final hiddenAmount = _topAnimation.value;
                    final headerHeight = _searching ? 80.0 : 76.0;
                    return Padding(
                      padding: EdgeInsets.only(
                        top:
                            math.max(
                              MediaQuery.paddingOf(context).top,
                              MediaQuery.viewPaddingOf(context).top,
                            ) +
                            60 * (1 - hiddenAmount),
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 900),
                          child: CustomScrollView(
                            slivers: [
                              if (hiddenAmount < 1)
                                SliverAppBar(
                                  primary: false,
                                  automaticallyImplyLeading: false,
                                  floating: true,
                                  snap:
                                      !state.libraryTopHidden &&
                                      !MediaQuery.disableAnimationsOf(context),
                                  pinned: false,
                                  elevation: 0,
                                  scrolledUnderElevation: 0,
                                  backgroundColor: T.navy,
                                  surfaceTintColor: Colors.transparent,
                                  toolbarHeight: math.max(
                                    .01,
                                    headerHeight * (1 - hiddenAmount),
                                  ),
                                  flexibleSpace: IgnorePointer(
                                    ignoring: state.libraryTopHidden,
                                    child: ExcludeSemantics(
                                      excluding: state.libraryTopHidden,
                                      child: ClipRect(
                                        child: Opacity(
                                          opacity: 1 - hiddenAmount,
                                          child: OverflowBox(
                                            alignment: Alignment.bottomCenter,
                                            minHeight: headerHeight,
                                            maxHeight: headerHeight,
                                            child: Transform.translate(
                                              offset: Offset(
                                                0,
                                                -18 * hiddenAmount,
                                              ),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                      16,
                                                      0,
                                                      16,
                                                      0,
                                                    ),
                                                child: Row(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment
                                                          .stretch,
                                                  children: [
                                                    Expanded(
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsetsDirectional.fromSTEB(
                                                              0,
                                                              0,
                                                              6,
                                                              4,
                                                            ),
                                                        child: Column(
                                                          children: [
                                                            SizedBox(
                                                              height: 36,
                                                              child: Row(
                                                                children: [
                                                                  Expanded(
                                                                    child: Text.rich(
                                                                      TextSpan(
                                                                        children: [
                                                                          TextSpan(
                                                                            text:
                                                                                s.myLibrary,
                                                                            style: const TextStyle(
                                                                              fontSize: 19,
                                                                              fontWeight: FontWeight.w800,
                                                                              color: T.textOnNavy,
                                                                            ),
                                                                          ),
                                                                          TextSpan(
                                                                            text:
                                                                                ' · ' +
                                                                                s.booksCount(state.books.length),
                                                                            style: const TextStyle(
                                                                              fontSize: 13,
                                                                              fontWeight: FontWeight.w500,
                                                                              color: T.mutedOnNavy,
                                                                            ),
                                                                          ),
                                                                        ],
                                                                      ),
                                                                      maxLines:
                                                                          1,
                                                                      overflow:
                                                                          TextOverflow
                                                                              .ellipsis,
                                                                    ),
                                                                  ),
                                                                  _RoundIcon(
                                                                    icon:
                                                                        _searching
                                                                        ? Icons
                                                                              .close_rounded
                                                                        : Icons
                                                                              .search_rounded,
                                                                    tooltip: s
                                                                        .search,
                                                                    onTap: () => setState(() {
                                                                      _searching =
                                                                          !_searching;
                                                                      if (!_searching) {
                                                                        _query =
                                                                            '';
                                                                        _searchCtrl
                                                                            .clear();
                                                                      }
                                                                    }),
                                                                  ),
                                                                  const SizedBox(
                                                                    width: 6,
                                                                  ),
                                                                  const _OwlBadge(),
                                                                ],
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                              height: 4,
                                                            ),
                                                            SizedBox(
                                                              width: double
                                                                  .infinity,
                                                              height: _searching
                                                                  ? 36
                                                                  : 32,
                                                              child: AnimatedSwitcher(
                                                                duration:
                                                                    const Duration(
                                                                      milliseconds:
                                                                          220,
                                                                    ),
                                                                child:
                                                                    _searching
                                                                    ? _SearchField(
                                                                        key:
                                                                            const ValueKey(
                                                                              'search',
                                                                            ),
                                                                        controller:
                                                                            _searchCtrl,
                                                                        hint: s
                                                                            .searchHint,
                                                                        onChanged: (v) => setState(
                                                                          () => _query =
                                                                              v,
                                                                        ),
                                                                        onClose: () => setState(() {
                                                                          _searching =
                                                                              false;
                                                                          _query = '';
                                                                          _searchCtrl
                                                                              .clear();
                                                                        }),
                                                                      )
                                                                    : SingleChildScrollView(
                                                                        key:
                                                                            const ValueKey(
                                                                              'chips',
                                                                            ),
                                                                        scrollDirection:
                                                                            Axis.horizontal,
                                                                        child: Row(
                                                                          children: [
                                                                            for (
                                                                              var i = 0;
                                                                              i < 4;
                                                                              i++
                                                                            )
                                                                              Padding(
                                                                                padding: const EdgeInsetsDirectional.only(end: 8),
                                                                                child: _Chip(
                                                                                  label: '${labels[i]} (${counts[i]})',
                                                                                  selected: _filter == i,
                                                                                  onTap: () => setState(() => _filter = i),
                                                                                ),
                                                                              ),
                                                                          ],
                                                                        ),
                                                                      ),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(
                                                      width: 56,
                                                      child: LibraryLamp(),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              if (rows.isEmpty)
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding: const EdgeInsets.all(40),
                                    child: Center(
                                      child: Text(
                                        s.noResults,
                                        style: const TextStyle(
                                          color: T.mutedOnNavy,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              SliverList.builder(
                                itemCount: rows.length + (rows.isEmpty ? 0 : 1),
                                itemBuilder: (context, i) {
                                  if (i == rows.length) {
                                    // empty shelf below for depth
                                    return const Padding(
                                      padding: EdgeInsets.only(top: 70),
                                      child: WoodPlank(),
                                    );
                                  }
                                  return Padding(
                                    padding: EdgeInsets.only(
                                      top: i == 0 ? 2 : 22,
                                    ),
                                    child: ShelfRow(
                                      topReduction: i == 0 ? 28 : 0,
                                      books: rows[i],
                                      bookWidth: bookW,
                                      bookHeight: bookH,
                                      seed: i,
                                      onTap: _open,
                                      onLongPress: _bookMenu,
                                    ),
                                  );
                                },
                              ),
                              const SliverToBoxAdapter(
                                child: SizedBox(height: 120),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const Positioned.fill(child: LibraryLampGlow(foreground: true)),
              Positioned(
                right: 18,
                bottom: 22 + MediaQuery.paddingOf(context).bottom,
                child: _Fab(onTap: _addSheet, label: s.addBook),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NavyWall extends StatelessWidget {
  const _NavyWall();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.6),
          radius: 1.3,
          colors: [Color(0xFF122033), T.navy, T.navyDeep],
          stops: [0, 0.55, 1],
        ),
      ),
      child: CustomPaint(painter: _WallTexture()),
    );
  }
}

class _WallTexture extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = Colors.white.withValues(alpha: 0.012);
    for (var y = 0.0; y < size.height; y += 4) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _OwlBadge extends StatelessWidget {
  const _OwlBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1E3A34), Color(0xFF0F2220)],
        ),
        border: Border.all(
          color: const Color(0xFF7ED6B5).withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF7ED6B5).withValues(alpha: 0.18),
            blurRadius: 16,
          ),
        ],
      ),
      child: const Center(child: Text('🦉', style: TextStyle(fontSize: 18))),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            color: selected ? T.sky : T.navyChip,
            border: Border.all(color: selected ? T.sky : T.navyLine),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: T.sky.withValues(alpha: 0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected
                  ? const Color(0xFF062033)
                  : const Color(0xFFC3CDD8),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({required this.icon, required this.onTap, this.tooltip});
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, size: 18, color: const Color(0xFFC3CDD8)),
      style: IconButton.styleFrom(
        backgroundColor: T.navyChip,
        minimumSize: const Size(32, 32),
        maximumSize: const Size(32, 32),
        fixedSize: const Size(32, 32),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        side: const BorderSide(color: T.navyLine),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    required this.onClose,
  });
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: T.navyChip,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: T.navyLine),
      ),
      child: Row(
        children: [
          const SizedBox(width: 14),
          const Icon(Icons.search_rounded, color: T.mutedOnNavy, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              autofocus: true,
              onChanged: onChanged,
              textDirection: TextDirection.ltr,
              style: const TextStyle(color: T.textOnNavy, fontSize: 15),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(color: T.mutedOnNavy),
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 36, height: 36),
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, color: T.mutedOnNavy),
          ),
        ],
      ),
    );
  }
}

class _Fab extends StatelessWidget {
  const _Fab({required this.onTap, required this.label});
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF8CCBF7), T.skyDeep],
              ),
              boxShadow: [
                BoxShadow(
                  color: T.sky.withValues(alpha: 0.45),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: const Icon(
              Icons.add_rounded,
              color: Color(0xFF062033),
              size: 32,
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(10),
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF111C2A),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: T.navyLine),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 30),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 42,
            height: 4,
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: T.navyLine,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _BookSheet extends StatefulWidget {
  const _BookSheet({
    required this.book,
    required this.onOpen,
    this.initialPicking = false,
  });
  final Book book;
  final VoidCallback onOpen;
  final bool initialPicking;

  @override
  State<_BookSheet> createState() => _BookSheetState();
}

class _BookSheetState extends State<_BookSheet> {
  late bool _picking = widget.initialPicking;
  bool _loadingImage = false;
  String? _imageError;

  Future<void> _pickImage() async {
    if (_loadingImage) return;
    final state = AppScope.of(context);
    final book = widget.book;
    final ar = state.isAr;
    setState(() {
      _loadingImage = true;
      _imageError = null;
    });
    try {
      final file = await FilePicker.pickFile(type: FileType.image);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      frame.image.dispose();
      codec.dispose();
      state.setCoverImage(book, bytes);
    } catch (e) {
      debugPrint('Cover image selection failed: $e');
      if (mounted) {
        setState(() {
          _imageError = ar
              ? 'تعذّر فتح الصورة. اختار صورة بصيغة JPG أو PNG أو WebP.'
              : 'Could not open the image. Choose a JPG, PNG, or WebP image.';
        });
      }
    } finally {
      if (mounted) setState(() => _loadingImage = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S.of(state);
    final b = widget.book;
    return _SheetFrame(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                BookCover(book: b, width: 58, height: 88, progressBar: false),
                const SizedBox(width: 14),
                Expanded(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          b.title,
                          style: const TextStyle(
                            fontFamily: T.bookFont,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: T.textOnNavy,
                          ),
                        ),
                        Text(
                          b.author,
                          style: const TextStyle(
                            fontSize: 13,
                            color: T.mutedOnNavy,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!_picking)
                  PopupMenuButton<String>(
                    key: const ValueKey('book-more-actions'),
                    tooltip: state.isAr ? 'المزيد' : 'More',
                    icon: const Icon(
                      Icons.more_horiz_rounded,
                      color: T.textOnNavy,
                    ),
                    color: T.navyCard,
                    onSelected: (value) {
                      if (value == 'cover') setState(() => _picking = true);
                      if (value == 'restore') state.restoreCover(b);
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'cover',
                        child: Row(
                          children: [
                            const Icon(
                              Icons.image_outlined,
                              color: T.sky,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              s.changeCover,
                              style: const TextStyle(color: T.textOnNavy),
                            ),
                          ],
                        ),
                      ),
                      if (b.coverImage != null ||
                          !identical(b.cover, b.originalCover))
                        PopupMenuItem(
                          value: 'restore',
                          child: Row(
                            children: [
                              const Icon(
                                Icons.restore_rounded,
                                color: T.sky,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                state.isAr
                                    ? 'إرجاع الغلاف الأصلي'
                                    : 'Restore original cover',
                                style: const TextStyle(color: T.textOnNavy),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (!_picking) ...[
              _SheetAction(
                icon: Icons.menu_book_rounded,
                label: s.openBook,
                onTap: () {
                  Navigator.pop(context);
                  widget.onOpen();
                },
              ),
              const SizedBox(height: 8),
              _SheetAction(
                icon: Icons.image_outlined,
                label: s.changeCover,
                highlight: true,
                onTap: () => setState(() => _picking = true),
              ),
            ] else ...[
              Text(
                s.changeCover,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: T.textOnNavy,
                ),
              ),
              Text(
                s.changeCoverSub,
                style: const TextStyle(fontSize: 12.5, color: T.mutedOnNavy),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const ValueKey('cover-from-device'),
                onPressed: _loadingImage ? null : _pickImage,
                style: FilledButton.styleFrom(
                  backgroundColor: T.sky,
                  foregroundColor: const Color(0xFF062033),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _loadingImage
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_photo_alternate_outlined),
                label: Text(
                  state.isAr
                      ? 'اختيار صورة من جهازي'
                      : 'Choose an image from my device',
                  style: const TextStyle(
                    fontFamily: T.uiFont,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (_imageError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _imageError!,
                    style: const TextStyle(
                      color: Color(0xFFFFB4AB),
                      fontSize: 12.5,
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              Text(
                s.sampleCovers,
                style: const TextStyle(
                  color: T.textOnNavy,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 132,
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: coverChoices.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, i) {
                      final c = coverChoices[i];
                      final selected =
                          b.coverImage == null && identical(b.cover, c);
                      final preview = Book(
                        id: 'p',
                        title: b.title,
                        author: b.author,
                        status: b.status,
                        cover: c,
                      );
                      return GestureDetector(
                        onTap: () => state.setCover(b, c),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: selected ? T.sky : Colors.transparent,
                              width: 2,
                            ),
                          ),
                          child: BookCover(
                            book: preview,
                            width: 76,
                            height: 116,
                            progressBar: false,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const ValueKey('restore-original-cover'),
                onPressed: _loadingImage ? null : () => state.restoreCover(b),
                style: OutlinedButton.styleFrom(
                  foregroundColor: T.textOnNavy,
                  side: const BorderSide(color: T.navyLine),
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.restore_rounded, size: 20),
                label: Text(
                  state.isAr ? 'إرجاع الغلاف الأصلي' : 'Restore original cover',
                  style: const TextStyle(fontFamily: T.uiFont),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                style: FilledButton.styleFrom(
                  backgroundColor: T.sky,
                  foregroundColor: const Color(0xFF062033),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  s.done,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SheetAction extends StatelessWidget {
  const _SheetAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlight = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: highlight ? T.sky.withValues(alpha: 0.14) : T.navyChip,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: highlight ? T.sky.withValues(alpha: 0.5) : T.navyLine,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: highlight ? T.sky : T.textOnNavy),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(
                color: highlight ? T.sky : T.textOnNavy,
                fontWeight: FontWeight.w700,
                fontSize: 15.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
