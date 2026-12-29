import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../../models/bible_language.dart';
import '../../services/bible_language_service.dart';
import '../../services/bible_service.dart';
import '../../services/presenter_config_service.dart';
import '../../services/quick_search_service.dart';
import '../../services/server_service.dart';
import '../../services/theme_service.dart';
import '../../utils/latest_only.dart';
import '../widgets/app_icon.dart';
import '../widgets/cast_button.dart';
import '../widgets/confirm_sheet.dart';
import '../widgets/message_view.dart';
import '../widgets/search_input_decoration.dart';
import '../widgets/start_presenter.dart';
import 'backgrounds/screens/background_screen.dart';
import 'bible/screens/bible_index_screen.dart';
import 'bible/screens/bible_view_book_screen.dart';
import 'canvas/screens/canvas_screen.dart';
import 'celebrations/screens/celebrations_screen.dart';
import 'home/widgets/home_tools.dart';
import 'home/widgets/live_bar.dart';
import 'home/widgets/skeleton.dart';
import 'home/widgets/song_tile.dart';
import 'home/widgets/verse_tile.dart';
import 'present-image/screens/present_image_screen.dart';
import 'presenter/screens/presenter_screen.dart';
import 'settings_screen.dart';
import 'songs/screens/browse_songs_screen.dart';
import 'songs/screens/view_song_screen.dart';

/// Search on top, then the way into everything else, and along the bottom what
/// the displays are showing. Typing replaces the middle with results.
class HomeScreen extends StatefulWidget {
  final ThemeService themeService;
  final ServerService serverService;
  final PresenterConfigService presenterConfig;

  const HomeScreen({
    super.key,
    required this.themeService,
    required this.serverService,
    required this.presenterConfig,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final BibleService _bibleService = BibleService();
  late final QuickSearchService _quickSearch = QuickSearchService(
    bibleService: _bibleService,
  );

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final LatestOnly _searches = LatestOnly();
  String _query = '';

  /// Null until the first search finishes, then kept while the next one runs.
  QuickSearchResults? _results;

  String? _versionLabel;
  bool _isCounting = true;
  int? _songCount;

  /// Null until they have been read.
  List<RecentItem>? _recent;
  BibleLanguage? _language;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  /// Runs before the first build and when the Bible language changes.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = context.watch<BibleLanguageService>().language;
    if (language == _language) return;
    _language = language;
    _loadContent();
    _runSearch();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() {
      _versionLabel = 'v${info.version}(${info.buildNumber})';
    });
  }

  /// Each is shown as soon as it is there.
  Future<void> _loadContent() => (_loadSongCount(), _loadRecent()).wait;

  Future<void> _loadSongCount() async {
    final count = await _quickSearch.songCount();
    if (!mounted) return;
    setState(() {
      _songCount = count;
      _isCounting = false;
    });
  }

  Future<void> _loadRecent() async {
    final language = _language!;
    final recent = await _quickSearch.recentItems(language);
    if (!mounted || language != _language) return;
    setState(() => _recent = recent);
  }

  // ---------------------------------------------------------------- search

  void _onQueryChanged(String query) {
    final text = query.trim();
    // Also called for a space, which finds nothing new.
    if (text == _query) return;
    setState(() {
      _query = text;
      if (text.isEmpty) _results = null;
    });
    _runSearch();
  }

  /// Results are shown even if the user has typed on since: they are closer to
  /// what is wanted than the ones before them.
  Future<void> _runSearch() => _searches.run(() async {
    final language = _language!;
    if (!mounted || _query.isEmpty) return;
    final results = await _quickSearch.search(_query, language);
    if (!mounted || _query.isEmpty || language != _language) return;
    setState(() => _results = results);
  });

  void _clearSearch() {
    _searchController.clear();
    _searchFocus.unfocus();
    setState(() {
      _query = '';
      _results = null;
    });
  }

  // --------------------------------------------------------------- opening

  /// Any page can add songs or verses, so those are read again afterwards.
  Future<void> _open(Widget page) async {
    // Or the keyboard would come back along with this screen.
    _searchFocus.unfocus();
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => page),
    );
    if (mounted) await _loadContent();
  }

  void _openPresenter() =>
      _open(PresenterScreen(serverService: widget.serverService));

  void _openPlace(FoundPlace place, {int? verseNumber}) => _open(
    BibleViewBookScreen(
      book: place.book,
      bibleService: _bibleService,
      serverService: widget.serverService,
      initialChapter: place.chapter ?? 1,
      initialVerseNumber: verseNumber,
    ),
  );

  void _openVerse(FoundVerse found) => _openPlace((
    book: found.book,
    chapter: found.verse.chapter,
  ), verseNumber: found.verse.verseNumber);

  Future<void> _openSong(FoundSong found) async {
    final song = await _quickSearch.load(found);
    if (!mounted) return;
    await _open(
      ViewSongScreen(
        song: song,
        remoteId: found.remoteId,
        serverService: widget.serverService,
      ),
    );
  }

  // ------------------------------------------------------------ presenting

  String _referenceFor(FoundVerse found) =>
      '${found.book.nameIn(_language!)} '
      '${found.verse.chapter}:${found.verse.verseNumber}';

  bool _isLive(FoundVerse found) {
    final server = widget.serverService;
    final slide = server.currentSlide;
    return server.isRunning &&
        slide.type == 'bible' &&
        slide.content == found.verse.verseText &&
        slide.metadata?['book'] == _referenceFor(found);
  }

  /// What is recent keeps its order until the user comes back to this
  /// screen, so the buttons don't move while they are being tapped.
  Future<void> _showVerse(FoundVerse found) async {
    _searchFocus.unfocus();
    final server = widget.serverService;
    // The bar along the bottom has the address.
    if (!await startPresenter(context, server, tellAddress: false)) return;
    server.sendMessage(found.verse.verseText, 'bible', {
      'book': _referenceFor(found),
    });
    await _quickSearch.remember(found);
  }

  /// Back leaves the search before it leaves the app. On Android, leaving the
  /// app turns off every screen, so while presenting it asks first.
  Future<void> _onBack() async {
    if (_query.isNotEmpty) return _clearSearch();
    final confirmed = await confirmAction(
      context,
      title: 'Stop presenting?',
      message:
          'Closing the app turns the screens off. To keep them on, use the '
          "phone's Home button instead.",
      confirmLabel: 'Close app',
    );
    if (!confirmed) return;
    await widget.serverService.stopServer();
    await SystemNavigator.pop();
  }

  // ---------------------------------------------------------------- layout

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.serverService,
      builder: (context, page) => PopScope(
        canPop: _query.isEmpty && !widget.serverService.isRunning,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _onBack();
        },
        child: page!,
      ),
      child: Scaffold(
        appBar: _buildAppBar(),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) =>
                _buildBody(isWide: constraints.maxWidth >= 600),
          ),
        ),
        // Here the keyboard covers it, which leaves more room for results.
        bottomNavigationBar: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: LiveBar(
            serverService: widget.serverService,
            onOpenPresenter: _openPresenter,
          ),
        ),
      ),
    );
  }

  AppBar _buildAppBar() {
    final theme = Theme.of(context);
    return AppBar(
      centerTitle: false,
      // Keeps its colour while the list scrolls: the search box between them
      // doesn't change either.
      backgroundColor: theme.colorScheme.surface,
      scrolledUnderElevation: 0,
      title: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Church Presenter'),
            if (_versionLabel case final version?)
              Text(
                version,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
      actions: [
        const CastButton(),
        IconButton(
          icon: const AppIcon(HugeIcons.strokeRoundedSettings02),
          tooltip: 'Settings',
          onPressed: () => _open(
            SettingsScreen(
              themeService: widget.themeService,
              presenterConfig: widget.presenterConfig,
            ),
          ),
        ),
      ],
    );
  }

  static const EdgeInsets _listPadding = EdgeInsets.fromLTRB(16, 8, 16, 16);

  Widget _buildBody({required bool isWide}) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            controller: _searchController,
            focusNode: _searchFocus,
            onChanged: _onQueryChanged,
            autocorrect: false,
            textInputAction: TextInputAction.search,
            decoration: searchInputDecoration(
              hintText: 'Song, verse or first line',
              hasValue: _query.isNotEmpty,
              onClear: _clearSearch,
            ),
          ),
        ),
        Expanded(
          // The verses say which of them is live.
          child: ListenableBuilder(
            listenable: widget.serverService,
            builder: (context, _) {
              if (_query.isNotEmpty) return _buildResults();
              final recent = switch (_recent) {
                null => const [
                  _Heading('Recent'),
                  SkeletonRows(
                    count: 3,
                    hasSubtitle: true,
                    trailing: SkeletonBox(width: 64, height: 36),
                  ),
                ],
                [] => const <Widget>[],
                final items => [
                  const _Heading('Recent'),
                  for (final item in items) _buildRecent(item),
                ],
              };
              if (!isWide || recent.isEmpty) {
                return ListView(
                  padding: _listPadding,
                  children: [
                    _buildTools(),
                    const SizedBox(height: 16),
                    ...recent,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(
                    child: ListView(
                      padding: _listPadding,
                      children: [_buildTools()],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: _listPadding.copyWith(left: 0),
                      children: recent,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildTools() {
    final server = widget.serverService;
    return HomeTools(
      songCount: _songCount,
      isCounting: _isCounting,
      onSongs: () => _open(const BrowseSongsScreen()),
      onBible: () => _open(BibleIndexScreen(serverService: server)),
      onImages: () => _open(PresentImageScreen(serverService: server)),
      onCanvas: () => _open(CanvasScreen(serverService: server)),
      onCelebrations: () => _open(CelebrationsScreen(serverService: server)),
      onBackground: () => _open(BackgroundScreen(serverService: server)),
    );
  }

  Widget _buildRecent(RecentItem item) {
    if (item.song case final song?) {
      return SongTile(title: song.title, onOpen: () => _openSong(song));
    }
    return _buildVerse(item.verse!);
  }

  Widget _buildVerse(FoundVerse found) => VerseTile(
    reference: _referenceFor(found),
    text: found.verse.verseText,
    isLive: _isLive(found),
    onShow: () => _showVerse(found),
    onOpen: () => _openVerse(found),
  );

  Widget _buildResults() {
    final results = _results;
    if (results == null) {
      return const SingleChildScrollView(
        padding: _listPadding,
        child: SkeletonRows(
          count: 6,
          leading: SkeletonBox(width: 24, height: 24),
        ),
      );
    }
    if (results.isEmpty) {
      return MessageView(
        icon: HugeIcons.strokeRoundedSearchRemove,
        title: 'Nothing found for "${results.query}"',
        subtitle: _songCount == 0
            ? 'There are no songs on this device yet. Open Songs to sync them.'
            : 'Web Search, inside Songs, can look for more.',
      );
    }

    final language = _language!;
    return ListView(
      // A new search starts at the top.
      key: ValueKey(results.query),
      padding: _listPadding,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        if (results.verses.isNotEmpty || results.places.isNotEmpty) ...[
          const _Heading('Bible'),
          for (final verse in results.verses) _buildVerse(verse),
          for (final place in results.places)
            _ResultTile(
              icon: HugeIcons.strokeRoundedBookOpenText,
              title: [
                place.book.nameIn(language),
                if (place.chapter case final chapter?) '$chapter',
              ].join(' '),
              onTap: () => _openPlace(place),
            ),
          const SizedBox(height: 16),
        ],
        if (results.songs.isNotEmpty) ...[
          _Heading(results.songsAreClose ? 'Closest songs' : 'Songs'),
          for (final song in results.songs)
            _ResultTile(
              icon: HugeIcons.strokeRoundedMusicNote01,
              title: song.title,
              onTap: () => _openSong(song),
            ),
        ],
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  final String text;

  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    ),
  );
}

class _ResultTile extends StatelessWidget {
  final HugeIconData icon;
  final String title;
  final VoidCallback onTap;

  const _ResultTile({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    leading: AppIcon(icon, color: Theme.of(context).colorScheme.primary),
    title: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
    ),
    trailing: const AppIcon(HugeIcons.strokeRoundedArrowRight01, size: 20),
    onTap: onTap,
  );
}
