import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../strings.dart';
import '../theme.dart';
import '../reader/reader_accent.dart';
import '../widgets/library_search.dart';
import 'library_screen.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;
  final ValueNotifier<double> _libraryScroll = ValueNotifier<double>(0);

  @override
  void dispose() {
    _libraryScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S.of(state);
    return Scaffold(
      backgroundColor: T.navy,
      body: Stack(
        children: [
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: switch (_tab) {
                0 => LibraryScreen(
                  key: const ValueKey('lib'),
                  scrollOffset: _libraryScroll,
                ),
                1 => _SimpleTab(
                  key: const ValueKey('stats'),
                  title: s.stats,
                  icon: Icons.insights_rounded,
                ),
                _ => const _MoreTab(key: ValueKey('more')),
              },
            ),
          ),
          Positioned(
            top:
                math.max(
                  MediaQuery.paddingOf(context).top,
                  MediaQuery.viewPaddingOf(context).top,
                ) +
                2,
            left: 0,
            right: 0,
            child: ClipRect(
              clipper: const _LibraryNavClipper(),
              clipBehavior: _tab == 0 ? Clip.hardEdge : Clip.none,
              child: ValueListenableBuilder<double>(
                valueListenable: _libraryScroll,
                child: IgnorePointer(
                  ignoring: _tab == 0 && state.libraryTopHidden,
                  child: ExcludeSemantics(
                    excluding: _tab == 0 && state.libraryTopHidden,
                    child: AnimatedSlide(
                      duration: _duration(context),
                      curve: Curves.easeInOutCubic,
                      offset: _tab == 0 && state.libraryTopHidden
                          ? const Offset(0, -1.6)
                          : Offset.zero,
                      child: AnimatedOpacity(
                        duration: _duration(context),
                        curve: Curves.easeInOutCubic,
                        opacity: _tab == 0 && state.libraryTopHidden ? 0 : 1,
                        child: Padding(
                          padding: EdgeInsetsDirectional.only(
                            start: _tab == 0 ? 60 : 12,
                            end: _tab == 0 ? 52 : 12,
                          ),
                          child: Center(
                            child: _TopNav(
                              index: _tab,
                              labels: [s.library, s.stats, s.more],
                              onChanged: (i) => setState(() {
                                if (i != _tab) {
                                  _tab = i;
                                  _libraryScroll.value = 0;
                                }
                              }),
                              searchLabel: s.search,
                              onSearch: _tab == 0
                                  ? () => showLibrarySearch(context)
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                builder: (context, offset, child) {
                  final dy = _tab == 0 ? offset : 0.0;
                  final gone = dy >= 46;
                  return IgnorePointer(
                    ignoring: gone,
                    child: ExcludeSemantics(
                      excluding: gone,
                      child: Transform.translate(
                        offset: Offset(0, -dy),
                        child: child,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          if (_tab == 0)
            PositionedDirectional(
              top:
                  math.max(
                    MediaQuery.paddingOf(context).top,
                    MediaQuery.viewPaddingOf(context).top,
                  ) +
                  2,
              start: 6,
              child: Tooltip(
                message: state.libraryTopHidden
                    ? (state.isAr ? 'إظهار الشريط العلوي' : 'Show top bar')
                    : (state.isAr ? 'إخفاء الشريط العلوي' : 'Hide top bar'),
                child: Material(
                  color: Colors.transparent,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: const ValueKey('library-top-toggle'),
                    onTap: () {
                      FocusManager.instance.primaryFocus?.unfocus();
                      state.toggleLibraryTop();
                    },
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(
                        state.libraryTopHidden
                            ? Icons.keyboard_arrow_down_rounded
                            : Icons.keyboard_arrow_up_rounded,
                        size: 22,
                        color: const Color(0xFFB8AC98),
                        semanticLabel: state.libraryTopHidden
                            ? (state.isAr
                                  ? 'إظهار الشريط العلوي'
                                  : 'Show top bar')
                            : (state.isAr
                                  ? 'إخفاء الشريط العلوي'
                                  : 'Hide top bar'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LibraryNavClipper extends CustomClipper<Rect> {
  const _LibraryNavClipper();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, -2, size.width, size.height + 1000);

  @override
  bool shouldReclip(_LibraryNavClipper oldClipper) => false;
}

Duration _duration(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 320);

class _TopNav extends StatelessWidget {
  const _TopNav({
    required this.index,
    required this.labels,
    required this.onChanged,
    this.onSearch,
    this.searchLabel,
  });
  final int index;
  final List<String> labels;
  final ValueChanged<int> onChanged;
  final VoidCallback? onSearch;
  final String? searchLabel;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < labels.length; i++)
            Flexible(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Semantics(
                  button: true,
                  selected: index == i,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      height: 44,
                      constraints: const BoxConstraints(minWidth: 44),
                      padding: EdgeInsets.symmetric(
                        horizontal: w < 380 ? 5 : (w < 600 ? 8 : 16),
                      ),
                      decoration: const BoxDecoration(
                        color: Colors.transparent,
                      ),
                      child: Center(
                        widthFactor: 1,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            labels[i],
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: index == i
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: index == i
                                  ? const Color(0xFFF0CD91)
                                  : const Color(0xFFD5DCE4),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (onSearch != null) ...[
            const SizedBox(width: 4),
            Tooltip(
              message: searchLabel ?? '',
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const ValueKey('library-search-button'),
                  onTap: onSearch,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Icon(
                      Icons.search_rounded,
                      size: 19,
                      color: const Color(0xFFD5C8B2),
                      semanticLabel: searchLabel,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SimpleTab extends StatelessWidget {
  const _SimpleTab({super.key, required this.title, required this.icon});
  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final s = S.of(AppScope.of(context));
    return Container(
      color: T.navy,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: T.sky),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(
              color: T.textOnNavy,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            s.comingSoon,
            textAlign: TextAlign.center,
            style: const TextStyle(color: T.mutedOnNavy),
          ),
        ],
      ),
    );
  }
}

class _MoreTab extends StatelessWidget {
  const _MoreTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S.of(state);
    final items = [
      (Icons.spellcheck_rounded, s.vocab),
      (Icons.shelves, s.shelves),
      (Icons.download_rounded, s.offline),
      (Icons.settings_rounded, s.settings),
    ];
    return Container(
      color: T.navy,
      padding: EdgeInsets.only(
        top:
            math.max(
              MediaQuery.paddingOf(context).top,
              MediaQuery.viewPaddingOf(context).top,
            ) +
            72,
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
        children: [
          Text(
            s.more,
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              color: T.textOnNavy,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: T.navyCard,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: T.navyLine),
            ),
            child: Row(
              children: [
                const Icon(Icons.language_rounded, color: T.sky),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    s.language,
                    style: const TextStyle(
                      color: T.textOnNavy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('عربي')),
                    ButtonSegment(value: false, label: Text('EN')),
                  ],
                  selected: {state.isAr},
                  onSelectionChanged: (v) {
                    if (v.first != state.isAr) state.toggleLocale();
                  },
                  style: SegmentedButton.styleFrom(
                    selectedBackgroundColor: T.sky,
                    selectedForegroundColor: const Color(0xFF062033),
                    foregroundColor: T.textOnNavy,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Material(
            color: T.navyCard,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: T.navyLine),
            ),
            clipBehavior: Clip.antiAlias,
            child: SwitchListTile(
              secondary: const Icon(
                Icons.screen_rotation_rounded,
                color: T.sky,
              ),
              title: Text(
                state.isAr
                    ? 'حركة الكتب مع إمالة الجهاز'
                    : 'Move books when tilting device',
                style: const TextStyle(
                  color: T.textOnNavy,
                  fontWeight: FontWeight.w700,
                ),
              ),
              value: state.bookTilt,
              activeThumbColor: ReaderAccent.on(T.sky),
              activeTrackColor: T.sky,
              onChanged: state.setBookTilt,
            ),
          ),
          const SizedBox(height: 10),
          for (final it in items)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: T.navyCard,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: T.navyLine),
              ),
              child: Row(
                children: [
                  Icon(it.$1, color: T.sky),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      it.$2,
                      style: const TextStyle(
                        color: T.textOnNavy,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: T.mutedOnNavy),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
