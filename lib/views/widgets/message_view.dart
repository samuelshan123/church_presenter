import 'package:flutter/material.dart';
import 'app_icon.dart';

/// Centred icon + text (and an optional button) for empty, error and
/// "nothing here yet" states.
///
/// Scrolls when there isn't room for it — a phone in landscape, or with the
/// keyboard open — instead of overflowing.
class MessageView extends StatelessWidget {
  final HugeIconData icon;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final Widget? action;

  const MessageView({
    super.key,
    required this.icon,
    this.iconColor,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(
              icon,
              size: 64,
              color:
                  iconColor ??
                  theme.colorScheme.onSurface.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}
