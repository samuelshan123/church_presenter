import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../models/celebration.dart';
import '../../../widgets/app_icon.dart';

/// Bottom bar of the celebration screens: one-tap effects, then the buttons
/// that put a slide on the displays and take it off.
class LiveBar extends StatelessWidget {
  /// Null while the presenter is off, which greys the effects out.
  final ValueChanged<SlideEffect>? onFire;

  /// Null hides the button.
  final VoidCallback? onStop;
  final VoidCallback? onPresent;
  final String presentLabel;

  const LiveBar({
    super.key,
    required this.onFire,
    required this.onStop,
    this.onPresent,
    this.presentLabel = 'Present',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // As in BroadcastControlBar, the hint goes first on short screens.
    final isShort = MediaQuery.sizeOf(context).height < 500;

    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, isShort ? 6 : 10, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!isShort) ...[
                Text(
                  onFire != null
                      ? 'Tap to fire on the screen now'
                      : 'Present a slide to use these effects',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
              ],
              LayoutBuilder(
                builder: (context, constraints) {
                  final effects = Row(
                    spacing: 8,
                    children: [
                      for (final effect in SlideEffect.bursts)
                        Expanded(
                          child: _buildFireButton(effect, isShort: isShort),
                        ),
                    ],
                  );
                  if (onPresent == null && onStop == null) return effects;
                  if (constraints.maxWidth < 600) {
                    return Column(
                      spacing: 8,
                      children: [effects, _buildSlideButtons()],
                    );
                  }
                  return Row(
                    spacing: 16,
                    children: [
                      Expanded(child: effects),
                      Expanded(child: _buildSlideButtons()),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSlideButtons() => Row(
    spacing: 8,
    children: [
      if (onPresent != null)
        Expanded(
          flex: 2,
          child: FilledButton.icon(
            onPressed: onPresent,
            icon: AppIcon(HugeIcons.strokeRoundedPlay),
            label: _fitted(presentLabel),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          ),
        ),
      if (onStop != null)
        Expanded(
          child: OutlinedButton(
            onPressed: onStop,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: _fitted('Stop'),
          ),
        ),
    ],
  );

  Widget _buildFireButton(SlideEffect effect, {required bool isShort}) {
    final onFire = this.onFire;
    return FilledButton.tonal(
      onPressed: onFire == null ? null : () => onFire(effect),
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(effect.icon, size: 22, semanticLabel: effect.label),
          if (!isShort)
            ExcludeSemantics(
              child: _fitted(
                effect.label,
                style: const TextStyle(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _fitted(String text, {TextStyle? style}) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, maxLines: 1, style: style),
  );
}
