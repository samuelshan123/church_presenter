import 'package:flutter/material.dart';
import '../../../../db/database_helper.dart';
import '../../../../db/models/song.dart';
import '../../../../db/models/song_list.dart';
import '../../../../services/server_service.dart';
import '../../../widgets/broadcast_control_bar.dart';
import '../../../widgets/list_sheet.dart';
import '../../../widgets/presenter_settings_panel.dart';
import '../../../widgets/name_sheet.dart';
import '../utils/section_broadcast_controller.dart';
import '../utils/song_section_parser.dart';
import '../widgets/song_section_tile.dart';
import 'package:hugeicons/hugeicons.dart';
import '../../../widgets/app_icon.dart';

class ViewSongScreen extends StatefulWidget {
  final Song song;

  /// Where a synced [song] comes from, as it has no id of its own.
  final String? remoteId;
  final ServerService? serverService;

  const ViewSongScreen({
    super.key,
    required this.song,
    this.remoteId,
    this.serverService,
  });

  @override
  State<ViewSongScreen> createState() => _ViewSongScreenState();
}

class _ViewSongScreenState extends State<ViewSongScreen>
    with SectionBroadcastController<ViewSongScreen> {
  List<String> _sections = [];
  final DatabaseHelper _db = DatabaseHelper.instance;

  @override
  ServerService? get serverService => widget.serverService;

  @override
  List<String> get sections => _sections;

  @override
  void dispose() {
    disposeSectionBroadcastListener();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _sections = parseSongSections(widget.song.content);
    initSectionBroadcastListener();
    _remember();
  }

  /// For the recent songs on the home screen.
  void _remember() {
    final Song(:id) = widget.song;
    if (id == null && widget.remoteId == null) return;
    // Windows and Linux have no database, and the song works without it.
    _db.insertSongHistory(songId: id, remoteId: widget.remoteId).ignore();
  }

  Future<void> _showAddToListDialog() async {
    // If this is a synced/remote song (no local id), save it locally first
    Song song = widget.song;
    if (song.id == null) {
      song = await _db.createSong(song);
    }

    final lists = await _db.readAllSongLists();
    final memberListIds = await _db.getListIdsContainingSong(song.id!);
    final membership = {
      for (final list in lists) list.id!: memberListIds.contains(list.id!),
    };

    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => _AddToListSheet(
        songId: song.id!,
        lists: lists,
        initialMembership: membership,
        db: _db,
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
        title: Text(widget.song.title),
        elevation: 0,
        actions: [
          IconButton(
            icon: AppIcon(HugeIcons.strokeRoundedFavourite),
            tooltip: 'Add to List',
            onPressed: _showAddToListDialog,
          ),
          const PresenterSettingsButton(),
        ],
      ),
      body: Column(
        children: [
          if (serverService case final server?)
            BroadcastControlBar(
              serverService: server,
              onStarted: resendSection,
              hint: 'Tap any section to broadcast to connected devices',
              onPrevious: previousSection,
              onNext: nextSection,
              onClear: clearBroadcast,
              hasPrevious: hasPreviousSection,
              hasNext: hasNextSection,
            ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _sections.length,
              itemBuilder: (context, index) => SongSectionTile(
                text: _sections[index],
                isSelected: selectedSectionIndex == index,
                onTap: () => selectSection(index),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddToListSheet extends StatefulWidget {
  final int songId;
  final List<SongList> lists;
  final Map<int, bool> initialMembership;
  final DatabaseHelper db;

  const _AddToListSheet({
    required this.songId,
    required this.lists,
    required this.initialMembership,
    required this.db,
  });

  @override
  State<_AddToListSheet> createState() => _AddToListSheetState();
}

class _AddToListSheetState extends State<_AddToListSheet> {
  late List<SongList> _lists;
  late Map<int, bool> _membership;

  @override
  void initState() {
    super.initState();
    _lists = List.from(widget.lists);
    _membership = Map.from(widget.initialMembership);
  }

  Future<void> _toggleList(SongList list) async {
    final alreadyIn = _membership[list.id!] ?? false;
    if (alreadyIn) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Already in "${list.name}"'),
            duration: const Duration(seconds: 1),
          ),
        );
      }
      return;
    }

    final added = await widget.db.addSongToList(list.id!, widget.songId);
    if (added) {
      setState(() => _membership[list.id!] = true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Added to "${list.name}"'),
            duration: const Duration(seconds: 1),
          ),
        );
      }
    }
  }

  Future<void> _createAndAddToList() async {
    final name = await showNameSheet(
      context,
      label: 'List Name',
      title: 'New List',
      confirmLabel: 'Create',
    );

    if (name == null || name.trim().isEmpty) return;

    final newList = await widget.db.createSongList(SongList(name: name.trim()));
    await widget.db.addSongToList(newList.id!, widget.songId);

    setState(() {
      _lists.add(newList);
      _membership[newList.id!] = true;
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Created "${newList.name}" and added song'),
          duration: const Duration(seconds: 1),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListSheet(
      title: 'Add to List',
      trailing: TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Done'),
      ),
      body: _lists.isEmpty
          ? const Center(child: Text('No lists yet. Create one below.'))
          : ListView.builder(
              itemCount: _lists.length,
              itemBuilder: (context, index) {
                final list = _lists[index];
                final inList = _membership[list.id!] ?? false;
                return ListTile(
                  leading: AppIcon(
                    list.isDefault
                        ? HugeIcons.strokeRoundedStar
                        : HugeIcons.strokeRoundedPlayList,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: Text(list.name),
                  trailing: inList
                      ? AppIcon(
                          HugeIcons.strokeRoundedCheckmarkCircle02,
                          color: Theme.of(context).colorScheme.primary,
                        )
                      : AppIcon(HugeIcons.strokeRoundedPlusSignCircle),
                  onTap: () => _toggleList(list),
                );
              },
            ),
      footer: ListTile(
        leading: AppIcon(HugeIcons.strokeRoundedFolderAdd),
        title: const Text('Create New List'),
        onTap: _createAndAddToList,
      ),
    );
  }
}
