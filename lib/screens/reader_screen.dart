import 'dart:async';
import 'dart:convert';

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
import '../reader/inline_images.dart';
import '../reader/edit_selection.dart';
import '../reader/layout.dart';

class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key, required this.book});
  final Book book;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> with SingleTickerProviderStateMixin {
  static final Map<String, List<Block>> _savedEdits = {};
  late final List<Block> blocks = _savedEdits.putIfAbsent(widget.book.id, sampleChapter);
  int? _selectionAnchor;
  bool _autoSelection = false;
  bool _selectionExtended = false;
  (int, int)? _editAnchor;
  AudioPlayer? _notePlayer;
  Timer? _noteTimer;
  final _curlKey = GlobalKey<PageCurlViewState>();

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
  late final Future<void> _audioLoading;
  StreamSubscription<PlayerState>? _audioSub;
  List<double> _wordStarts = [];
  double _audioDuration = 1;
  bool _audioReady = false;
  bool _seekingAudio = false;
  int _seekGeneration = 0;
  double _appliedSpeed = 1;
  bool editMode = false;
  bool showChrome = true;
  (int, int)? selection;
  int? markerPen;
  bool listenOnly = false;
  List<List<Fragment>> pages = [];
  // After the user turns a page by hand, don't yank them back until the
  // audio itself moves on to another page.
  bool _userBrowsing = false;
  int? _chunkAtBrowse;

  // global word offsets
  late List<int> _offsets;
  late int _totalWords;

  @override
  void initState() {
    super.initState();
    _playerAnim = AnimationController(vsync: this, duration: const Duration(milliseconds: 360));
    _playerSlide = CurvedAnimation(parent: _playerAnim, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    _playerAnim.addStatusListener((status) {
      if (status == AnimationStatus.completed || status == AnimationStatus.dismissed) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_playerAnim.isAnimating) _resizeAnchor = null;
        });
      }
    });
    _reindex();
    _audioLoading = _loadAudio();
  }

  Duration _duration(double seconds) => Duration(microseconds: (seconds * 1000000).round());

  Future<void> _loadAudio() async {
    try {
      final data = jsonDecode(await rootBundle.loadString('assets/audio/alice_chapter1_words.json')) as Map<String, dynamic>;
      final words = data['words'] as List<dynamic>;
      _wordStarts = [for (final w in words) ((w as Map<String, dynamic>)['start'] as num).toDouble()];
      _audioDuration = (data['duration'] as num).toDouble();
      if (!mounted) return;
      final d = await _audio.setAsset('assets/audio/alice_chapter1.mp3');
      if (!mounted) return;
      if (d != null && d > Duration.zero) _audioDuration = d.inMicroseconds / 1000000;
      _audioReady = true;
      _audioSub = _audio.playerStateStream.listen((ps) {
        if (mounted && audioActive && ps.processingState == ProcessingState.completed) {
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
    if (!_userBrowsing && _pageOfChunk(chunk) == pageIndex && chunk < _totalWords) {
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
      if (pages.isNotEmpty && pageIndex < pages.length && _pageOfChunk(chunk) != pageIndex) {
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
        if (first != null) chunk = first;
      }
      if (chunk != _wordAt(_audioSeconds.value)) {
        _setAudioPosition(_timeOfWord(chunk));
      }
      _userBrowsing = false;
      _captureAnchor();
      audioActive = true;
      playing = true;
      showChrome = true;
      if (editMode) {
        editMode = false;
        selection = null;
      }
    });
    _playerAnim.forward();
    _schedule();
  }

  // Call inside setState.
  void _stopState() {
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
      if (blocks[i].isText && g >= _offsets[i] && g < _offsets[i] + blocks[i].words.length) {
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
        unawaited(_audioLoading.then((_) {
          if (!mounted) return;
          if (_audioReady) {
            if (playing && audioActive && _timer == null) _schedule();
          } else if (audioActive) {
            setState(_stopState);
          }
        }));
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
      unawaited(_audio.play().catchError((Object e) {
        debugPrint('Audio playback failed: $e');
        if (mounted && audioActive) setState(_stopState);
      }));
    }
    _timer = Timer.periodic(const Duration(milliseconds: 30), (_) {
      if (!mounted || !playing || !audioActive || _seekingAudio) return;
      final seconds = _audio.position.inMicroseconds / 1000000.0;
      _audioSeconds.value = seconds.clamp(0.0, _audioDuration).toDouble();
      final next = _wordAt(seconds);
      if (next != chunk) {
        setState(() {
          if (_userBrowsing && _pageOfChunk(next) != _pageOfChunk(_chunkAtBrowse ?? chunk)) {
            _userBrowsing = false;
          }
          chunk = next;
        });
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

  void _followPage() {
    if (!audioActive || editMode || _userBrowsing) return;
    if (_curlKey.currentState?.isBusy ?? false) return;
    final p = _pageOfChunk(chunk);
    if (p != null && p != pageIndex) {
      if (p == pageIndex + 1) {
        _curlKey.currentState?.turn(true);
      } else if (p == pageIndex - 1) {
        _curlKey.currentState?.turn(false);
      } else {
        setState(() => pageIndex = p);
      }
    }
  }

  @override
  void dispose() {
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
      blocks[b].styles[w].marker = pen == null ? null : EditToolbar.pens[pen].withValues(alpha: 0.95);
    }
  }

  void _ensureEditSelection() {
    if (selection != null || pages.isEmpty) return;
    final current = pages[pageIndex.clamp(0, pages.length - 1)];
    for (final bodyOnly in [true, false]) {
      for (final f in current) {
        final b = blocks[f.block];
        if (!b.isText || f.end <= f.start) continue;
        if (bodyOnly && (b.kind == BlockKind.chapter || b.kind == BlockKind.title)) continue;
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
    final g = _global(block, word);
    if (!editMode) {
      setState(() => _setAudioPosition(_timeOfWord(g)));
    }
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
              Text(ar ? 'إضافة ملاحظة صوتية' : 'Add audio note',
                  style: TextStyle(color: p.chromeText, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.rule)),
                leading: Icon(Icons.audio_file_rounded, color: p.chromeText),
                title: Text('alice_sample_note.mp3', textDirection: TextDirection.ltr, style: TextStyle(color: p.chromeText)),
                subtitle: Text(ar ? 'ملف صوتي تجريبي · 5 ثوانٍ' : 'Sample audio file · 5 seconds', style: TextStyle(color: p.muted)),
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
      await player.setAsset('assets/audio/alice_chapter1.mp3', initialPosition: const Duration(milliseconds: 3710));
      if (!mounted) return;
      unawaited(player.play());
      _noteTimer = Timer(const Duration(seconds: 5), () {
        unawaited(player.stop());
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(AppScope.of(context).isAr ? 'تشغيل الملاحظة الصوتية…' : 'Playing audio note…'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ));
    } catch (e) {
      debugPrint('Audio note failed: $e');
    }
  }

  void _stopNote() {
    _noteTimer?.cancel();
    if (_notePlayer != null) unawaited(_notePlayer!.stop());
  }

  void _apply(FmtAction a) {
    if (a == FmtAction.addAudio) {
      unawaited(_pickAudioNote());
      return;
    }
    _ensureEditSelection();
    _rememberEditPosition();
    final words = _selectedWords();
    final bl = _selectedBlocks();
    void toggle(bool Function(WordStyle) get, void Function(WordStyle, bool) set) {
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
            st.marker = st.marker == null ? const Color(0xFFF2B84B).withValues(alpha: 0.6) : null;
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
            blocks[b].list = blocks[b].list == ListKind.bullet ? ListKind.none : ListKind.bullet;
          }
        case FmtAction.numbered:
          for (final b in bl) {
            blocks[b].list = blocks[b].list == ListKind.numbered ? ListKind.none : ListKind.numbered;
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

  // ---------- sheets ----------
  Future<void> _replaceImage(Block block) async {
    final chosen = await showReplaceImageSheet(context, block.imageIndex);
    if (chosen != null && mounted) {
      setState(() => block.imageIndex = chosen);
    }
  }

  void _displaySheet() {
    showModalBottomSheet(context: context, backgroundColor: Colors.transparent, builder: (_) => const _DisplaySheet());
  }

  void _speedSheet() {
    final state = AppScope.of(context);
    final p = ReadPalette.of(state.readTheme);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(
        builder: (context, setSheet) {
          const speeds = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
          return Container(
            margin: const EdgeInsets.all(10),
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
            decoration: BoxDecoration(color: p.chrome, borderRadius: BorderRadius.circular(26)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  S.of(state).speed,
                  style: TextStyle(color: p.chromeText, fontSize: 17, fontWeight: FontWeight.w800),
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
                        selectedColor: T.sky,
                        labelStyle: TextStyle(color: speed == sp ? const Color(0xFF062033) : p.chromeText, fontWeight: FontWeight.w700),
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
        decoration: BoxDecoration(color: p.chrome, borderRadius: BorderRadius.circular(26)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.contents,
              style: TextStyle(color: p.chromeText, fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            for (final c in const [
              'I · Down the Rabbit-Hole',
              'II · The Pool of Tears',
              'III · A Caucus-Race and a Long Tale',
              'IV · The Rabbit Sends in a Little Bill',
              'V · Advice from a Caterpillar',
            ])
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  c,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontFamily: T.bookFont, color: p.chromeText, fontSize: 16),
                ),
                trailing: c.startsWith('I ') ? Icon(Icons.play_circle_fill_rounded, color: T.sky) : null,
                onTap: () => Navigator.pop(context),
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
    final hl = highlightColors[state.highlightIndex].color.withValues(alpha: palette.isDark ? 0.85 : 0.95);

    return Scaffold(
      backgroundColor: palette.bg,
      body: Directionality(
        textDirection: Directionality.of(context),
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 760;
            final topPad = MediaQuery.paddingOf(context).top;
            final bottomPad = MediaQuery.paddingOf(context).bottom;
            const sideToolbar = false;

            return AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              color: palette.bg,
              child: Column(
                children: [
                  SizedBox(height: topPad),
                  _TopBar(
                    palette: palette,
                    // The preview displays the same Alice sample chapter for every book.
                    title: 'Alice in Wonderland',
                    editMode: editMode,
                    s: s,
                    onBack: () {
                      if (editMode) {
                        setState(() {
                          editMode = false;
                          selection = null;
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
                      showChrome = true;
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
                                  padding: EdgeInsets.fromLTRB(wide ? 40 : 12, 6, wide ? 40 : 12, 6),
                                  child: Center(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(maxWidth: 680),
                                      child: LayoutBuilder(
                                        builder: (context, pb) {
                                          final size = Size(pb.maxWidth, pb.maxHeight);
                                          final metrics = ReaderMetrics(pageSize: size, fontSize: state.fontSize, palette: palette);
                                          pages = paginate(blocks, metrics);
                                          final anchor = editMode && _editAnchor != null ? _editAnchor : _resizeAnchor;
                                          if (anchor != null) {
                                            for (var pi = 0; pi < pages.length; pi++) {
                                              final hit = pages[pi].any(
                                                (f) =>
                                                    f.block == anchor.$1 &&
                                                    (f.block >= blocks.length ||
                                                        !blocks[f.block].isText ||
                                                        (anchor.$2 >= f.start && anchor.$2 < f.end)),
                                              );
                                              if (hit) {
                                                pageIndex = pi;
                                                break;
                                              }
                                            }
                                          }
                                          if (pageIndex >= pages.length) pageIndex = pages.length - 1;
                                          final ctx = ReaderPaintContext(
                                            metrics: metrics,
                                            palette: palette,
                                            highlight: hl,
                                            activeChunk: (editMode || !audioActive) ? null : chunk,
                                            selection: editMode ? selection : null,
                                            editMode: editMode,
                                            globalWord: _global,
                                            onWordTap: _onWordTap,
                                            onReplaceImage: _replaceImage,
                                            onEditWord: _onEditWordTap,
                                            onEditSelect: _onEditSelect,
                                            onPlayNote: (note) => unawaited(_playNote(note)),
                                            onToggleTask: (_) => setState(() {}),
                                            blocks: blocks,
                                          );
                                          final widgets = [
                                            for (var pi = 0; pi < pages.length; pi++)
                                              _PageSheet(
                                                palette: palette,
                                                fragments: pages[pi],
                                                ctx: ctx,
                                                blocks: blocks,
                                                pageNumber: pi + 1,
                                                listenOnly: listenOnly && !editMode,
                                              ),
                                          ];
                                          return PageCurlView(
                                            key: _curlKey,
                                            pages: widgets,
                                            index: pageIndex,
                                            backColor: palette.backPage,
                                            enabled: !editMode,
                                            onIndexChanged: (i) => setState(() {
                                              pageIndex = i;
                                              _resizeAnchor = null;
                                              _userBrowsing = true;
                                              _chunkAtBrowse = chunk;
                                            }),
                                            onTapCenter: () {
                                              setState(() {
                                                _captureAnchor();
                                                showChrome = !showChrome;
                                                if (showChrome) {
                                                  _playerAnim.forward();
                                                } else {
                                                  _playerAnim.reverse();
                                                }
                                              });
                                            },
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
                        if (sideToolbar)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(0, 6, 16, 12),
                            child: SizedBox(width: 300, child: _toolbar(s, Axis.vertical)),
                          ),
                      ],
                    ),
                  ),
                  if (editMode)
                    Padding(
                      padding: EdgeInsets.only(bottom: bottomPad),
                      child: _toolbar(s, Axis.horizontal),
                    ),
                  AnimatedBuilder(
                    animation: Listenable.merge([_playerSlide, _audioSeconds]),
                    builder: (context, _) {
                      final t = _playerSlide.value;
                      if (t == 0 && !(audioActive && (showChrome && !editMode))) {
                        return SizedBox(width: double.infinity, height: editMode ? 0 : bottomPad);
                      }
                      return _bottomPlayer(palette, s, bottomPad, t);
                    },
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _bottomPlayer(ReadPalette palette, S s, double bottomPad, double t) {
    final visible = audioActive && showChrome && !editMode;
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
      onClose: _stopAudio,
      bottomPad: bottomPad,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: bottomPad * (1 - t)),
      child: IgnorePointer(
        ignoring: !visible,
        child: ClipRect(
          clipBehavior: t >= 1 ? Clip.none : Clip.hardEdge,
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: t,
            child: SizedBox(width: double.infinity, child: player),
          ),
        ),
      ),
    );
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
    required this.palette,
    required this.fragments,
    required this.ctx,
    required this.blocks,
    required this.pageNumber,
    required this.listenOnly,
  });
  final ReadPalette palette;
  final List<Fragment> fragments;
  final ReaderPaintContext ctx;
  final List<Block> blocks;
  final int pageNumber;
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
              padding: const EdgeInsets.fromLTRB(ReaderMetrics.padH, ReaderMetrics.padTop, ReaderMetrics.padH, ReaderMetrics.padBottom),
              child: ClipRect(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 250),
                  opacity: listenOnly ? 0.0 : 1.0,
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: 0,
                    maxHeight: double.infinity,
                    child: LiquidHighlightPage(
                        activeWord: ctx.activeChunk,
                        color: ctx.highlight,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [for (final f in fragments) FragmentView(fragment: f, ctx: ctx, number: _numberFor(f.block))],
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
                  Icon(Icons.headphones_rounded, size: 64, color: palette.muted),
                  const SizedBox(height: 10),
                  Text(
                    'Listen only',
                    style: TextStyle(color: palette.muted, fontFamily: T.bookFont, fontSize: 18),
                  ),
                ],
              ),
            ),
          Positioned(
            right: 20,
            bottom: 12,
            child: Text(
              '$pageNumber',
              style: TextStyle(fontFamily: T.bookFont, color: palette.muted, fontSize: 13),
            ),
          ),
        ],
      ),
    ));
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
            icon: Icon(editMode ? Icons.check_rounded : Icons.arrow_back_rounded, color: editMode ? const Color(0xFF3DAA6D) : c),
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
              style: TextStyle(color: c, fontFamily: T.bookFont, fontSize: 19, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            style: compact,
            onPressed: onEdit,
            tooltip: s.editText,
            icon: Icon(editMode ? Icons.edit_off_rounded : Icons.edit_rounded, color: editMode ? T.amber : c),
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
                  color: audioPlaying ? (palette.isDark ? T.amber : const Color(0xFF2B2118)) : Colors.transparent,
                  shape: BoxShape.circle,
                  border: audioActive && !audioPlaying
                      ? Border.all(color: palette.isDark ? T.amber : const Color(0xFF2B2118), width: 1.5)
                      : null,
                ),
                child: Icon(
                  audioPlaying ? Icons.headphones_rounded : Icons.headphones_outlined,
                  size: 23,
                  color: audioPlaying ? (palette.isDark ? const Color(0xFF1B1B1D) : Colors.white) : c,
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
    required this.onClose,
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
  final VoidCallback onClose;
  final double bottomPad;

  String _fmt(double seconds) {
    final t = seconds.round();
    final m = (t ~/ 60).toString().padLeft(2, '0');
    final sec = (t % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  @override
  Widget build(BuildContext context) {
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
                            activeTrackColor: p.isDark ? T.amber : const Color(0xFF3B2C1E),
                            inactiveTrackColor: p.rule,
                            thumbColor: p.isDark ? T.amber : const Color(0xFF3B2C1E),
                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                          ),
                          child: Slider(value: progress.clamp(0.0, 1.0), onChanged: onSeek),
                        ),
                      ),
                      SizedBox(
                        width: 44,
                        child: Text(
                          pageLabel,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: p.muted, fontSize: 12, fontFamily: T.latinUi),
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
                          child: Icon(Icons.close_rounded, size: 18, color: p.chromeText),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _PBtn(
                        icon: listenOnly ? Icons.visibility_rounded : Icons.headphones_rounded,
                        onTap: onListenOnly,
                        color: listenOnly ? T.sky : p.chromeText,
                        tip: s.listenOnly,
                      ),
                      _PBtn(icon: Icons.replay_10_rounded, onTap: onBack, color: p.chromeText, tip: '-10s'),
                      GestureDetector(
                        onTap: onPlay,
                        child: Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: p.isDark ? T.amber : const Color(0xFF2B2118),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 12, offset: const Offset(0, 4))],
                          ),
                          child: Icon(
                            playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            color: p.isDark ? const Color(0xFF1B1B1D) : Colors.white,
                            size: 32,
                          ),
                        ),
                      ),
                      _PBtn(icon: Icons.forward_10_rounded, onTap: onForward, color: p.chromeText, tip: '+10s'),
                      _PBtn(icon: Icons.bedtime_outlined, onTap: () {}, color: p.chromeText, tip: s.sleepTimer),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _fmt(pos),
                          style: TextStyle(color: p.muted, fontSize: 11.5, fontFamily: T.latinUi),
                        ),
                        Flexible(
                          child: Text(
                            'LibriVox · Alice in Wonderland',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.muted, fontSize: 11.5, fontFamily: T.latinUi),
                          ),
                        ),
                        Text(
                          '-' + _fmt(total - pos),
                          style: TextStyle(color: p.muted, fontSize: 11.5, fontFamily: T.latinUi),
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
  const _SpeedPill({required this.speed, required this.onTap, required this.palette});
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
          style: TextStyle(color: palette.chromeText, fontWeight: FontWeight.w700, fontSize: 12.5, fontFamily: T.latinUi),
        ),
      ),
    );
  }
}

class _PBtn extends StatelessWidget {
  const _PBtn({required this.icon, required this.onTap, required this.color, required this.tip});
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
    final state = AppScope.of(context);
    final s = S.of(state);
    final p = ReadPalette.of(state.readTheme);
    return Container(
      margin: const EdgeInsets.all(10),
      padding: EdgeInsets.fromLTRB(18, 12, 18, 18 + MediaQuery.paddingOf(context).bottom),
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
              decoration: BoxDecoration(color: p.rule, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          Text(
            s.readingTheme,
            style: TextStyle(color: p.chromeText, fontWeight: FontWeight.w800, fontSize: 15),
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
            style: TextStyle(color: p.chromeText, fontWeight: FontWeight.w800, fontSize: 15),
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
                    label: state.isAr ? highlightColors[i].nameAr : highlightColors[i].nameEn,
                    button: true,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: highlightColors[i].color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: state.highlightIndex == i ? T.skyDeep : Colors.black.withValues(alpha: 0.08),
                          width: state.highlightIndex == i ? 3 : 1,
                        ),
                      ),
                      child: state.highlightIndex == i ? const Icon(Icons.check_rounded, color: Color(0xFF1E1A14), size: 22) : null,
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
                style: TextStyle(color: p.chromeText, fontWeight: FontWeight.w800, fontSize: 15),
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
                style: TextStyle(color: p.chromeText, fontFamily: T.bookFont, fontSize: 14),
              ),
              Expanded(
                child: Slider(value: state.fontSize, min: 14, max: 30, divisions: 16, activeColor: T.skyDeep, onChanged: state.setFontSize),
              ),
              Text(
                'A',
                style: TextStyle(color: p.chromeText, fontFamily: T.bookFont, fontSize: 26),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({required this.theme, required this.selected, required this.label, required this.labelColor, required this.onTap});
  final ReadTheme theme;
  final bool selected;
  final String label;
  final Color labelColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
              border: Border.all(color: selected ? T.skyDeep : rp.rule, width: selected ? 2.5 : 1),
            ),
            alignment: Alignment.center,
            child: Text(
              'Aa',
              style: TextStyle(color: rp.text, fontFamily: T.bookFont, fontSize: 22, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(color: labelColor, fontWeight: selected ? FontWeight.w800 : FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
