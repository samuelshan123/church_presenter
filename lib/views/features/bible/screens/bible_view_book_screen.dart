import 'package:church_presenter/db/database_helper.dart';
import 'package:church_presenter/db/models/bible_book.dart';
import 'package:church_presenter/db/models/bible_verse.dart';
import 'package:church_presenter/main.dart';
import 'package:church_presenter/models/bible_language.dart';
import 'package:church_presenter/services/bible_service.dart';
import 'package:church_presenter/services/server_service.dart';
import 'package:church_presenter/views/features/bible/screens/bible_verse_image_editor_screen.dart';
import 'package:church_presenter/views/features/bible/widgets/bible_verse_history_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../../widgets/broadcast_control_bar.dart';
import '../../../widgets/list_sheet.dart';
import '../../../widgets/message_view.dart';
import '../../../widgets/presenter_settings_panel.dart';
import '../../../widgets/search_input_decoration.dart';
import '../utils/bible_book_utils.dart';
import '../utils/selection_decoration.dart';
import '../widgets/bible_language_toggle.dart';
import '../widgets/grid_selector_sheet.dart';
import 'package:hugeicons/hugeicons.dart';
import '../../../widgets/app_icon.dart';

class BibleViewBookScreen extends StatefulWidget {
  final BibleBook book;
  final BibleService bibleService;
  final ServerService? serverService;
  final int initialChapter;
  final int? initialVerseNumber;

  const BibleViewBookScreen({
    super.key,
    required this.book,
    required this.bibleService,
    this.serverService,
    this.initialChapter = 1,
    this.initialVerseNumber,
  });

  @override
  State<BibleViewBookScreen> createState() => _BibleViewBookScreenState();
}

class _BibleViewBookScreenState extends State<BibleViewBookScreen> {
  int _currentChapter = 1;
  int _totalChapters = 1;
  List<BibleVerse> _verses = [];
  List<GlobalKey> _verseKeys = [];
  bool _isLoading = true;
  String? _error;
  List<BibleBook> _allBooks = [];
  BibleBook? _currentBook;
  int? _selectedVerseIndex;

  /// False for verse 1 when a chapter opens on it and nobody asked for it.
  bool _isVerseChosen = false;

  /// Counts the chapter loads, so that only the latest one is shown.
  int _loadCount = 0;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _currentBook = widget.book;
    _currentChapter = widget.initialChapter;
    _loadInitialData();
    globalPresenterConfig.addListener(_onConfigChanged);
    globalBibleLanguage.addListener(_onLanguageChanged);
  }

  BibleLanguage get _language => globalBibleLanguage.language;

  bool get _isBroadcasting => widget.serverService?.isRunning ?? false;

  /// "யோவான் 3:16" / "John 3:16" — the reference in the current language.
  String _referenceFor(BibleVerse verse) =>
      '${_currentBook?.nameIn(_language) ?? ''} $_currentChapter:${verse.verseNumber}';

  void _broadcastVerse(BibleVerse verse) {
    if (!_isBroadcasting) return;
    widget.serverService!.sendMessage(verse.verseText, 'bible', {
      'book': _referenceFor(verse),
    });
  }

  void _onPresenterStarted() {
    if (_selectedVerseIndex case final index? when _isVerseChosen) {
      _broadcastVerse(_verses[index]);
    }
  }

  void _onConfigChanged() {
    if (_selectedVerseIndex != null) {
      _broadcastVerse(_verses[_selectedVerseIndex!]);
    }
  }

  /// Reloads the same chapter in the new translation, staying on the selected
  /// verse — and re-sends it, so a verse that's live on the projector
  /// switches language too. Verse numbering is identical in both.
  void _onLanguageChanged() {
    if (!mounted || _currentBook == null) return;
    final selectedVerseNumber = _selectedVerseIndex != null
        ? _verses[_selectedVerseIndex!].verseNumber
        : null;
    _loadChapterData(
      jumpToVerseNumber: selectedVerseNumber,
      selectFirstVerse: false,
      rebroadcast: selectedVerseNumber != null,
    );
  }

  @override
  void dispose() {
    globalPresenterConfig.removeListener(_onConfigChanged);
    globalBibleLanguage.removeListener(_onLanguageChanged);
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    try {
      // Load all books for book selector
      _allBooks = await widget.bibleService.loadBooks();

      // Load chapter data
      await _loadChapterData(jumpToVerseNumber: widget.initialVerseNumber);
    } catch (e) {
      setState(() {
        _error = 'Failed to load data: $e';
        _isLoading = false;
      });
    }
  }

  /// Another book can be picked while this one is still loading. The one before
  /// is then dropped, or its verses would end up under the new book's name.
  Future<void> _loadChapterData({
    int? jumpToVerseNumber,
    bool selectFirstVerse = true,
    bool rebroadcast = false,
  }) async {
    final load = ++_loadCount;
    bool isOutdated() => !mounted || load != _loadCount;

    try {
      setState(() {
        _isLoading = true;
        _error = null;
        _selectedVerseIndex = null;
      });

      final totalChapters = await widget.bibleService.getChapterCount(
        _currentBook!.english,
      );
      final verses = await widget.bibleService.getVerses(
        _currentBook!.english,
        _currentChapter,
        language: _language,
      );
      if (isOutdated()) return;

      // Default to verse 1 (index 0), or jump to a specific verse
      int? targetIndex;
      if (jumpToVerseNumber != null) {
        final idx = verses.indexWhere(
          (v) => v.verseNumber == jumpToVerseNumber,
        );
        targetIndex = idx >= 0 ? idx : 0;
      } else if (selectFirstVerse) {
        targetIndex = verses.isNotEmpty ? 0 : null;
      }

      setState(() {
        _totalChapters = totalChapters;
        _verses = verses;
        _verseKeys = List.generate(verses.length, (_) => GlobalKey());
        _isLoading = false;
        _selectedVerseIndex = targetIndex;
        _isVerseChosen = jumpToVerseNumber != null;
      });

      if (rebroadcast && targetIndex != null) {
        _broadcastVerse(verses[targetIndex]);
      }

      // Scroll to target verse after frame renders
      if (targetIndex != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _scrollToIndex(targetIndex!);
        });
      }
    } catch (e) {
      if (isOutdated()) return;
      setState(() {
        _error = 'Failed to load chapter: $e';
        _isLoading = false;
      });
    }
  }

  void _showBookSelector() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return _BookSelectorSheet(
          allBooks: _allBooks,
          currentBook: _currentBook,
          onBookSelected: (book) {
            Navigator.pop(sheetContext);
            setState(() {
              _currentBook = book;
              _currentChapter = 1;
            });
            _loadChapterData();
          },
        );
      },
    );
  }

  void _showChapterSelector() {
    showGridSelectorSheet(
      context,
      title: 'Select Chapter',
      itemCount: _totalChapters,
      isSelectedIndex: (index) => index + 1 == _currentChapter,
      onSelectedIndex: (index) {
        setState(() {
          _currentChapter = index + 1;
        });
        _loadChapterData();
      },
    );
  }

  void _selectVerse(int index) {
    setState(() {
      _selectedVerseIndex = index;
      _isVerseChosen = true;
    });

    final verse = _verses[index];
    _saveToHistory(verse);
    _scrollToIndex(index);

    _broadcastVerse(verse);
  }

  Future<void> _saveToHistory(BibleVerse verse) async {
    if (_currentBook == null) return;
    await DatabaseHelper.instance.insertBibleHistory(
      bookEnglish: _currentBook!.english,
      bookTamil: _currentBook!.tamil,
      chapter: _currentChapter,
      verseNumber: verse.verseNumber,
    );
  }

  String _formatVerseForSharing(BibleVerse verse) {
    return '${verse.verseText}\n(${_referenceFor(verse)})';
  }

  Future<void> _copyVerse(BibleVerse verse) async {
    await Clipboard.setData(ClipboardData(text: _formatVerseForSharing(verse)));

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Verse copied'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  Future<void> _shareVerseText(BibleVerse verse) async {
    final verseText = _formatVerseForSharing(verse);

    await SharePlus.instance.share(ShareParams(text: verseText));
  }

  Future<void> _shareVerseAsImage(BibleVerse verse) async {
    if (_currentBook == null) return;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BibleVerseImageEditorScreen(
          bookName: _currentBook!.nameIn(_language),
          chapter: _currentChapter,
          verseNumber: verse.verseNumber,
          verseText: verse.verseText,
        ),
      ),
    );
  }

  Future<void> _showVerseActions(BibleVerse verse) async {
    final colorScheme = Theme.of(context).colorScheme;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: AppIcon(
                  HugeIcons.strokeRoundedCopy01,
                  color: colorScheme.primary,
                ),
                title: const Text('Copy'),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  await _copyVerse(verse);
                },
              ),
              ListTile(
                leading: AppIcon(
                  HugeIcons.strokeRoundedShare08,
                  color: colorScheme.primary,
                ),
                title: const Text('Share as Text'),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  await _shareVerseText(verse);
                },
              ),
              ListTile(
                leading: AppIcon(
                  HugeIcons.strokeRoundedImage02,
                  color: colorScheme.primary,
                ),
                title: const Text('Share as Image'),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  await _shareVerseAsImage(verse);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  // Rough average height of a verse tile, used as the initial guess when
  // jumping to an off-screen target so the lazy ListView builds it. Refined
  // on each iteration using the actual position of already-built verses.
  static const double _estimatedVerseExtent = 90;

  Future<void> _scrollToIndex(int index) async {
    if (!mounted || index < 0 || index >= _verseKeys.length) return;

    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_scrollController.hasClients) return;

    // Iteratively jump closer to the target: each pass estimates the target
    // offset from the nearest verse that's actually been built (falling back
    // to a flat per-verse estimate the first time), until the exact verse
    // exists in the tree — then hand off to ensureVisible for the final,
    // precise alignment/animation.
    for (var i = 0; i < 8; i++) {
      final ctx = _verseKeys[index].currentContext;
      if (ctx != null) {
        await Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          alignment: 0.1,
        );
        return;
      }

      final estimatedOffset = _estimateOffsetForIndex(index);
      if (estimatedOffset == null) return;
      _scrollController.jumpTo(estimatedOffset);

      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_scrollController.hasClients) return;
    }
  }

  /// Estimates the scroll offset for [index] using the nearest verse whose
  /// render box is already known, falling back to a flat per-verse guess.
  double? _estimateOffsetForIndex(int index) {
    if (!_scrollController.hasClients) return null;
    final position = _scrollController.position;

    int? nearestBuiltIndex;
    double? nearestBuiltOffset;
    for (var i = 0; i < _verseKeys.length; i++) {
      final ctx = _verseKeys[i].currentContext;
      final renderObject = ctx?.findRenderObject();
      if (renderObject == null) continue;
      final viewport = RenderAbstractViewport.of(renderObject);
      final offset = viewport.getOffsetToReveal(renderObject, 0).offset;
      if (nearestBuiltIndex == null ||
          (i - index).abs() < (nearestBuiltIndex - index).abs()) {
        nearestBuiltIndex = i;
        nearestBuiltOffset = offset;
      }
    }

    final estimated = nearestBuiltIndex != null
        ? nearestBuiltOffset! +
              (index - nearestBuiltIndex) * _estimatedVerseExtent
        : index * _estimatedVerseExtent;

    return estimated.clamp(position.minScrollExtent, position.maxScrollExtent);
  }

  void _showVerseSelector() {
    if (_verses.isEmpty) return;
    showGridSelectorSheet(
      context,
      title: 'Select Verse',
      itemCount: _verses.length,
      labelForIndex: (index) => '${_verses[index].verseNumber}',
      isSelectedIndex: (index) => index == _selectedVerseIndex,
      onSelectedIndex: _selectVerse,
    );
  }

  void _navigateToHistoryEntry(Map<String, dynamic> entry) {
    final chapter = entry['chapter'] as int;
    final verseNumber = entry['verseNumber'] as int;
    final book = resolveBookFromHistory(
      _allBooks,
      bookEnglish: entry['bookEnglish'] as String,
      bookTamil: entry['bookTamil'] as String,
    );
    setState(() {
      _currentBook = book;
      _currentChapter = chapter;
    });
    _loadChapterData(jumpToVerseNumber: verseNumber);
  }

  void _nextVerse() {
    if (_selectedVerseIndex == null) {
      _selectVerse(0);
    } else if (_selectedVerseIndex! < _verses.length - 1) {
      _selectVerse(_selectedVerseIndex! + 1);
    }
  }

  void _previousVerse() {
    if (_selectedVerseIndex == null) {
      _selectVerse(0);
    } else if (_selectedVerseIndex! > 0) {
      _selectVerse(_selectedVerseIndex! - 1);
    }
  }

  void _clearBroadcast() {
    setState(() {
      _selectedVerseIndex = null;
    });

    // Send empty message to clear the display
    if (_isBroadcasting) {
      widget.serverService!.sendMessage('', 'bible', {});

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔲 Display cleared'),
          duration: Duration(seconds: 1),
        ),
      );
    }
  }

  Widget _buildTopSelector({
    required String label,
    required String shortLabel,
    required String value,
    required VoidCallback onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          // Narrow phones fall back to "Ch"/"V", then give up the arrow and
          // the label too, so a three-digit chapter (Psalms 119) is always
          // readable beside the language toggle.
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return Row(
                children: [
                  if (width >= 45)
                    Text(
                      '${width < 100 ? shortLabel : label} ',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        value,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (width >= 70) ...[
                    const SizedBox(width: 2),
                    AppIcon(HugeIcons.strokeRoundedArrowDown01, size: 18),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // No text field of its own: only sheets on top open the keyboard, and
      // they handle it themselves.
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Row(
          children: [
            Flexible(
              child: InkWell(
                onTap: _showBookSelector,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        _currentBook?.nameIn(_language) ?? 'Loading...',
                        style: const TextStyle(fontSize: 18),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    AppIcon(HugeIcons.strokeRoundedArrowDown01, size: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
        elevation: 0,
        actions: [
          BibleVerseHistoryButton(onEntrySelected: _navigateToHistoryEntry),
          const PresenterSettingsButton(),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? MessageView(
              icon: HugeIcons.strokeRoundedAlertCircle,
              iconColor: Theme.of(context).colorScheme.error,
              title: _error!,
              action: FilledButton(
                onPressed: _loadChapterData,
                child: const Text('Retry'),
              ),
            )
          : _verses.isEmpty
          ? const MessageView(
              icon: HugeIcons.strokeRoundedBookOpenText,
              title: 'No verses found',
            )
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    border: Border(
                      bottom: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      _buildTopSelector(
                        label: 'Chapter',
                        shortLabel: 'Ch',
                        value: '$_currentChapter',
                        onTap: _showChapterSelector,
                      ),
                      const SizedBox(width: 8),
                      _buildTopSelector(
                        label: 'Verse',
                        shortLabel: 'V',
                        value: _selectedVerseIndex != null
                            ? '${_verses[_selectedVerseIndex!].verseNumber}'
                            : '-',
                        onTap: _showVerseSelector,
                      ),
                      const SizedBox(width: 8),
                      const BibleLanguageToggle(),
                    ],
                  ),
                ),
                if (widget.serverService case final server?)
                  BroadcastControlBar(
                    serverService: server,
                    onStarted: _onPresenterStarted,
                    hint: 'Tap any verse to broadcast to connected devices',
                    onPrevious: _previousVerse,
                    onNext: _nextVerse,
                    onClear: _clearBroadcast,
                    hasPrevious:
                        _selectedVerseIndex != null && _selectedVerseIndex! > 0,
                    hasNext:
                        _selectedVerseIndex != null &&
                        _selectedVerseIndex! < _verses.length - 1,
                  ),
                Expanded(
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: _verses.length,
                    itemBuilder: (context, index) {
                      final verse = _verses[index];
                      final isSelected = _selectedVerseIndex == index;
                      return GestureDetector(
                        key: _verseKeys[index],
                        onTap: () => _selectVerse(index),
                        onLongPress: () => _showVerseActions(verse),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: selectionBorder(
                              context,
                              isSelected: isSelected,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  '${verse.verseNumber}. ${verse.verseText}',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    height: 1.6,
                                    fontWeight: FontWeight.w600,
                                  ),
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
    );
  }
}

class _BookSelectorSheet extends StatefulWidget {
  final List<BibleBook> allBooks;
  final BibleBook? currentBook;
  final ValueChanged<BibleBook> onBookSelected;

  const _BookSelectorSheet({
    required this.allBooks,
    required this.currentBook,
    required this.onBookSelected,
  });

  @override
  State<_BookSelectorSheet> createState() => _BookSelectorSheetState();
}

class _BookSelectorSheetState extends State<_BookSelectorSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filteredBooks = filterBooksByQuery(widget.allBooks, _query);

    return ListSheet(
      title: 'Select Book',
      heightFactor: 0.75,
      header: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: TextField(
          controller: _searchController,
          // On a short screen the keyboard would hide the whole list.
          autofocus: MediaQuery.sizeOf(context).height >= 600,
          onChanged: (value) => setState(() => _query = value),
          decoration: searchInputDecoration(
            hintText: 'Search books',
            hasValue: _query.isNotEmpty,
            onClear: () {
              _searchController.clear();
              setState(() => _query = '');
            },
          ),
        ),
      ),
      body: filteredBooks.isEmpty
          ? MessageView(
              icon: HugeIcons.strokeRoundedSearchRemove,
              title: 'No books match "$_query"',
            )
          : ListView.builder(
              itemCount: filteredBooks.length,
              itemBuilder: (context, index) {
                final book = filteredBooks[index];
                final isSelected = book.english == widget.currentBook?.english;
                return ListTile(
                  selected: isSelected,
                  leading: AppIcon(
                    isSelected
                        ? HugeIcons.strokeRoundedCheckmarkCircle02
                        : HugeIcons.strokeRoundedBook02,
                    color: isSelected
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                  title: Text(
                    book.nameIn(globalBibleLanguage.language),
                    style: TextStyle(
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                  subtitle: Text(
                    book.otherNameThan(globalBibleLanguage.language),
                  ),
                  onTap: () => widget.onBookSelected(book),
                );
              },
            ),
    );
  }
}
