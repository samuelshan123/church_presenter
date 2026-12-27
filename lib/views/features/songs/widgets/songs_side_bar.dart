import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../db/models/song_list.dart';
import '../../../widgets/app_icon.dart';

/// Everything in Songs other than the letters: the user's lists, web search and
/// sync. Shown in a drawer on phones and beside the letters on wide screens.
class SongsSideBar extends StatelessWidget {
  const SongsSideBar({
    super.key,
    required this.songCount,
    required this.lists,
    required this.listCounts,
    required this.onAllSongs,
    required this.onList,
    required this.onNewList,
    required this.onEditLists,
    required this.onWebSearch,
    required this.onSync,
  });

  final int songCount;
  final List<SongList> lists;

  /// Songs per list id; a list without songs has no entry.
  final Map<int, int> listCounts;

  final VoidCallback onAllSongs;
  final ValueChanged<SongList> onList;
  final VoidCallback onNewList;
  final VoidCallback onEditLists;
  final VoidCallback onWebSearch;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
    );
    final count = MaterialLocalizations.of(context).formatDecimal(songCount);

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Songs',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(songCount == 1 ? '1 song' : '$count songs', style: muted),
              ],
            ),
          ),
          _SideBarTile(
            icon: HugeIcons.strokeRoundedMusicNote01,
            label: 'All Songs',
            selected: true,
            onTap: onAllSongs,
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'My Songs List',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
                IconButton(
                  icon: const AppIcon(
                    HugeIcons.strokeRoundedPencilEdit02,
                    size: 18,
                  ),
                  tooltip: 'Rename or delete lists',
                  onPressed: onEditLists,
                ),
              ],
            ),
          ),
          for (final list in lists)
            _SideBarTile(
              icon: list.isDefault
                  ? HugeIcons.strokeRoundedStar
                  : HugeIcons.strokeRoundedPlayList,
              label: list.name,
              indent: true,
              trailing: Text('${listCounts[list.id] ?? 0}', style: muted),
              onTap: () => onList(list),
            ),
          _SideBarTile(
            icon: HugeIcons.strokeRoundedAdd01,
            label: 'New list',
            indent: true,
            color: cs.primary,
            onTap: onNewList,
          ),
          const Divider(height: 24, indent: 16, endIndent: 16),
          _SideBarTile(
            icon: HugeIcons.strokeRoundedGlobe02,
            label: 'Web Search (beta)',
            onTap: onWebSearch,
          ),
          _SideBarTile(
            icon: HugeIcons.strokeRoundedRefresh04,
            label: 'Sync Songs',
            onTap: onSync,
          ),
        ],
      ),
    );
  }
}

class _SideBarTile extends StatelessWidget {
  const _SideBarTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
    this.color,
    this.selected = false,
    this.indent = false,
  });

  final HugeIconData icon;
  final String label;
  final VoidCallback onTap;
  final Widget? trailing;
  final Color? color;
  final bool selected;
  final bool indent;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      shape: const StadiumBorder(),
      contentPadding: EdgeInsets.only(left: indent ? 28 : 16, right: 16),
      horizontalTitleGap: 14,
      minLeadingWidth: 0,
      selected: selected,
      selectedTileColor: cs.primaryContainer,
      selectedColor: cs.onPrimaryContainer,
      iconColor: color ?? cs.onSurfaceVariant,
      textColor: color,
      leading: AppIcon(icon, size: indent ? 20 : 22),
      title: Text(
        label,
        style: TextStyle(
          fontSize: indent ? 14 : 15,
          fontWeight: FontWeight.w600,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: trailing,
      onTap: onTap,
    );
  }
}
