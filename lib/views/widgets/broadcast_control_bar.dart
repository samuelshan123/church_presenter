import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'app_icon.dart';

/// Shown above presentable content while the server is running: a [hint] on
/// how to broadcast, then Previous, Next and Clear buttons.
class BroadcastControlBar extends StatelessWidget {
  final String hint;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onClear;
  final bool hasPrevious;
  final bool hasNext;

  const BroadcastControlBar({
    super.key,
    required this.hint,
    required this.onPrevious,
    required this.onNext,
    required this.onClear,
    this.hasPrevious = true,
    this.hasNext = true,
  });

  @override
  Widget build(BuildContext context) {
    // The hint is the first thing to go on short screens (small phones,
    // landscape), where it would crowd out the verses or lyrics themselves.
    final showHint = MediaQuery.sizeOf(context).height >= 500;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showHint) _buildHint(),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              _buildButton(
                icon: HugeIcons.strokeRoundedArrowLeft01,
                label: 'Prev',
                onPressed: hasPrevious ? onPrevious : null,
              ),
              const SizedBox(width: 8),
              _buildButton(
                icon: HugeIcons.strokeRoundedArrowRight01,
                label: 'Next',
                onPressed: hasNext ? onNext : null,
              ),
              const Spacer(),
              _buildButton(
                icon: HugeIcons.strokeRoundedCancel01,
                label: 'Clear',
                onPressed: onClear,
                backgroundColor: Colors.red.shade400,
                foregroundColor: Colors.white,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHint() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      color: Colors.blue.withValues(alpha: 0.1),
      child: Row(
        children: [
          AppIcon(HugeIcons.strokeRoundedTouch01, size: 16, color: Colors.blue),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              hint,
              style: TextStyle(color: Colors.blue.shade700, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildButton({
    required HugeIconData icon,
    required String label,
    required VoidCallback? onPressed,
    Color? backgroundColor,
    Color? foregroundColor,
  }) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: AppIcon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 13)),
      style: ElevatedButton.styleFrom(
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}
