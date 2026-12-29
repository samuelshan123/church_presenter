import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../widgets/app_icon.dart';
import 'skeleton.dart';

/// The way into each part of the app. Songs and Bible, which every service
/// uses, are the big ones.
class HomeTools extends StatelessWidget {
  /// Null if there is no database to count them in.
  final int? songCount;
  final bool isCounting;
  final VoidCallback onSongs;
  final VoidCallback onBible;
  final VoidCallback onImages;
  final VoidCallback onCanvas;
  final VoidCallback onCelebrations;
  final VoidCallback onBackground;

  const HomeTools({
    super.key,
    required this.songCount,
    required this.isCounting,
    required this.onSongs,
    required this.onBible,
    required this.onImages,
    required this.onCanvas,
    required this.onCelebrations,
    required this.onBackground,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final count = songCount;

    return Column(
      spacing: 12,
      children: [
        // Tamil letters are taller, so one tile would stand out from the other.
        IntrinsicHeight(
          child: Row(
            spacing: 12,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _BigTile(
                icon: HugeIcons.strokeRoundedMusicNote01,
                label: 'Songs',
                detail: switch (count) {
                  null => isCounting ? null : '',
                  0 => 'None synced yet',
                  1 => '1 song',
                  _ =>
                    '${MaterialLocalizations.of(context).formatDecimal(count)} '
                        'songs',
                },
                background: colorScheme.primaryContainer,
                foreground: colorScheme.onPrimaryContainer,
                onTap: onSongs,
              ),
              _BigTile(
                icon: HugeIcons.strokeRoundedBookOpenText,
                label: 'Bible',
                detail: 'தமிழ், English',
                background: isDark
                    ? const Color(0xFF284777)
                    : const Color(0xFFD6E3FF),
                foreground: isDark
                    ? const Color(0xFFD6E3FF)
                    : const Color(0xFF0F2F5E),
                onTap: onBible,
              ),
            ],
          ),
        ),
        Row(
          spacing: 10,
          children: [
            _SmallTile(
              icon: HugeIcons.strokeRoundedAlbum02,
              label: 'Images',
              color: Colors.green,
              onTap: onImages,
            ),
            _SmallTile(
              icon: HugeIcons.strokeRoundedCanvas,
              label: 'Canvas',
              color: Colors.pink,
              onTap: onCanvas,
            ),
            _SmallTile(
              icon: HugeIcons.strokeRoundedParty,
              label: 'Celebrations',
              color: Colors.deepOrange,
              onTap: onCelebrations,
            ),
            _SmallTile(
              icon: HugeIcons.strokeRoundedImage02,
              label: 'Background',
              color: Colors.teal,
              onTap: onBackground,
            ),
          ],
        ),
      ],
    );
  }
}

class _BigTile extends StatelessWidget {
  final HugeIconData icon;
  final String label;

  /// Null while it is being read.
  final String? detail;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  const _BigTile({
    required this.icon,
    required this.label,
    required this.detail,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Expanded(
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIcon(icon, size: 28, color: foreground),
                const SizedBox(height: 18),
                Text(
                  label,
                  maxLines: 1,
                  style: textTheme.titleMedium?.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: foreground,
                  ),
                ),
                if (detail case final detail?)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      detail,
                      style: textTheme.bodySmall?.copyWith(color: foreground),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Skeleton(
                      child: SkeletonBox(
                        width: 72,
                        height: 10,
                        color: foreground.withValues(alpha: 0.25),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallTile extends StatelessWidget {
  final HugeIconData icon;
  final String label;
  final MaterialColor color;
  final VoidCallback onTap;

  const _SmallTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Material(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 18),
            child: Column(
              spacing: 8,
              children: [
                AppIcon(
                  icon,
                  size: 24,
                  color: theme.brightness == Brightness.dark
                      ? color.shade200
                      : color.shade700,
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontSize: 11.5,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
