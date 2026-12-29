import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../widgets/app_icon.dart';

/// A song among `VerseTile`s, as tall as they are. It only opens, because it
/// has to be stepped through.
class SongTile extends StatelessWidget {
  final String title;
  final VoidCallback onOpen;

  const SongTile({super.key, required this.title, required this.onOpen});

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.only(left: 4),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    title: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
    ),
    subtitle: Row(
      spacing: 4,
      children: [
        AppIcon(
          HugeIcons.strokeRoundedMusicNote01,
          size: 16,
          color: Theme.of(context).colorScheme.primary,
        ),
        const Text('Song'),
      ],
    ),
    // Below the middle of the Show buttons.
    trailing: const SizedBox(
      width: 64,
      child: Center(
        widthFactor: 1,
        child: AppIcon(HugeIcons.strokeRoundedArrowRight01, size: 20),
      ),
    ),
    onTap: onOpen,
  );
}
