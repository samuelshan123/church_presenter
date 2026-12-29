import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../db/database_helper.dart';
import '../../../../db/models/song.dart';
import '../../../../db/models/song_list.dart';
import '../../../../db/title_search.dart';
import '../../../../main.dart';
import '../../../../utils/latest_only.dart';
import '../widgets/songs_side_bar.dart';
import 'my_songs_list_screen.dart';
import 'song_sync_screen.dart';
import 'view_list_songs_screen.dart';
import 'view_song_screen.dart';
import 'web/web_search_screen.dart';
import 'package:hugeicons/hugeicons.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/message_view.dart';
import '../../../widgets/name_sheet.dart';
import '../../../widgets/search_input_decoration.dart';

// ---------------------------------------------------------------------------
// Tamil letter index
// ---------------------------------------------------------------------------

const List<String> _kTamilAlphabet = [
  'அ',
  'ஆ',
  'இ',
  'ஈ',
  'உ',
  'ஊ',
  'எ',
  'ஏ',
  'ஐ',
  'ஒ',
  'ஓ',
  'க',
  'ச',
  'ஜ',
  'ஞ',
  'ட',
  'த',
  'ந',
  'ப',
  'ம',
  'ய',
  'ர',
  'ல',
  'வ',
  'ஷ',
  'ஸ',
  'ஸ்ரீ',
  'ஹ',
];

// ---------------------------------------------------------------------------
// BrowseSongsScreen — Tamil alphabet grid index
// ---------------------------------------------------------------------------

/// Opened by the Songs tile: a responsive grid of Tamil letters for the synced
/// song library; tapping one opens [SongsByLetterScreen], and so does the search
/// box above them. Lists, web search and sync are in [SongsSideBar].
class BrowseSongsScreen extends StatefulWidget {
  const BrowseSongsScreen({super.key});

  @override
  State<BrowseSongsScreen> createState() => _BrowseSongsScreenState();
}

class _BrowseSongsScreenState extends State<BrowseSongsScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey();

  int _songCount = 0;
  List<SongList> _lists = [];
  Map<int, int> _listCounts = {};

  @override
  void initState() {
    super.initState();
    _loadSideBar();
  }

  Future<void> _loadSideBar() async {
    final (songCount, lists, listCounts) = await (
      _db.getSyncedSongCount(),
      _db.readAllSongLists(),
      _db.getSongCountsByList(),
    ).wait;
    if (!mounted) return;
    setState(() {
      _songCount = songCount;
      _lists = lists;
      _listCounts = listCounts;
    });
  }

  void _closeSideBar() => _scaffoldKey.currentState?.closeEndDrawer();

  /// Opens a page over the letters. Any of them can change the lists or the
  /// song count, so the side bar is reloaded afterwards.
  Future<void> _open(Widget page) async {
    _closeSideBar();
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => page),
    );
    if (mounted) await _loadSideBar();
  }

  Future<void> _createList() async {
    final name = await showNameSheet(
      context,
      label: 'List Name',
      title: 'New List',
      confirmLabel: 'Create',
    );
    if (name == null || name.trim().isEmpty) return;
    await _db.createSongList(SongList(name: name.trim()));
    if (mounted) await _loadSideBar();
  }

  @override
  Widget build(BuildContext context) {
    // Tablets and computers have room to keep the side bar open; a phone on its
    // side is wide enough but too short.
    final size = MediaQuery.sizeOf(context);
    final isWide = size.width >= 840 && size.height >= 500;
    final sideBar = SongsSideBar(
      songCount: _songCount,
      lists: _lists,
      listCounts: _listCounts,
      onAllSongs: _closeSideBar,
      onList: (list) => _open(ViewListSongsScreen(songList: list)),
      onNewList: _createList,
      onEditLists: () => _open(const MySongsListScreen()),
      onWebSearch: () =>
          _open(WebSearchScreen(serverService: globalServerService)),
      onSync: () => _open(const SongSyncScreen()),
    );
    final letters = _LetterGrid(
      onLetter: (letter) => _open(SongsByLetterScreen(letter: letter)),
      onSearch: () => _open(const SongsByLetterScreen.all()),
    );

    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        title: const Text('All Songs'),
        centerTitle: true,
        actions: [
          if (!isWide)
            IconButton(
              icon: const AppIcon(HugeIcons.strokeRoundedMenu01),
              tooltip: 'Lists, web search and sync',
              onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
            ),
        ],
      ),
      endDrawer: isWide ? null : Drawer(child: sideBar),
      // A sync keeps running after its page is closed, so the count may have
      // moved on since the last load.
      onEndDrawerChanged: (isOpen) {
        if (isOpen) _loadSideBar();
      },
      body: isWide
          ? Row(
              children: [
                SizedBox(
                  width: 300,
                  child: Material(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    child: sideBar,
                  ),
                ),
                Expanded(child: letters),
              ],
            )
          : letters,
    );
  }
}

class _LetterGrid extends StatelessWidget {
  const _LetterGrid({required this.onLetter, required this.onSearch});
  final ValueChanged<String> onLetter;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Only looks like a search box: typing happens on the page it opens.
          TextField(
            readOnly: true,
            canRequestFocus: false,
            onTap: onSearch,
            decoration: searchInputDecoration(
              hintText: _kSearchAllHint,
              hasValue: false,
              onClear: () {},
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Select a letter to browse Tamil songs',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => GridView.builder(
                physics: const BouncingScrollPhysics(),
                // Five on a phone, more where there is room.
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: max(5, constraints.maxWidth ~/ 80),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1.1,
                ),
                itemCount: _kTamilAlphabet.length,
                itemBuilder: (context, index) {
                  final letter = _kTamilAlphabet[index];
                  return _LetterTile(
                    letter: letter,
                    onTap: () => onLetter(letter),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Letter tile
// ---------------------------------------------------------------------------

class _LetterTile extends StatelessWidget {
  const _LetterTile({required this.letter, required this.onTap});
  final String letter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.primaryContainer,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              letter,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: cs.onPrimaryContainer,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// SongsByLetterScreen — lightweight title-only list
// ---------------------------------------------------------------------------

const String _kSearchAllHint = 'Tamil, Tanglish or a line of the song';

/// Shows all synced songs whose title starts with [letter], or searches every
/// synced song if it is empty.
/// Only `remote_id` + `title` are loaded into the list — no lyrics.
/// Tapping a song fetches its full detail on demand, then opens [ViewSongScreen].
class SongsByLetterScreen extends StatefulWidget {
  const SongsByLetterScreen({super.key, required this.letter});
  const SongsByLetterScreen.all({super.key}) : letter = '';
  final String letter;

  @override
  State<SongsByLetterScreen> createState() => _SongsByLetterScreenState();
}

class _SongsByLetterScreenState extends State<SongsByLetterScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  final TextEditingController _searchCtrl = TextEditingController();
  final LatestOnly _searches = LatestOnly();
  String _search = '';

  List<({String remoteId, String title})> _songs = [];

  /// The search that found [_songs], which the user may have added to since.
  String _songsFor = '';

  /// Nothing matched, so [_songs] are the ones that sound most like it.
  bool _songsAreClose = false;
  bool _isLoading = true;
  String? _openingId; // tracks which row is being opened

  @override
  void initState() {
    super.initState();
    _loadTitles();
    _searchCtrl.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool get _isAll => widget.letter.isEmpty;

  /// The songs already listed stay until the new ones are here.
  Future<void> _loadTitles() => _searches.run(() async {
    if (!mounted) return;
    final search = _search;
    var isClose = false;
    var songs = search.isEmpty
        ? await _db.getSyncedSongTitlesByFirstLetter(widget.letter)
        : await _find(TitleSearch(search));
    if (songs.isEmpty) {
      if (TitleSearch.close(search) case final close?) {
        songs = await _find(close);
        isClose = songs.isNotEmpty;
      }
    }
    if (!mounted) return;
    setState(() {
      _songs = songs;
      _songsFor = search;
      _songsAreClose = isClose;
      _isLoading = false;
    });
  });

  Future<List<({String remoteId, String title})>> _find(TitleSearch search) =>
      _db.searchSyncedSongTitles(search, letter: widget.letter);

  /// Also called when only the cursor moves.
  void _onSearchChanged() {
    final search = _searchCtrl.text.trim();
    if (search == _search) return;
    setState(() => _search = search);
    _loadTitles();
  }

  Future<void> _openSong(String remoteId, String title) async {
    if (_openingId != null) return;
    setState(() => _openingId = remoteId);
    try {
      final detail = await _db.getSyncedSongDetailById(remoteId);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ViewSongScreen(
            song: Song(
              title: detail?.title ?? title,
              content: detail?.lyrics ?? '',
            ),
            remoteId: remoteId,
            serverService: globalServerService,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _openingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isAll ? 'Search Songs' : 'Songs — ${widget.letter}'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: AppIcon(HugeIcons.strokeRoundedRefresh04),
            tooltip: 'Sync Songs',
            onPressed: () => Navigator.push(context, SongSyncScreen.route()),
          ),
        ],
      ),
      body: Column(
        children: [
          // Search bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              autofocus: _isAll,
              autocorrect: false,
              decoration: searchInputDecoration(
                hintText: _isAll
                    ? _kSearchAllHint
                    : 'Search in "${widget.letter}" songs…',
                hasValue: _searchCtrl.text.isNotEmpty,
                onClear: _searchCtrl.clear,
              ),
            ),
          ),

          // Song list
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _songs.isEmpty
                ? MessageView(
                    icon: HugeIcons.strokeRoundedMusicNoteSquare01,
                    title: _isAll
                        ? 'No songs found'
                        : 'No songs found for "${widget.letter}"',
                    subtitle: 'Sync songs first from the Sync Songs page.',
                    action: FilledButton.icon(
                      onPressed: () =>
                          Navigator.push(context, SongSyncScreen.route()),
                      icon: AppIcon(HugeIcons.strokeRoundedRefresh04),
                      label: const Text('Sync Songs'),
                    ),
                  )
                : CustomScrollView(
                    // A new search starts at the top.
                    key: ValueKey(_songsFor),
                    physics: const BouncingScrollPhysics(),
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverToBoxAdapter(
                          child: Text(
                            _songsAreClose
                                ? 'Closest songs'
                                : '${_songs.length} song${_songs.length == 1 ? '' : 's'}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                        sliver: SliverList.separated(
                          itemCount: _songs.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 6),
                          itemBuilder: (context, index) {
                            final s = _songs[index];
                            final isOpening = _openingId == s.remoteId;
                            return Card(
                              margin: EdgeInsets.zero,
                              child: ListTile(
                                dense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 4,
                                ),
                                leading: CircleAvatar(
                                  radius: 18,
                                  backgroundColor: cs.primary.withValues(
                                    alpha: 0.1,
                                  ),
                                  child: Text(
                                    s.title.isNotEmpty ? s.title[0] : '?',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: cs.primary,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  s.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: isOpening
                                    ? SizedBox.square(
                                        dimension: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: cs.primary,
                                        ),
                                      )
                                    : AppIcon(
                                        HugeIcons.strokeRoundedArrowRight01,
                                        size: 20,
                                      ),
                                onTap: () => _openSong(s.remoteId, s.title),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
