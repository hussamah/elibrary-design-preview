import 'dart:async';
import 'dart:convert';
import 'dart:ui' show FontFeature;

import 'package:flutter/foundation.dart';

import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets/page_curl.dart';
import '../reader/content.dart';
import '../reader/edit_toolbar.dart';
import '../reader/fragment_view.dart';
import '../reader/liquid_highlight.dart';
import '../reader/highlight_contrast.dart';
import '../reader/reader_accent.dart';
import '../reader/inline_images.dart';
import '../reader/edit_selection.dart';
import '../reader/layout.dart';
import '../reader/player_scroll.dart';
import '../reader/page_navigation.dart';
import '../reader/sleep_timer_sheet.dart';

class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key, required this.book});
  final Book book;

  static void prewarm(BuildContext context, List<Book> books) {
    final state = AppScope.of(context);
    final screen = MediaQuery.sizeOf(context);
    if (screen.width >= 760) return;
    final padding = MediaQuery.paddingOf(context);
    final size = Size(
      screen.width,
      screen.height - padding.top - padding.bottom,
    );
    if (books.isEmpty) return;
    final book = books.first;
    final content = _ReaderScreenState._savedEdits.putIfAbsent(
      book.id,
      sampleChapter,
    );
    final metrics = ReaderMetrics(
      pageSize: size,
      fontSize: state.fontSize,
      palette: ReadPalette.of(state.readTheme),
    );
    final saved = _ReaderScreenState._savedLayouts[book.id];
    if (saved == null || saved.$1 != size || saved.$2 != state.fontSize) {
      _ReaderScreenState._savedLayouts[book.id] = (
        size,
        state.fontSize,
        paginate(content, metrics),
      );
    }
    for (final image in inlineImages) {
      unawaited(precacheImage(AssetImage(image.path), context));
    }
  }

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen>
    with SingleTickerProviderStateMixin {
  static final Map<String, List<Block>> _savedEdits = {};
  static final Map<String, (Size, double, List<List<Fragment>>)> _savedLayouts =
      {};
  late final List<Block> blocks = _savedEdits.putIfAbsent(
    widget.book.id,
    sampleChapter,
  );
  int? _selectionAnchor;
  bool _autoSelection = false;
  bool _selectionExtended = false;
  (int, int)? _editAnchor;
  AudioPlayer? _notePlayer;
  Timer? _noteTimer;
  final _curlKey = GlobalKey<PageCurlViewState>();

  Timer? _chromeTimer;
  Timer? _returnTimer;
  final Set<int> _chromePointers = {};
  final ValueNotifier<int?> _scrubPreview = ValueNotifier<int?>(null);
  int? _returnPage;
  int _jumpGeneration = 0;
  bool _playerExpanded = false;
  Timer? _playerCollapseTimer;
  double _miniPlayerHeight = 58;
  double _fullPlayerHeight = 164;
  double _returnChipHeight = 48;
  double _topBarHeight = 50;
  double _scrubberHeight = 50;
  int _layoutRevision = 0;
  (Size, double, int)? _layoutKey;
  List<List<Fragment>>? _layoutPages;
  ReaderMetrics? _lastMetrics;
  bool _navRefreshPending = false;

  int pageIndex = 0;
  bool playing = false;
  bool audioActive = false; // audio session open, including a temporary pause
  double speed = 1.0;
  int chunk = 0;
  (int, int)? _resizeAnchor;
  late final AnimationController _playerAnim;
  late final Animation<double> _playerSlide;
  Timer? _timer;
  final AudioPlayer _audio = AudioPlayer();
  final ValueNotifier<double> _audioSeconds = ValueNotifier<double>(0);
  Timer? _sleepTimer;
  DateTime? _sleepDeadline;
  double? _sleepChapterEnd;
  int? _sleepMinutes;
  double _sleepVolume = 1;
  final ValueNotifier<double?> _sleepRemaining = ValueNotifier<double?>(null);
  late final Future<void> _audioLoading;
  StreamSubscription<PlayerState>? _audioSub;
  List<double> _wordStarts = [];
  List<double> _wordEnds = [];
  double _audioDuration = 1;
  bool _audioReady = false;
  bool _seekingAudio = false;
  int _seekGeneration = 0;
  double _appliedSpeed = 1;
  bool editMode = false;
  bool showChrome = false;
  (int, int)? selection;
  int? markerPen;
  bool listenOnly = false;
  List<List<Fragment>> pages = [];
  // After the user turns a page by hand, don't yank them back until the
  // audio itself moves on to another page.
  bool _userBrowsing = false;
  DateTime? _manualNavigationAt;
  Timer? _manualNavigationTimer;
  static const _manualGrace = Duration(seconds: 5);

  // global word offsets
  late List<int> _offsets;
  late int _totalWords;

  @override
  void initState() {
    super.initState();
    _playerAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _playerSlide = CurvedAnimation(
      parent: _playerAnim,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _playerAnim.addStatusListener((status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_playerAnim.isAnimating) _resizeAnchor = null;
        });
      }
    });
    _reindex();
    _audioLoading = _loadAudio();
  }

  Duration _duration(double seconds) =>
      Duration(microseconds: (seconds * 1000000).round());

  Future<void> _loadAudio() async {
    try {
      final data = jsonDecode(
        await rootBundle.loadString('assets/audio/alice_chapter1_words.json'),
      ) as Map<String, dynamic>;
      final words = data['words'] as List<dynamic>;
      _wordStarts = [
        for (final w in words)
          ((w as Map<String, dynamic>)['start'] as num).toDouble(),
      ];
      _wordEnds = [
        for (final w in words)
          ((w as Map<String, dynamic>)['end'] as num).toDouble(),
      ];
      _audioDuration = (data['duration'] as num).toDouble();
      if (!mounted) return;
      final d = await _audio.setAsset('assets/audio/alice_chapter1.mp3');
      if (!mounted) return;
      if (d != null && d > Duration.zero)
        _audioDuration = d.inMicroseconds / 1000000;
      _audioReady = true;
      _audioSub = _audio.playerStateStream.listen((ps) {
        if (mounted &&
            audioActive &&
            ps.processingState == ProcessingState.completed) {
          setState(_finishAfterEnd);
        }
      });
      if (chunk > 0) await _audio.seek(_duration(_audioSeconds.value));
    } catch (e) {
      debugPrint('Audio loading failed: $e');
    }
  }

  int _wordAt(double seconds) {
    if (_wordStarts.isEmpty) return 0;
    var lo = 0;
    var hi = _wordStarts.length - 1;
    var result = 0;
    while (lo <= hi) {
      final mid = (lo + hi) ~/ 2;
      if (_wordStarts[mid] <= seconds + 0.015) {
        result = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return result.clamp(0, _totalWords - 1);
  }

  double _timeOfWord(int word) {
    if (_wordStarts.isEmpty || word <= 0) return 0;
    return _wordStarts[word.clamp(0, _wordStarts.length - 1)];
  }

  void _setAudioPosition(double seconds) {
    final target = seconds.clamp(0.0, _audioDuration).toDouble();
    _audioSeconds.value = target;
    chunk = _wordAt(target);
    final generation = ++_seekGeneration;
    _seekingAudio = true;
    unawaited(() async {
      await _audioLoading;
      if (!mounted || generation != _seekGeneration) return;
      try {
        if (_audioReady) await _audio.seek(_duration(target));
      } finally {
        if (generation == _seekGeneration) _seekingAudio = false;
      }
    }());
  }

  void _seek(double seconds, {bool skipEnd = false}) {
    if (skipEnd && seconds >= _audioDuration) {
      setState(_finishAfterEnd);
      return;
    }
    setState(() => _setAudioPosition(seconds));
    _userBrowsing = false;
    _followPage();
  }

  void _captureAnchor() {
    _resizeAnchor = null;
    if (pages.isEmpty || pageIndex >= pages.length) return;
    if (!_userBrowsing &&
        _pageOfChunk(chunk) == pageIndex &&
        chunk < _totalWords) {
      _resizeAnchor = _locate(chunk);
      return;
    }
    final current = pages[pageIndex];
    if (current.isNotEmpty) {
      _resizeAnchor = (current.first.block, current.first.start);
    }
  }

  void _startAudio() {
    setState(() {
      // Start from the page the reader is on if they moved away from the audio.
      if (pages.isNotEmpty &&
          pageIndex < pages.length &&
          _pageOfChunk(chunk) != pageIndex) {
        int? first;
        for (var pi = pageIndex; pi < pages.length && first == null; pi++) {
          for (final f in pages[pi]) {
            final b = blocks[f.block];
            if (b.isText && f.end > f.start) {
              first = _global(f.block, f.start);
              break;
            }
          }
        }
        if (first != null) {
          if (first < _wordStarts.length) {
            chunk = first;
          } else {
            chunk = 0;
            _setAudioPosition(0);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  AppScope.of(context).isAr
                      ? 'التسجيل الصوتي متاح للبداية فقط، وسيبدأ من الصفحة الأولى'
                      : 'Audio is available for the opening section and will start from the first page.',
                ),
                duration: const Duration(seconds: 2),
              ),
            );
          }
        }
      }
      if (chunk != _wordAt(_audioSeconds.value)) {
        _setAudioPosition(_timeOfWord(chunk));
      }
      _userBrowsing = false;
      _captureAnchor();
      audioActive = true;
      playing = true;
      _playerExpanded = false;
      showChrome = false;
      if (editMode) {
        editMode = false;
        selection = null;
      }
    });
    _playerAnim.forward();
    _schedule();
  }

  void _setPlayerExpanded(bool expanded) {
    setState(() => _playerExpanded = expanded);
    _restartPlayerCollapseTimer();
  }

  void _restartPlayerCollapseTimer() {
    _playerCollapseTimer?.cancel();
    if (!_playerExpanded || !audioActive) return;
    _playerCollapseTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted || !_playerExpanded || !audioActive) return;
      if (_chromePointers.isNotEmpty ||
          ModalRoute.of(context)?.isCurrent == false) {
        _restartPlayerCollapseTimer();
        return;
      }
      setState(() => _playerExpanded = false);
    });
  }

  bool get _sleepActive => _sleepDeadline != null || _sleepChapterEnd != null;

  void _clearSleepTimer() {
    final wasActive = _sleepActive;
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepDeadline = null;
    _sleepChapterEnd = null;
    _sleepMinutes = null;
    if (_sleepVolume != 1) {
      _sleepVolume = 1;
      unawaited(_audio.setVolume(1));
    }
    if (wasActive) _sleepRemaining.value = null;
  }

  double _chapterAudioEnd() {
    var end = _audioDuration;
    if (blocks.isEmpty || _wordStarts.isEmpty || _totalWords == 0) return end;
    final word = _wordAt(_audioSeconds.value).clamp(0, _totalWords - 1);
    final current = _locate(word).$1;
    for (var i = current + 1; i < blocks.length; i++) {
      if (blocks[i].chapterName == null) continue;
      for (var j = i; j < blocks.length; j++) {
        if (!blocks[j].isText || blocks[j].words.isEmpty) continue;
        final start = _offsets[j];
        if (start < _wordStarts.length && _wordStarts[start] < end) {
          end = _wordStarts[start];
        }
        break;
      }
      break;
    }
    return end;
  }

  void _startSleepTimer(int choice) {
    setState(() {
      _clearSleepTimer();
      if (choice == 0 || !audioActive) return;
      if (choice == -1) {
        _sleepChapterEnd = _chapterAudioEnd();
      } else {
        _sleepMinutes = choice;
        _sleepDeadline = DateTime.now().add(Duration(minutes: choice));
      }
      _sleepTimer = Timer.periodic(
        const Duration(milliseconds: 200),
        (_) => _tickSleepTimer(),
      );
    });
    _tickSleepTimer();
  }

  void _tickSleepTimer() {
    if (!mounted || !_sleepActive) return;
    double remaining;
    if (_sleepDeadline != null) {
      remaining =
          _sleepDeadline!.difference(DateTime.now()).inMilliseconds / 1000;
    } else {
      final position = _audioReady && !_seekingAudio
          ? _audio.position.inMicroseconds / 1000000.0
          : _audioSeconds.value;
      remaining = (_sleepChapterEnd! - position) / speed;
    }
    if (remaining <= 0) {
      setState(_stopState);
      return;
    }
    _sleepRemaining.value = remaining;
    // Fade during the final ten seconds so playback ends at the chosen time.
    final volume = remaining >= 10 ? 1.0 : (remaining / 10).clamp(0.0, 1.0);
    if ((volume - _sleepVolume).abs() > .005) {
      _sleepVolume = volume;
      unawaited(_audio.setVolume(volume));
    }
  }

  Future<void> _sleepSheet() async {
    final state = AppScope.of(context);
    _playerCollapseTimer?.cancel();
    final choice = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SleepTimerSheet(
        palette: ReadPalette.of(state.readTheme),
        ar: state.isAr,
        active: _sleepActive,
        endOfChapter: _sleepChapterEnd != null,
        selectedMinutes: _sleepMinutes,
      ),
    );
    if (!mounted) return;
    if (choice != null && audioActive) _startSleepTimer(choice);
    _restartPlayerCollapseTimer();
  }

  // Call inside setState.
  void _stopState() {
    _clearSleepTimer();
    _manualNavigationTimer?.cancel();
    _playerCollapseTimer?.cancel();
    _playerExpanded = false;
    if (!editMode) _captureAnchor();
    audioActive = false;
    playing = false;
    listenOnly = false;
    _timer?.cancel();
    if (_audioReady) unawaited(_audio.pause());
    _playerAnim.reverse();
  }

  void _stopAudio() => setState(_stopState);

  void _finishAfterEnd() {
    if (_sleepChapterEnd != null) {
      _stopState();
      return;
    }
    _stopState();
    chunk = 0;
    _setAudioPosition(0);
  }

  void _reindex() {
    _offsets = [];
    var acc = 0;
    for (final b in blocks) {
      _offsets.add(acc);
      acc += b.isText ? b.words.length : 0;
    }
    _totalWords = acc;
  }

  int _global(int block, int word) => _offsets[block] + word;

  (int, int) _locate(int g) {
    for (var i = blocks.length - 1; i >= 0; i--) {
      if (blocks[i].isText &&
          g >= _offsets[i] &&
          g < _offsets[i] + blocks[i].words.length) {
        return (i, g - _offsets[i]);
      }
    }
    return (0, 0);
  }

  // Start, pause, or change playback speed. Word changes are driven only by
  // the actual position of the recorded audio.
  void _schedule() {
    _timer?.cancel();
    _timer = null;
    if (!_audioReady) {
      if (playing) {
        unawaited(
          _audioLoading.then((_) {
            if (!mounted) return;
            if (_audioReady) {
              if (playing && audioActive && _timer == null) _schedule();
            } else if (audioActive) {
              setState(_stopState);
            }
          }),
        );
      }
      return;
    }

    if (_appliedSpeed != speed) {
      _appliedSpeed = speed;
      unawaited(_audio.setSpeed(speed));
    }
    if (!playing || !audioActive) {
      unawaited(_audio.pause());
      return;
    }
    if (!_audio.playing) {
      unawaited(
        _audio.play().catchError((Object e) {
          debugPrint('Audio playback failed: $e');
          if (mounted && audioActive) setState(_stopState);
        }),
      );
    }
    _timer = Timer.periodic(const Duration(milliseconds: 30), (_) {
      if (!mounted || !playing || !audioActive || _seekingAudio) return;
      final seconds = _audio.position.inMicroseconds / 1000000.0;
      if (_sleepChapterEnd != null && seconds >= _sleepChapterEnd!) {
        setState(_stopState);
        return;
      }
      _audioSeconds.value = seconds.clamp(0.0, _audioDuration).toDouble();
      final next = _wordAt(seconds);
      if (next != chunk) {
        setState(() => chunk = next);
      }
      _followPage();
    });
  }

  int? _pageOfChunk(int c) {
    final g = c;
    for (var pi = 0; pi < pages.length; pi++) {
      for (final f in pages[pi]) {
        final b = blocks[f.block];
        if (!b.isText) continue;
        final gs = _global(f.block, f.start);
        final ge = _global(f.block, f.end - 1);
        if (g >= gs && g <= ge) return pi;
      }
    }
    return null;
  }

  void _markManualNavigation() {
    _manualNavigationTimer?.cancel();
    _userBrowsing = true;
    _manualNavigationAt = DateTime.now();
    if (!audioActive) return;
    if (_pageOfChunk(chunk) == pageIndex) {
      _userBrowsing = false;
      _manualNavigationAt = null;
      return;
    }
    _manualNavigationTimer = Timer(_manualGrace, () {
      if (!mounted) return;
      setState(() {
        _userBrowsing = false;
        _manualNavigationAt = null;
        if (audioActive) _returnPage = null;
      });
      _followPage();
    });
  }

  bool get _showAudioReturn {
    if (!audioActive || editMode || !_userBrowsing) return false;
    final p = _pageOfChunk(chunk);
    return p != null && p != pageIndex;
  }

  void _followPage() {
    if (!audioActive || editMode) return;
    final p = _pageOfChunk(chunk);
    if (_userBrowsing) {
      final at = _manualNavigationAt;
      if (p != pageIndex &&
          at != null &&
          DateTime.now().difference(at) < _manualGrace) {
        return;
      }
      _manualNavigationTimer?.cancel();
      _userBrowsing = false;
      _manualNavigationAt = null;
    }
    final curl = _curlKey.currentState;
    if (curl?.isBusy ?? false) return;
    if (p != null && p != pageIndex) {
      if (curl == null) {
        setState(() => pageIndex = p);
      } else {
        curl.turn(p > pageIndex, automatic: true, destination: p);
      }
    }
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _sleepRemaining.dispose();
    _chromeTimer?.cancel();
    _manualNavigationTimer?.cancel();
    _playerCollapseTimer?.cancel();
    _returnTimer?.cancel();
    _scrubPreview.dispose();
    _stopNote();
    if (_notePlayer != null) unawaited(_notePlayer!.dispose());
    _timer?.cancel();
    unawaited(_audioSub?.cancel());
    unawaited(_audio.dispose());
    _audioSeconds.dispose();
    (_playerSlide as CurvedAnimation).dispose();
    _playerAnim.dispose();
    super.dispose();
  }

  // ---------- editing ----------
  List<(int, int)> _selectedWords() {
    final sel = selection;
    if (sel == null) return [];
    final out = <(int, int)>[];
    for (var g = sel.$1; g <= sel.$2; g++) {
      out.add(_locate(g));
    }
    return out;
  }

  Set<int> _selectedBlocks() => _selectedWords().map((e) => e.$1).toSet();

  void _colorSelection(int? pen) {
    for (final (b, w) in _selectedWords()) {
      blocks[b].styles[w].marker = pen == null
          ? null
          : EditToolbar.pens[pen].withValues(alpha: 0.95);
    }
  }

  void _ensureEditSelection() {
    if (selection != null || pages.isEmpty) return;
    final current = pages[pageIndex.clamp(0, pages.length - 1)];
    for (final bodyOnly in [true, false]) {
      for (final f in current) {
        final b = blocks[f.block];
        if (!b.isText || f.end <= f.start) continue;
        if (bodyOnly &&
            (b.kind == BlockKind.chapter || b.kind == BlockKind.title))
          continue;
        final start = _global(f.block, f.start);
        final end = _global(f.block, (f.start + 2).clamp(f.start, f.end - 1));
        selection = (start, end);
        _selectionAnchor = start;
        _autoSelection = true;
        _selectionExtended = false;
        return;
      }
    }
  }

  void _editPage(int delta) {
    setState(() {
      pageIndex = (pageIndex + delta).clamp(0, pages.length - 1);
      _editAnchor = null;
      _resizeAnchor = null;
      selection = null;
      markerPen = null;
    });
  }

  void _rememberEditPosition() {
    if (selection != null) {
      _editAnchor = _locate(selection!.$1);
    }
  }

  void _onEditWordTap(int g) {
    setState(() {
      if (selection == null || _autoSelection) {
        selection = (g, g);
        _selectionAnchor = g;
      } else if (selection!.$1 == g && selection!.$2 == g) {
        selection = null;
        _selectionAnchor = null;
      } else if (_selectionExtended) {
        selection = (g, g);
        _selectionAnchor = g;
        _selectionExtended = false;
        markerPen = null;
      } else {
        final anchor = _selectionAnchor ?? selection!.$1;
        selection = (anchor < g ? anchor : g, anchor < g ? g : anchor);
        _selectionExtended = true;
      }
      _autoSelection = false;
      if (markerPen != null && selection != null) _colorSelection(markerPen);
    });
  }

  void _onEditSelect(int start, int end) {
    setState(() {
      selection = (start, end);
      _selectionAnchor = start;
      _selectionExtended = true;
      _autoSelection = false;
      if (markerPen != null) _colorSelection(markerPen);
    });
  }

  void _onWordTap(int block, int word) {
    if (!editMode) _setChrome(!showChrome);
  }

  Future<void> _pickAudioNote() async {
    _ensureEditSelection();
    if (selection == null) return;
    final end = _locate(selection!.$2);
    final target = blocks[end.$1].styles[end.$2];
    final ar = AppScope.of(context).isAr;
    final p = ReadPalette.of(AppScope.of(context).readTheme);
    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: p.chrome,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                ar ? 'إضافة ملاحظة صوتية' : 'Add audio note',
                style: TextStyle(
                  color: p.chromeText,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: p.rule),
                ),
                leading: Icon(Icons.audio_file_rounded, color: p.chromeText),
                title: Text(
                  'alice_sample_note.mp3',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(color: p.chromeText),
                ),
                subtitle: Text(
                  ar
                      ? 'ملف صوتي تجريبي · 5 ثوانٍ'
                      : 'Sample audio file · 5 seconds',
                  style: TextStyle(color: p.muted),
                ),
                onTap: () => Navigator.of(sheet).pop('alice_sample_note.mp3'),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      target.audioNote = chosen;
      _invalidateLayout();
      _rememberEditPosition();
    });
    await _playNote(chosen);
  }

  Future<void> _playNote(String note) async {
    try {
      if (playing) {
        setState(() => playing = false);
        _schedule();
      }
      final player = _notePlayer ??= AudioPlayer();
      _noteTimer?.cancel();
      await player.stop();
      await player.setAsset(
        'assets/audio/alice_chapter1.mp3',
        initialPosition: const Duration(milliseconds: 3710),
      );
      if (!mounted) return;
      unawaited(player.play());
      _noteTimer = Timer(const Duration(seconds: 5), () {
        unawaited(player.stop());
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppScope.of(context).isAr
                ? 'تشغيل الملاحظة الصوتية…'
                : 'Playing audio note…',
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      debugPrint('Audio note failed: $e');
    }
  }

  void _stopNote() {
    _noteTimer?.cancel();
    if (_notePlayer != null) unawaited(_notePlayer!.stop());
  }

  void _apply(FmtAction a) {
    _invalidateLayout();
    if (a == FmtAction.addAudio) {
      unawaited(_pickAudioNote());
      return;
    }
    _ensureEditSelection();
    _rememberEditPosition();
    final words = _selectedWords();
    final bl = _selectedBlocks();
    void toggle(
      bool Function(WordStyle) get,
      void Function(WordStyle, bool) set,
    ) {
      if (words.isEmpty) return;
      final all = words.every((e) => get(blocks[e.$1].styles[e.$2]));
      for (final e in words) {
        set(blocks[e.$1].styles[e.$2], !all);
      }
    }

    setState(() {
      switch (a) {
        case FmtAction.bold:
          toggle((w) => w.bold, (w, v) => w.bold = v);
        case FmtAction.italic:
          toggle((w) => w.italic, (w, v) => w.italic = v);
        case FmtAction.underline:
          toggle((w) => w.underline, (w, v) => w.underline = v);
        case FmtAction.strike:
          toggle((w) => w.strike, (w, v) => w.strike = v);
        case FmtAction.textColor:
          for (final e in words) {
            final st = blocks[e.$1].styles[e.$2];
            st.marker = st.marker == null
                ? const Color(0xFFF2B84B).withValues(alpha: 0.6)
                : null;
          }
        case FmtAction.title:
          for (final b in bl) {
            blocks[b].kind = BlockKind.title;
          }
        case FmtAction.subtitle:
          for (final b in bl) {
            blocks[b].kind = BlockKind.subtitle;
          }
        case FmtAction.content:
          for (final b in bl) {
            blocks[b].kind = BlockKind.content;
          }
        case FmtAction.small:
          for (final b in bl) {
            blocks[b].kind = BlockKind.small;
          }
        case FmtAction.bullet:
          for (final b in bl) {
            blocks[b].list = blocks[b].list == ListKind.bullet
                ? ListKind.none
                : ListKind.bullet;
          }
        case FmtAction.numbered:
          for (final b in bl) {
            blocks[b].list = blocks[b].list == ListKind.numbered
                ? ListKind.none
                : ListKind.numbered;
          }
        case FmtAction.alignLeft:
          for (final b in bl) {
            blocks[b].align = TextAlign.left;
          }
        case FmtAction.alignCenter:
          for (final b in bl) {
            blocks[b].align = TextAlign.center;
          }
        case FmtAction.alignRight:
          for (final b in bl) {
            blocks[b].align = TextAlign.right;
          }
        case FmtAction.alignJustify:
          for (final b in bl) {
            blocks[b].align = TextAlign.justify;
          }
        case FmtAction.indentIn:
          for (final b in bl) {
            blocks[b].indent = (blocks[b].indent + 1).clamp(0, 4);
          }
        case FmtAction.indentOut:
          for (final b in bl) {
            blocks[b].indent = (blocks[b].indent - 1).clamp(0, 4);
          }
        case FmtAction.addAudio:
          break;
        case FmtAction.addPicture:
        case FmtAction.addTask:
          final at = bl.isEmpty ? null : bl.last;
          final image = a == FmtAction.addPicture;
          final inserted = Block(
            kind: image ? BlockKind.image : BlockKind.task,
            audioLabel: image ? null : 'Task: summarize this paragraph',
          );
          final position = at == null ? blocks.length : at + 1;
          blocks.insert(position, inserted);
          _editAnchor = (position, 0);
          _reindex();
          selection = null;
          markerPen = null;
      }
    });
  }

  void _measured(double oldValue, double value, void Function(double) save) {
    if (!mounted || (oldValue - value).abs() < .5) return;
    setState(() => save(value));
  }

  // ---------- immersive chrome and quick navigation ----------
  void _restartChromeTimer() {
    _chromeTimer?.cancel();
    if (!showChrome || editMode || _chromePointers.isNotEmpty) return;
    _chromeTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      if (_scrubPreview.value != null ||
          ModalRoute.of(context)?.isCurrent == false) {
        _restartChromeTimer();
        return;
      }
      setState(() => showChrome = false);
    });
  }

  void _setChrome(bool visible) {
    setState(() => showChrome = visible);
    _restartChromeTimer();
  }

  void _invalidateLayout() {
    _layoutRevision++;
    _savedLayouts.remove(widget.book.id);
  }

  List<List<Fragment>> _paginated(ReaderMetrics metrics) {
    _lastMetrics = metrics;
    final key = (metrics.pageSize, metrics.fontSize, _layoutRevision);
    if (_layoutPages == null || _layoutKey != key) {
      final saved = _savedLayouts[widget.book.id];
      if (_layoutPages == null &&
          _layoutRevision == 0 &&
          saved != null &&
          saved.$1 == metrics.pageSize &&
          saved.$2 == metrics.fontSize) {
        _layoutPages = saved.$3;
      } else {
        _layoutPages = paginate(blocks, metrics);
      }
      _savedLayouts.remove(widget.book.id);
      if (_savedLayouts.length >= 6) {
        _savedLayouts.remove(_savedLayouts.keys.first);
      }
      _savedLayouts[widget.book.id] = (
        metrics.pageSize,
        metrics.fontSize,
        _layoutPages!,
      );
      _layoutKey = key;
    }
    return _layoutPages!;
  }

  (List<NavPage>, List<int>) _navigationData() {
    final metrics = _lastMetrics;
    if (metrics != null) pages = _paginated(metrics);
    final chapterNames = <String>[];
    final chapterStarts = <bool>[];
    var chapter = 'I · Down the Rabbit-Hole';
    for (final b in blocks) {
      if (b.chapterName != null) chapter = b.chapterName!;
      chapterNames.add(chapter);
      chapterStarts.add(b.chapterName != null);
    }
    final result = <NavPage>[];
    final ticks = <int>[];
    String? image;
    for (var pi = 0; pi < pages.length; pi++) {
      final fs = pages[pi];
      var preview = '';
      for (final f in fs) {
        final b = blocks[f.block];
        if (b.kind == BlockKind.image) image = inlineImages[b.imageIndex].path;
        if (b.isText &&
            preview.isEmpty &&
            b.kind != BlockKind.chapter &&
            b.kind != BlockKind.title) {
          preview = b.words.sublist(f.start, f.end).take(24).join(' ');
        }
      }
      if (preview.isEmpty) {
        for (final f in fs) {
          if (blocks[f.block].isText) {
            preview = blocks[f.block].text;
            break;
          }
        }
      }
      String? pageImage;
      for (final f in fs) {
        if (blocks[f.block].kind == BlockKind.image) {
          pageImage = inlineImages[blocks[f.block].imageIndex].path;
          break;
        }
      }
      final starts = fs.where((f) => chapterStarts[f.block]).toList();
      if (pi == 0 || starts.isNotEmpty) ticks.add(pi);
      final representative = fs.isEmpty
          ? -1
          : (starts.isNotEmpty ? starts.first.block : fs.first.block);
      result.add(
        NavPage(
          chapter: representative < 0 ? chapter : chapterNames[representative],
          preview: preview,
          image: pageImage ?? image,
        ),
      );
    }
    return (result, ticks);
  }

  void _moveDirectly(int target) {
    _curlKey.currentState?.cancelForJump();
    pageIndex = target.clamp(0, pages.length - 1);
    _resizeAnchor = null;
    _editAnchor = null;
    _jumpGeneration++;
    _markManualNavigation();
    if (editMode) {
      selection = null;
      markerPen = null;
    }
  }

  void _jumpTo(int target) {
    if (pages.isEmpty ||
        target < 0 ||
        target >= pages.length ||
        target == pageIndex)
      return;
    setState(() {
      _returnPage ??= pageIndex;
      _moveDirectly(target);
    });
    _returnTimer?.cancel();
    _returnTimer = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _returnPage = null);
    });
    _restartChromeTimer();
  }

  void _returnFromJump() {
    if (_showAudioReturn) {
      _returnTimer?.cancel();
      _manualNavigationTimer?.cancel();
      setState(() {
        _userBrowsing = false;
        _manualNavigationAt = null;
        _returnPage = null;
      });
      _followPage();
      return;
    }
    final previous = _returnPage;
    if (previous == null) return;
    _returnTimer?.cancel();
    setState(() {
      _moveDirectly(previous);
      _returnPage = null;
    });
  }

  Future<void> _goToPage() async {
    final state = AppScope.of(context);
    final target = await showDialog<int>(
      context: context,
      builder: (_) => GoToPageDialog(
        current: pageIndex,
        total: pages.length,
        palette: ReadPalette.of(state.readTheme),
        ar: state.isAr,
      ),
    );
    if (!mounted) return;
    if (target != null) _jumpTo(target);
    _restartChromeTimer();
  }

  // ---------- sheets ----------
  Future<void> _replaceImage(Block block) async {
    final chosen = await showReplaceImageSheet(context, block.imageIndex);
    if (chosen != null && mounted) {
      setState(() => block.imageIndex = chosen);
    }
  }

  void _displaySheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => const _DisplaySheet(),
    );
  }

  void _speedSheet() {
    final state = AppScope.of(context);
    final p = ReadPalette.of(state.readTheme);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(
        builder: (context, setSheet) {
          final accent = ReaderAccent.of(context);
          const speeds = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
          return Container(
            margin: const EdgeInsets.all(10),
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
            decoration: BoxDecoration(
              color: p.chrome,
              borderRadius: BorderRadius.circular(26),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  S.of(state).speed,
                  style: TextStyle(
                    color: p.chromeText,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final sp in speeds)
                      ChoiceChip(
                        label: Text('${sp}x', textDirection: TextDirection.ltr),
                        selected: speed == sp,
                        onSelected: (_) {
                          setState(() => speed = sp);
                          _schedule();
                          setSheet(() {});
                        },
                        selectedColor: accent,
                        checkmarkColor: ReaderAccent.on(accent),
                        labelStyle: TextStyle(
                          color: speed == sp
                              ? ReaderAccent.on(accent)
                              : p.chromeText,
                          fontWeight: FontWeight.w700,
                        ),
                        backgroundColor: p.page,
                        side: BorderSide(color: p.rule),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _contentsSheet() {
    final state = AppScope.of(context);
    final p = ReadPalette.of(state.readTheme);
    final s = S.of(state);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        margin: const EdgeInsets.all(10),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
        decoration: BoxDecoration(
          color: p.chrome,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.contents,
              style: TextStyle(
                color: p.chromeText,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            for (final chapter in blocks.where((b) => b.chapterName != null))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  chapter.chapterName!,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontFamily: T.bookFont,
                    color: p.chromeText,
                    fontSize: 16,
                  ),
                ),
                trailing: Text(
                  '${pages.indexWhere((pg) => pg.any((f) => identical(blocks[f.block], chapter))) + 1}',
                  style: TextStyle(color: p.muted),
                ),
                onTap: () {
                  Navigator.pop(context);
                  final target = pages.indexWhere(
                    (pg) => pg.any((f) => identical(blocks[f.block], chapter)),
                  );
                  if (target >= 0) _jumpTo(target);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S.of(state);
    final palette = ReadPalette.of(state.readTheme);
    final chosenHighlight = highlightColors[state.highlightIndex].color;
    final hl = readingHighlightColor(
      chosen: chosenHighlight,
      page: palette.page,
      isDark: palette.isDark,
    );

    final baseTheme = Theme.of(context);
    final readerAccent = ReaderAccent.of(context);
    return Theme(
      data: baseTheme.copyWith(
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: readerAccent,
          selectionColor: readerAccent.withValues(alpha: .4),
          selectionHandleColor: readerAccent,
        ),
      ),
      child: Scaffold(
        backgroundColor: palette.page,
        body: Directionality(
          textDirection: Directionality.of(context),
          child: LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth >= 760;
              final topPad = MediaQuery.paddingOf(context).top;
              final bottomPad = MediaQuery.paddingOf(context).bottom;

              final reader = AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                color: palette.page,
                child: Column(
                  children: [
                    SizedBox(height: topPad),
                    if (editMode)
                      _TopBar(
                        palette: palette,
                        // The preview displays the same Alice sample chapter for every book.
                        title: 'Alice in Wonderland',
                        editMode: editMode,
                        s: s,
                        onBack: () {
                          if (editMode) {
                            setState(() {
                              _editAnchor = null;
                              _resizeAnchor = null;
                              editMode = false;
                              selection = null;
                              showChrome = false;
                            });
                          } else {
                            Navigator.of(context).maybePop();
                          }
                        },
                        onContents: _contentsSheet,
                        onDisplay: _displaySheet,
                        audioPlaying: audioActive && playing,
                        audioActive: audioActive,
                        onAudio: () {
                          if (!audioActive) {
                            _startAudio();
                          } else {
                            setState(() {
                              playing = !playing;
                              if (!showChrome) {
                                _captureAnchor();
                                showChrome = true;
                                _playerAnim.forward();
                              }
                            });
                            _schedule();
                          }
                        },
                        onEdit: () => setState(() {
                          _captureAnchor();
                          editMode = !editMode;
                          _editAnchor = null;
                          selection = null;
                          markerPen = null;
                          showChrome = false;
                          if (editMode && audioActive) _stopState();
                          _schedule();
                        }),
                      ),
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.fromLTRB(
                                      wide ? 40 : 0,
                                      editMode ? 6 : 0,
                                      wide ? 40 : 0,
                                      0,
                                    ),
                                    child: Center(
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 680,
                                        ),
                                        child: LayoutBuilder(
                                          builder: (context, pb) {
                                            final size = Size(
                                              pb.maxWidth,
                                              pb.maxHeight,
                                            );
                                            final metrics = ReaderMetrics(
                                              pageSize: size,
                                              fontSize: state.fontSize,
                                              palette: palette,
                                            );
                                            final previousPages = pages;
                                            pages = _paginated(metrics);
                                            if (!identical(
                                                  previousPages,
                                                  pages,
                                                ) &&
                                                !_navRefreshPending) {
                                              _navRefreshPending = true;
                                              WidgetsBinding.instance
                                                  .addPostFrameCallback((_) {
                                                    _navRefreshPending = false;
                                                    if (mounted)
                                                      setState(() {});
                                                  });
                                            }
                                            final anchor =
                                                editMode && _editAnchor != null
                                                ? _editAnchor
                                                : _resizeAnchor;
                                            if (anchor != null) {
                                              for (
                                                var pi = 0;
                                                pi < pages.length;
                                                pi++
                                              ) {
                                                final hit = pages[pi].any(
                                                  (f) =>
                                                      f.block == anchor.$1 &&
                                                      (f.block >=
                                                              blocks.length ||
                                                          !blocks[f.block]
                                                              .isText ||
                                                          (anchor.$2 >=
                                                                  f.start &&
                                                              anchor.$2 <
                                                                  f.end)),
                                                );
                                                if (hit) {
                                                  pageIndex = pi;
                                                  break;
                                                }
                                              }
                                            }
                                            if (pageIndex >= pages.length)
                                              pageIndex = pages.length - 1;
                                            final ctx = ReaderPaintContext(
                                              metrics: metrics,
                                              palette: palette,
                                              highlight: hl,
                                              activeChunk:
                                                  (editMode || !audioActive)
                                                  ? null
                                                  : chunk,
                                              selection: editMode
                                                  ? selection
                                                  : null,
                                              editMode: editMode,
                                              globalWord: _global,
                                              onWordTap: _onWordTap,
                                              onReplaceImage: _replaceImage,
                                              showImageControls:
                                                  showChrome || editMode,
                                              onContentTap: (position) =>
                                                  _curlKey.currentState
                                                      ?.handleContentTap(
                                                        position,
                                                      ),
                                              onEditWord: _onEditWordTap,
                                              onEditSelect: _onEditSelect,
                                              onPlayNote: (note) =>
                                                  unawaited(_playNote(note)),
                                              onToggleTask: (_) =>
                                                  setState(() {}),
                                              blocks: blocks,
                                            );
                                            final bottomOverlay =
                                                (audioActive
                                                    ? (_playerExpanded
                                                          ? _fullPlayerHeight
                                                          : _miniPlayerHeight)
                                                    : 0.0) +
                                                (showChrome &&
                                                        !(audioActive &&
                                                            _playerExpanded)
                                                    ? _scrubberHeight
                                                    : 0.0) +
                                                ((_returnPage != null ||
                                                        _showAudioReturn)
                                                    ? _returnChipHeight
                                                    : 0.0);
                                            final playerInset =
                                                !editMode && bottomOverlay > 0
                                                ? bottomOverlay + 8
                                                : 0.0;
                                            final highlightTimeline =
                                                HighlightTimeline(
                                                  starts: _wordStarts,
                                                  ends: _wordEnds,
                                                  position: () {
                                                    if (_seekingAudio ||
                                                        !_audioReady) {
                                                      return _audioSeconds
                                                          .value;
                                                    }
                                                    return _audio
                                                            .position
                                                            .inMicroseconds /
                                                        1000000.0;
                                                  },
                                                  seekGeneration:
                                                      _seekGeneration,
                                                );
                                            final widgets = [
                                              for (
                                                var pi = 0;
                                                pi < pages.length;
                                                pi++
                                              )
                                                PlayerScrollPage(
                                                  key: ValueKey(
                                                    'player-scroll-$pi',
                                                  ),
                                                  color: palette.page,
                                                  active: pi == pageIndex,
                                                  pageNumber: pi,
                                                  inset: playerInset,
                                                  topInset:
                                                      showChrome && !editMode
                                                      ? _topBarHeight
                                                      : 0.0,
                                                  child: _PageSheet(
                                                    playing: playing,
                                                    highlightTimeline:
                                                        highlightTimeline,
                                                    onPageNumber: _goToPage,
                                                    palette: palette,
                                                    fragments: pages[pi],
                                                    ctx: ctx,
                                                    blocks: blocks,
                                                    pageNumber: pi + 1,
                                                    listenOnly:
                                                        listenOnly && !editMode,
                                                  ),
                                                ),
                                            ];
                                            return TweenAnimationBuilder<
                                              double
                                            >(
                                              key: ValueKey(_jumpGeneration),
                                              tween: Tween<double>(
                                                begin: _jumpGeneration == 0
                                                    ? 1.0
                                                    : 0.0,
                                                end: 1.0,
                                              ),
                                              duration: const Duration(
                                                milliseconds: 240,
                                              ),
                                              builder:
                                                  (context, value, child) =>
                                                      Opacity(
                                                        opacity: value,
                                                        child: child,
                                                      ),
                                              child: PageCurlView(
                                                key: _curlKey,
                                                pages: widgets,
                                                index: pageIndex,
                                                backColor: palette.backPage,
                                                radius: 0,
                                                enabled: !editMode,
                                                onIndexChanged: (i) => setState(
                                                  () {
                                                    pageIndex = i;
                                                    _resizeAnchor = null;
                                                    final automatic =
                                                        _curlKey
                                                            .currentState
                                                            ?.automaticTurn ??
                                                        false;
                                                    if (!automatic) {
                                                      _markManualNavigation();
                                                    } else {
                                                      WidgetsBinding.instance
                                                          .addPostFrameCallback(
                                                            (_) {
                                                              if (mounted) {
                                                                _followPage();
                                                              }
                                                            },
                                                          );
                                                    }
                                                  },
                                                ),
                                                onTapCenter: () {
                                                  if (!editMode)
                                                    _setChrome(!showChrome);
                                                },
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (editMode)
                      Padding(
                        padding: EdgeInsets.only(bottom: bottomPad),
                        child: _toolbar(s, Axis.horizontal),
                      ),
                    if (!editMode) SizedBox(height: bottomPad),
                  ],
                ),
              );
              final navigation = pages.isEmpty
                  ? (const <NavPage>[], const <int>[])
                  : _navigationData();
              final chrome = showChrome && !editMode;
              return Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (e) {
                  _chromePointers.add(e.pointer);
                  _chromeTimer?.cancel();
                  _restartPlayerCollapseTimer();
                },
                onPointerMove: (e) {
                  if (_playerExpanded) _restartPlayerCollapseTimer();
                },
                onPointerUp: (e) {
                  _chromePointers.remove(e.pointer);
                  _restartChromeTimer();
                  _restartPlayerCollapseTimer();
                },
                onPointerCancel: (e) {
                  _chromePointers.remove(e.pointer);
                  _restartChromeTimer();
                  _restartPlayerCollapseTimer();
                },
                child: Stack(
                  children: [
                    Positioned.fill(child: reader),
                    if (!editMode)
                      Positioned(
                        top: topPad,
                        left: 0,
                        right: 0,
                        child: _chromeTransition(
                          visible: chrome,
                          offset: const Offset(0, -1),
                          child: MeasureSize(
                            onChange: (size) => _measured(
                              _topBarHeight,
                              size.height,
                              (v) => _topBarHeight = v,
                            ),
                            child: Material(
                              color: palette.page.withValues(alpha: .97),
                              elevation: 3,
                              child: _TopBar(
                                palette: palette,
                                // The preview displays the same Alice sample chapter for every book.
                                title: 'Alice in Wonderland',
                                editMode: editMode,
                                s: s,
                                onBack: () {
                                  if (editMode) {
                                    setState(() {
                                      _editAnchor = null;
                                      _resizeAnchor = null;
                                      editMode = false;
                                      selection = null;
                                      showChrome = false;
                                    });
                                  } else {
                                    Navigator.of(context).maybePop();
                                  }
                                },
                                onContents: _contentsSheet,
                                onDisplay: _displaySheet,
                                audioPlaying: audioActive && playing,
                                audioActive: audioActive,
                                onAudio: () {
                                  if (!audioActive) {
                                    _startAudio();
                                  } else {
                                    setState(() {
                                      playing = !playing;
                                      if (!showChrome) {
                                        _captureAnchor();
                                        showChrome = true;
                                        _playerAnim.forward();
                                      }
                                    });
                                    _schedule();
                                  }
                                },
                                onEdit: () => setState(() {
                                  _captureAnchor();
                                  editMode = !editMode;
                                  _editAnchor = null;
                                  selection = null;
                                  markerPen = null;
                                  showChrome = false;
                                  if (editMode && audioActive) _stopState();
                                  _schedule();
                                }),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (!editMode)
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: Padding(
                          padding: EdgeInsets.only(bottom: bottomPad),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_returnPage != null || _showAudioReturn)
                                MeasureSize(
                                  onChange: (size) => _measured(
                                    _returnChipHeight,
                                    size.height,
                                    (v) => _returnChipHeight = v,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Material(
                                      color: palette.chrome,
                                      elevation: 3,
                                      shape: StadiumBorder(
                                        side: BorderSide(color: palette.rule),
                                      ),
                                      child: InkWell(
                                        key: const ValueKey('return-to-page'),
                                        customBorder: const StadiumBorder(),
                                        onTap: _returnFromJump,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 9,
                                          ),
                                          child: Text(
                                            _showAudioReturn
                                                ? (state.isAr
                                                      ? 'ارجع لمكان الصوت'
                                                      : 'Back to audio')
                                                : state.isAr
                                                ? 'رجوع للصفحة ${_returnPage! + 1}'
                                                : 'Back to page ${_returnPage! + 1}',
                                            style: TextStyle(
                                              color: palette.chromeText,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),

                              ValueListenableBuilder<int?>(
                                valueListenable: _scrubPreview,
                                builder: (context, preview, _) {
                                  if (preview == null || pages.isEmpty)
                                    return const SizedBox.shrink();
                                  final f = pages.length <= 1
                                      ? 0.0
                                      : preview / (pages.length - 1);
                                  return Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      0,
                                      12,
                                      10,
                                    ),
                                    child: Align(
                                      alignment: Alignment(f * 2 - 1, 0),
                                      child: IgnorePointer(
                                        child: PagePreviewBubble(
                                          index: preview,
                                          pages: navigation.$1,
                                          palette: palette,
                                          ar: state.isAr,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                              AnimatedSwitcher(
                                duration:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 220),
                                transitionBuilder: (child, anim) =>
                                    FadeTransition(
                                      opacity: anim,
                                      child: SizeTransition(
                                        sizeFactor: anim,
                                        alignment: Alignment.bottomCenter,
                                        child: child,
                                      ),
                                    ),
                                child: audioActive && _playerExpanded
                                    ? const SizedBox(
                                        key: ValueKey('scrubber-hidden'),
                                        width: double.infinity,
                                      )
                                    : KeyedSubtree(
                                        key: const ValueKey('scrubber-visible'),
                                        child: _chromeTransition(
                                          visible: chrome,
                                          offset: const Offset(0, 1),
                                          child: MeasureSize(
                                            onChange: (size) => _measured(
                                              _scrubberHeight,
                                              size.height,
                                              (v) => _scrubberHeight = v,
                                            ),
                                            child: PageScrubber(
                                              index: pageIndex,
                                              pages: navigation.$1,
                                              chapters: navigation.$2,
                                              palette: palette,
                                              ar: state.isAr,
                                              onJump: _jumpTo,
                                              onGoTo: _goToPage,
                                              onPreview: (v) =>
                                                  _scrubPreview.value = v,
                                            ),
                                          ),
                                        ),
                                      ),
                              ),
                              AnimatedBuilder(
                                animation: _audioSeconds,
                                builder: (context, _) => AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 260),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  transitionBuilder: (child, anim) =>
                                      FadeTransition(
                                        opacity: anim,
                                        child: SizeTransition(
                                          sizeFactor: anim,
                                          alignment: Alignment.bottomCenter,
                                          child: child,
                                        ),
                                      ),
                                  child: !audioActive
                                      ? const SizedBox.shrink(
                                          key: ValueKey('audio-hidden'),
                                        )
                                      : _playerExpanded
                                      ? MeasureSize(
                                          key: const ValueKey('audio-full'),
                                          onChange: (size) => _measured(
                                            _fullPlayerHeight,
                                            size.height,
                                            (v) => _fullPlayerHeight = v,
                                          ),
                                          child: _fullPlayer(palette, s),
                                        )
                                      : MeasureSize(
                                          key: const ValueKey('audio-mini'),
                                          onChange: (size) => _measured(
                                            _miniPlayerHeight,
                                            size.height,
                                            (v) => _miniPlayerHeight = v,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.only(
                                              top: 4,
                                              bottom: 12,
                                            ),
                                            child: _miniPlayer(
                                              palette,
                                              state.isAr,
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _chromeTransition({
    required bool visible,
    required Offset offset,
    required Widget child,
  }) {
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeSemantics(
        excluding: !visible,
        child: AnimatedSlide(
          offset: visible ? Offset.zero : offset,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _miniPlayer(ReadPalette p, bool ar) {
    final accent = ReaderAccent.of(context);
    final progress = (_audioSeconds.value / _audioDuration).clamp(0.0, 1.0);
    final fg = p.isDark ? const Color(0xFF1B1B1D) : Colors.white;
    return Material(
      key: const ValueKey('reader-mini-player'),
      color: (p.isDark ? const Color(0xFFE6E1D8) : const Color(0xFF2B2118))
          .withValues(alpha: .94),
      elevation: 4,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          height: 42,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: const ValueKey('mini-player-play'),
                tooltip: playing
                    ? (ar ? 'إيقاف مؤقت' : 'Pause')
                    : (ar ? 'تشغيل' : 'Play'),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 44,
                  height: 42,
                ),
                onPressed: () {
                  setState(() => playing = !playing);
                  _schedule();
                },
                icon: Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: fg,
                  size: 23,
                ),
              ),
              Semantics(
                button: true,
                label: ar ? 'توسيع مشغل الصوت' : 'Expand audio player',
                child: InkWell(
                  key: const ValueKey('mini-player-expand'),
                  onTap: () => _setPlayerExpanded(true),
                  child: SizedBox(
                    width: 42,
                    height: 42,
                    child: Center(
                      child: SizedBox(
                        width: 25,
                        height: 25,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox.expand(
                              child: CircularProgressIndicator(
                                value: progress,
                                strokeWidth: 2.3,
                                color: accent,
                                backgroundColor: fg.withValues(alpha: .2),
                              ),
                            ),
                            Icon(Icons.headphones_rounded, size: 13, color: fg),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              ValueListenableBuilder<double?>(
                valueListenable: _sleepRemaining,
                builder: (context, remaining, _) => remaining == null
                    ? const SizedBox(width: 2)
                    : Padding(
                        padding: const EdgeInsetsDirectional.only(
                          end: 10,
                          start: 0,
                        ).resolve(TextDirection.ltr),
                        child: Icon(
                          Icons.bedtime_rounded,
                          size: 13,
                          color: fg,
                          semanticLabel: ar
                              ? 'مؤقت النوم مفعّل'
                              : 'Sleep timer active',
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fullPlayer(ReadPalette palette, S s) {
    final player = _Player(
      palette: palette,
      s: s,
      book: widget.book,
      playing: playing,
      speed: speed,
      progress: (_audioSeconds.value / _audioDuration).clamp(0.0, 1.0),
      audioDuration: _audioDuration,
      pageLabel: '${pageIndex + 1} / ${pages.length}',
      listenOnly: listenOnly,
      onPlay: () {
        setState(() => playing = !playing);
        _schedule();
      },
      onBack: () => _seek(_audioSeconds.value - 10),
      onForward: () => _seek(_audioSeconds.value + 10, skipEnd: true),
      onSpeed: _speedSheet,
      onSeek: (v) => _seek(v * _audioDuration),
      onListenOnly: () => setState(() => listenOnly = !listenOnly),
      onSleep: _sleepSheet,
      sleepRemaining: _sleepRemaining,
      onClose: _stopAudio,
      bottomPad: 0,
      onCollapse: () => _setPlayerExpanded(false),
    );
    return player;
  }

  Widget _toolbar(S s, Axis axis) {
    Block? selBlock;
    WordStyle? selStyle;
    if (selection != null) {
      final (b, w) = _locate(selection!.$1);
      selBlock = blocks[b];
      selStyle = blocks[b].styles[w];
    }
    final kind = switch (selBlock?.kind) {
      BlockKind.title || BlockKind.chapter => BlockKindLabel.title,
      BlockKind.subtitle => BlockKindLabel.subtitle,
      BlockKind.small => BlockKindLabel.small,
      BlockKind.content => BlockKindLabel.content,
      _ => BlockKindLabel.other,
    };
    return EditToolbar(
      strings: s,
      axis: axis,
      onAction: _apply,
      onMarker: (i) {
        setState(() {
          _ensureEditSelection();
          _colorSelection(i);
          markerPen = i;
        });
      },
      hasSelection: selection != null,
      pageLabel: '${pageIndex + 1} / ${pages.length}',
      onPrevious: pageIndex > 0 ? () => _editPage(-1) : null,
      onNext: pageIndex < pages.length - 1 ? () => _editPage(1) : null,
      markerIndex: markerPen,
      activeKind: kind,
      bold: selStyle?.bold ?? false,
      italic: selStyle?.italic ?? false,
      underline: selStyle?.underline ?? false,
      strike: selStyle?.strike ?? false,
      align: selBlock?.align,
      list: switch (selBlock?.list) {
        ListKind.bullet => 1,
        ListKind.numbered => 2,
        _ => 0,
      },
    );
  }
}

class _PageSheet extends StatelessWidget {
  const _PageSheet({
    required this.playing,
    required this.highlightTimeline,
    required this.palette,
    required this.fragments,
    required this.ctx,
    required this.blocks,
    required this.pageNumber,
    required this.listenOnly,
    required this.onPageNumber,
  });
  final bool playing;
  final HighlightTimeline highlightTimeline;
  final ReadPalette palette;
  final List<Fragment> fragments;
  final ReaderPaintContext ctx;
  final List<Block> blocks;
  final int pageNumber;
  final VoidCallback onPageNumber;
  final bool listenOnly;

  int _numberFor(int block) {
    var n = 0;
    for (var i = block; i >= 0; i--) {
      if (blocks[i].list == ListKind.numbered) {
        n++;
      } else {
        break;
      }
    }
    return n == 0 ? 1 : n;
  }

  @override
  Widget build(BuildContext context) {
    return EditSelectionArea(
      enabled: ctx.editMode && ctx.onEditWord != null,
      onWordTap: (g) => ctx.onEditWord?.call(g),
      onSelect: (a, b) => ctx.onEditSelect?.call(a, b),
      child: Container(
        color: palette.page,
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  ReaderMetrics.padH,
                  ReaderMetrics.padTop,
                  ReaderMetrics.padH,
                  ReaderMetrics.padBottom,
                ),
                child: ClipRect(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 250),
                    opacity: listenOnly ? 0.0 : 1.0,
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      minHeight: 0,
                      maxHeight: double.infinity,
                      child: LiquidHighlightPage(
                        playing: playing,
                        enabled: ctx.activeChunk != null,
                        timeline: highlightTimeline,
                        activeWord: ctx.activeChunk,
                        color: ctx.highlight,
                        pageColor: palette.page,
                        textColor: palette.text,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final f in fragments)
                              FragmentView(
                                fragment: f,
                                ctx: ctx,
                                number: _numberFor(f.block),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (listenOnly)
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.headphones_rounded,
                      size: 64,
                      color: palette.muted,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Listen only',
                      style: TextStyle(
                        color: palette.muted,
                        fontFamily: T.bookFont,
                        fontSize: 18,
                      ),
                    ),
                  ],
                ),
              ),
            Positioned(
              right: 14,
              bottom: 0,
              child: Semantics(
                button: true,
                label: AppScope.of(context).isAr
                    ? 'انتقل إلى صفحة'
                    : 'Go to page',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onPageNumber,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 40),
                    height: 38,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      '$pageNumber',
                      style: TextStyle(
                        fontFamily: T.bookFont,
                        color: palette.muted,
                        fontSize: 12,
                      ),
                    ),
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

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.palette,
    required this.title,
    required this.editMode,
    required this.s,
    required this.onBack,
    required this.onContents,
    required this.onDisplay,
    required this.onEdit,
    required this.onAudio,
    required this.audioActive,
    required this.audioPlaying,
  });
  final ReadPalette palette;
  final String title;
  final bool editMode;
  final S s;
  final VoidCallback onBack;
  final VoidCallback onContents;
  final VoidCallback onDisplay;
  final VoidCallback onEdit;
  final VoidCallback onAudio;
  final bool audioActive;
  final bool audioPlaying;

  @override
  Widget build(BuildContext context) {
    final accent = ReaderAccent.of(context);
    final c = palette.text;
    final compact = IconButton.styleFrom(
      minimumSize: const Size(44, 44),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      fixedSize: const Size(44, 44),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 2),
      child: Row(
        children: [
          IconButton(
            style: compact,
            onPressed: onBack,
            tooltip: editMode ? s.editDone : null,
            icon: Icon(
              editMode ? Icons.check_rounded : Icons.arrow_back_rounded,
              color: editMode ? accent : c,
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  editMode ? s.editText : title.toUpperCase(),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: editMode ? null : TextDirection.ltr,
                  style: TextStyle(
                    color: c,
                    fontSize: 13.5,
                    letterSpacing: editMode ? 0 : 1.4,
                    fontWeight: FontWeight.w700,
                    fontFamily: editMode ? T.uiFont : T.latinUi,
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            style: compact,
            onPressed: onContents,
            tooltip: s.contents,
            icon: Icon(Icons.format_list_bulleted_rounded, color: c),
          ),
          IconButton(
            style: compact,
            onPressed: onDisplay,
            tooltip: s.display,
            icon: Text(
              'Aa',
              style: TextStyle(
                color: c,
                fontFamily: T.bookFont,
                fontSize: 19,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            style: compact,
            onPressed: onEdit,
            tooltip: s.editText,
            icon: Icon(
              editMode ? Icons.edit_off_rounded : Icons.edit_rounded,
              color: editMode ? accent : c,
            ),
          ),
          if (!editMode)
            IconButton(
              key: const ValueKey('reader-audio-toggle'),
              style: compact,
              onPressed: onAudio,
              tooltip: audioActive ? s.stopAudio : s.startAudio,
              icon: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: audioActive ? accent : accent.withValues(alpha: 0),
                  shape: BoxShape.circle,
                  border: audioActive && !audioPlaying
                      ? Border.all(color: accent, width: 1.5)
                      : null,
                ),
                child: Icon(
                  audioPlaying
                      ? Icons.headphones_rounded
                      : Icons.headphones_outlined,
                  size: 23,
                  color: audioActive ? ReaderAccent.on(accent) : c,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Player extends StatelessWidget {
  const _Player({
    required this.palette,
    required this.s,
    required this.book,
    required this.playing,
    required this.speed,
    required this.progress,
    required this.audioDuration,
    required this.pageLabel,
    required this.listenOnly,
    required this.onPlay,
    required this.onBack,
    required this.onForward,
    required this.onSpeed,
    required this.onSeek,
    required this.onListenOnly,
    required this.onSleep,
    required this.sleepRemaining,
    required this.onClose,
    required this.onCollapse,
    required this.bottomPad,
  });

  final ReadPalette palette;
  final S s;
  final Book book;
  final bool playing;
  final double speed;
  final double progress;
  final double audioDuration;
  final String pageLabel;
  final bool listenOnly;
  final VoidCallback onPlay;
  final VoidCallback onBack;
  final VoidCallback onForward;
  final VoidCallback onSpeed;
  final ValueChanged<double> onSeek;
  final VoidCallback onListenOnly;
  final VoidCallback onSleep;
  final ValueListenable<double?> sleepRemaining;
  final VoidCallback onClose;
  final VoidCallback onCollapse;
  final double bottomPad;

  String _fmt(double seconds) {
    final t = seconds.round();
    final m = (t ~/ 60).toString().padLeft(2, '0');
    final sec = (t % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  @override
  Widget build(BuildContext context) {
    final accent = ReaderAccent.of(context);
    final p = palette;
    final total = audioDuration;
    final pos = total * progress;
    return Padding(
      padding: EdgeInsets.fromLTRB(10, 4, 10, 10 + bottomPad),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            decoration: BoxDecoration(
              color: p.chrome,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: p.rule),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: p.isDark ? 0.4 : 0.10),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      _SpeedPill(speed: speed, onTap: onSpeed, palette: p),
                      Expanded(
                        child: SliderTheme(
                          data: SliderThemeData(
                            trackHeight: 4,
                            activeTrackColor: accent,
                            inactiveTrackColor: p.rule,
                            thumbColor: accent,
                            overlayColor: accent.withValues(alpha: .18),
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 7,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 14,
                            ),
                          ),
                          child: Slider(
                            value: progress.clamp(0.0, 1.0),
                            onChanged: onSeek,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 44,
                        child: Text(
                          pageLabel,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.muted,
                            fontSize: 12,
                            fontFamily: T.latinUi,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('reader-audio-close'),
                        onPressed: onClose,
                        tooltip: s.stopAudio,
                        style: IconButton.styleFrom(
                          minimumSize: const Size(40, 40),
                          fixedSize: const Size(40, 40),
                          padding: EdgeInsets.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: p.rule),
                          ),
                          child: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: p.chromeText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _PBtn(
                        icon: listenOnly
                            ? Icons.visibility_rounded
                            : Icons.headphones_rounded,
                        onTap: onListenOnly,
                        color: listenOnly ? accent : p.chromeText,
                        tip: s.listenOnly,
                      ),
                      ValueListenableBuilder<double?>(
                        valueListenable: sleepRemaining,
                        builder: (context, remaining, _) {
                          final active = remaining != null;
                          return Tooltip(
                            message: s.ar ? 'مؤقت النوم' : 'Sleep timer',
                            child: InkWell(
                              key: const ValueKey('player-sleep-timer'),
                              onTap: onSleep,
                              borderRadius: BorderRadius.circular(16),
                              child: SizedBox(
                                width: 52,
                                height: 56,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: 34,
                                      height: active ? 28 : 34,
                                      decoration: BoxDecoration(
                                        color: active
                                            ? accent
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(17),
                                      ),
                                      child: Icon(
                                        Icons.bedtime_rounded,
                                        size: 21,
                                        color: active
                                            ? ReaderAccent.on(accent)
                                            : p.chromeText,
                                        semanticLabel: s.ar
                                            ? 'مؤقت النوم'
                                            : 'Sleep timer',
                                      ),
                                    ),
                                    if (active)
                                      SizedBox(
                                        width: 52,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            sleepTimeLabel(remaining),
                                            textDirection: TextDirection.ltr,
                                            style: TextStyle(
                                              color: p.chromeText,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              fontFamily: T.latinUi,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      _PBtn(
                        icon: Icons.replay_10_rounded,
                        onTap: onBack,
                        color: p.chromeText,
                        tip: '-10s',
                      ),
                      GestureDetector(
                        onTap: onPlay,
                        child: Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: accent,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Icon(
                            playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: ReaderAccent.on(accent),
                            size: 32,
                          ),
                        ),
                      ),
                      _PBtn(
                        icon: Icons.forward_10_rounded,
                        onTap: onForward,
                        color: p.chromeText,
                        tip: '+10s',
                      ),
                      _PBtn(
                        icon: Icons.keyboard_arrow_down_rounded,
                        onTap: onCollapse,
                        color: p.chromeText,
                        tip: s.ar ? 'تصغير المشغل' : 'Collapse player',
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _fmt(pos),
                          style: TextStyle(
                            color: p.muted,
                            fontSize: 11.5,
                            fontFamily: T.latinUi,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            'LibriVox · Alice in Wonderland',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.muted,
                              fontSize: 11.5,
                              fontFamily: T.latinUi,
                            ),
                          ),
                        ),
                        Text(
                          '-' + _fmt(total - pos),
                          style: TextStyle(
                            color: p.muted,
                            fontSize: 11.5,
                            fontFamily: T.latinUi,
                          ),
                        ),
                      ],
                    ),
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

class _SpeedPill extends StatelessWidget {
  const _SpeedPill({
    required this.speed,
    required this.onTap,
    required this.palette,
  });
  final double speed;
  final VoidCallback onTap;
  final ReadPalette palette;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.rule),
        ),
        child: Text(
          '${speed}x',
          style: TextStyle(
            color: palette.chromeText,
            fontWeight: FontWeight.w700,
            fontSize: 12.5,
            fontFamily: T.latinUi,
          ),
        ),
      ),
    );
  }
}

class _PBtn extends StatelessWidget {
  const _PBtn({
    required this.icon,
    required this.onTap,
    required this.color,
    required this.tip,
  });
  final IconData icon;
  final VoidCallback onTap;
  final Color color;
  final String tip;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tip,
      onPressed: onTap,
      icon: Icon(icon, color: color, size: 26),
      style: IconButton.styleFrom(minimumSize: const Size(46, 46)),
    );
  }
}

class _DisplaySheet extends StatelessWidget {
  const _DisplaySheet();

  @override
  Widget build(BuildContext context) {
    final accent = ReaderAccent.of(context);
    final state = AppScope.of(context);
    final s = S.of(state);
    final p = ReadPalette.of(state.readTheme);
    return Container(
      margin: const EdgeInsets.all(10),
      padding: EdgeInsets.fromLTRB(
        18,
        12,
        18,
        18 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: p.chrome,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: p.rule),
      ),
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
                color: p.rule,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Text(
            s.readingTheme,
            style: TextStyle(
              color: p.chromeText,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final t in ReadTheme.values)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: _ThemeChoice(
                      theme: t,
                      selected: state.readTheme == t,
                      label: switch (t) {
                        ReadTheme.white => s.white,
                        ReadTheme.sepia => s.sepia,
                        ReadTheme.black => s.black,
                      },
                      labelColor: p.chromeText,
                      onTap: () => state.setReadTheme(t),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            s.highlightColor,
            style: TextStyle(
              color: p.chromeText,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              for (var i = 0; i < highlightColors.length; i++)
                GestureDetector(
                  onTap: () => state.setHighlight(i),
                  child: Semantics(
                    label: state.isAr
                        ? highlightColors[i].nameAr
                        : highlightColors[i].nameEn,
                    button: true,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: highlightColors[i].color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: state.highlightIndex == i
                              ? accent
                              : Colors.black.withValues(alpha: 0.08),
                          width: state.highlightIndex == i ? 3 : 1,
                        ),
                      ),
                      child: state.highlightIndex == i
                          ? Icon(
                              Icons.check_rounded,
                              color: ReaderAccent.on(highlightColors[i].color),
                              size: 22,
                            )
                          : null,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Text(
                s.fontSize,
                style: TextStyle(
                  color: p.chromeText,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
              const Spacer(),
              Text(
                state.fontSize.round().toString(),
                style: TextStyle(color: p.muted, fontFamily: T.latinUi),
              ),
            ],
          ),
          Row(
            children: [
              Text(
                'A',
                style: TextStyle(
                  color: p.chromeText,
                  fontFamily: T.bookFont,
                  fontSize: 14,
                ),
              ),
              Expanded(
                child: Slider(
                  value: state.fontSize,
                  min: 14,
                  max: 30,
                  divisions: 16,
                  activeColor: accent,
                  thumbColor: accent,
                  onChanged: state.setFontSize,
                ),
              ),
              Text(
                'A',
                style: TextStyle(
                  color: p.chromeText,
                  fontFamily: T.bookFont,
                  fontSize: 26,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({
    required this.theme,
    required this.selected,
    required this.label,
    required this.labelColor,
    required this.onTap,
  });
  final ReadTheme theme;
  final bool selected;
  final String label;
  final Color labelColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = ReaderAccent.of(context);
    final rp = ReadPalette.of(theme);
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 58,
            decoration: BoxDecoration(
              color: rp.page,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? accent : rp.rule,
                width: selected ? 2.5 : 1,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              'Aa',
              style: TextStyle(
                color: rp.text,
                fontFamily: T.bookFont,
                fontSize: 22,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              color: labelColor,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
