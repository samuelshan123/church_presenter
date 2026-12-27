import 'package:flutter/material.dart';

import '../../../../db/database_helper.dart';
import '../../../../db/models/song.dart';
import '../../../../db/models/song_list.dart';
import '../../../../main.dart';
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
/// song library; tapping one opens [SongsByLetterScreen]. Lists, web search and
/// sync are in [SongsSideBar].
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
  const _LetterGrid({required this.onLetter});
  final ValueChanged<String> onLetter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Select a letter to browse Tamil songs',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: GridView.builder(
              physics: const BouncingScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 110,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.15,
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
        child: Center(
          child: Text(
            letter,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: cs.onPrimaryContainer,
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

/// Shows all synced songs whose title starts with [letter].
/// Only `remote_id` + `title` are loaded into the list — no lyrics.
/// Tapping a song fetches its full detail on demand, then opens [ViewSongScreen].
class SongsByLetterScreen extends StatefulWidget {
  const SongsByLetterScreen({super.key, required this.letter});
  final String letter;

  @override
  State<SongsByLetterScreen> createState() => _SongsByLetterScreenState();
}

class _SongsByLetterScreenState extends State<SongsByLetterScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  final TextEditingController _searchCtrl = TextEditingController();

  List<({String remoteId, String title})> _songs = [];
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

  Future<void> _loadTitles({String? search}) async {
    setState(() => _isLoading = true);
    final rows = await _db.getSyncedSongTitlesByFirstLetter(
      widget.letter,
      search: (search == null || search.isEmpty) ? null : search,
    );
    if (mounted) {
      setState(() {
        _songs = rows;
        _isLoading = false;
      });
    }
  }

  void _onSearchChanged() {
    _loadTitles(search: _searchCtrl.text.trim());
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
        title: Text('Songs — ${widget.letter}'),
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
              decoration: searchInputDecoration(
                hintText: 'Search in "${widget.letter}" songs…',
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
                    title: 'No songs found for "${widget.letter}"',
                    subtitle: 'Sync songs first from the Sync Songs page.',
                    action: FilledButton.icon(
                      onPressed: () =>
                          Navigator.push(context, SongSyncScreen.route()),
                      icon: AppIcon(HugeIcons.strokeRoundedRefresh04),
                      label: const Text('Sync Songs'),
                    ),
                  )
                : CustomScrollView(
                    physics: const BouncingScrollPhysics(),
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverToBoxAdapter(
                          child: Text(
                            '${_songs.length} song${_songs.length == 1 ? '' : 's'}',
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
