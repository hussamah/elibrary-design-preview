import 'dart:ui';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../strings.dart';
import 'book_cover.dart';
import 'book_open_route.dart';

Future<void> showLibrarySearch(BuildContext context) async {
  final state = AppScope.of(context);
  final book = await showGeneralDialog<Book>(
    context: context,
    barrierDismissible: true,
    barrierLabel: S.of(state).cancel,
    barrierColor: Colors.black.withValues(alpha: .3),
    transitionDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220),
    pageBuilder: (context, animation, secondary) =>
        AppScope(state: state, child: const _LibrarySearch()),
    transitionBuilder: (context, animation, secondary, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -.025),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
  if (book != null && context.mounted) {
    await Navigator.of(context)
        .push(BookOpenRoute(context: context, book: book));
  }
}

class _LibrarySearch extends StatefulWidget {
  const _LibrarySearch();

  @override
  State<_LibrarySearch> createState() => _LibrarySearchState();
}

class _LibrarySearchState extends State<_LibrarySearch> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S.of(state);
    final q = _controller.text.trim().toLowerCase();
    final books = state.books
        .where(
          (b) =>
              q.isEmpty ||
              b.title.toLowerCase().contains(q) ||
              b.author.toLowerCase().contains(q),
        )
        .toList();

    return Directionality(
      textDirection: state.isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Material(
        type: MaterialType.transparency,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            color: const Color(0xFF0B1420).withValues(alpha: .90),
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                key: const ValueKey('library-search-field'),
                                controller: _controller,
                                autofocus: true,
                                textInputAction: TextInputAction.search,
                                cursorColor: const Color(0xFFE9C68C),
                                onChanged: (_) => setState(() {}),
                                style: const TextStyle(
                                  color: Color(0xFFF3EBDD),
                                  fontSize: 16,
                                ),
                                decoration: InputDecoration(
                                  hintText: s.searchHint,
                                  hintStyle: const TextStyle(
                                    color: Color(0xFF8C9AAB),
                                  ),
                                  prefixIcon: const Icon(
                                    Icons.search_rounded,
                                    color: Color(0xFFE9C68C),
                                    size: 21,
                                  ),
                                  suffixIcon: _controller.text.isEmpty
                                      ? null
                                      : IconButton(
                                          tooltip: state.isAr
                                              ? 'مسح البحث'
                                              : 'Clear search',
                                          onPressed: () {
                                            _controller.clear();
                                            setState(() {});
                                          },
                                          icon: const Icon(
                                            Icons.cancel_rounded,
                                            color: Color(0xFF8C9AAB),
                                            size: 18,
                                          ),
                                        ),
                                  filled: true,
                                  fillColor: const Color(0xFF172333),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 14,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(18),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: state.isAr
                                  ? 'إغلاق البحث'
                                  : 'Close search',
                              onPressed: () => Navigator.of(context).pop(),
                              icon: const Icon(
                                Icons.close_rounded,
                                color: Color(0xFFD5DCE4),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: books.isEmpty
                            ? Center(
                                child: Text(
                                  s.noResults,
                                  style: const TextStyle(
                                    color: Color(0xFF8C9AAB),
                                  ),
                                ),
                              )
                            : ListView.builder(
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  4,
                                  16,
                                  24,
                                ),
                                itemCount: books.length,
                                itemBuilder: (context, i) {
                                  final book = books[i];
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () =>
                                        Navigator.of(context).pop(book),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 9,
                                      ),
                                      child: Row(
                                        children: [
                                          SizedBox(
                                            width: 34,
                                            height: 51,
                                            child: FittedBox(
                                              child: BookCover(
                                                book: book,
                                                width: 100,
                                                height: 150,
                                                progressBar: false,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  book.title,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontFamily: 'Literata',
                                                    color: Color(0xFFF3EBDD),
                                                    fontSize: 15,
                                                  ),
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  book.author,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: Color(0xFF8C9AAB),
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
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
    );
  }
}
