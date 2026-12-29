import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../services/server_service.dart';
import 'app_icon.dart';
import 'start_presenter.dart';

/// Shown above presentable content: Previous, Next and Clear buttons with a
/// [hint] on how to broadcast, or a Start button while the presenter is off.
class BroadcastControlBar extends StatefulWidget {
  final ServerService serverService;

  /// The presenter was started from here: time to send what is selected.
  final VoidCallback onStarted;
  final String hint;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onClear;
  final bool hasPrevious;
  final bool hasNext;

  const BroadcastControlBar({
    super.key,
    required this.serverService,
    required this.onStarted,
    required this.hint,
    required this.onPrevious,
    required this.onNext,
    required this.onClear,
    this.hasPrevious = true,
    this.hasNext = true,
  });

  @override
  State<BroadcastControlBar> createState() => _BroadcastControlBarState();
}

class _BroadcastControlBarState extends State<BroadcastControlBar> {
  static const Duration _restTime = Duration(milliseconds: 800);

  bool _isStarting = false;

  /// Clear takes the place of Start, so for a moment nothing here can be
  /// tapped: a double tap on Start must not clear the screens again.
  bool _isResting = false;
  Timer? _restTimer;

  @override
  void dispose() {
    _restTimer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _isStarting = true;
      _isResting = true;
    });
    final started = await startPresenter(context, widget.serverService);
    if (!mounted) return;
    setState(() => _isStarting = false);
    _restTimer = Timer(_restTime, () => setState(() => _isResting = false));
    if (started) widget.onStarted();
  }

  @override
  Widget build(BuildContext context) {
    // The hint is the first thing to go on short screens (small phones,
    // landscape), where it would crowd out the verses or lyrics themselves.
    final showHint = MediaQuery.sizeOf(context).height >= 500;

    return AbsorbPointer(
      absorbing: _isResting,
      // A TV or a cable can start the presenter as well.
      child: ListenableBuilder(
        listenable: widget.serverService,
        builder: (context, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: widget.serverService.isRunning
              ? [if (showHint) _buildHint(), _buildPanel(_buildControls())]
              : [_buildPanel(_buildStart(showHint: showHint))],
        ),
      ),
    );
  }

  Widget _buildPanel(Widget child) {
    return Container(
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
      child: child,
    );
  }

  Widget _buildStart({required bool showHint}) {
    final theme = Theme.of(context);
    return Row(
      spacing: 12,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Not presenting',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (showHint)
                Text(
                  'The screens are off',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        FilledButton(
          onPressed: _isStarting ? null : _start,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 36),
            visualDensity: VisualDensity.standard,
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          child: const Text('Start'),
        ),
      ],
    );
  }

  /// Shrinks on a small phone with large text rather than running off the side.
  Widget _buildControls() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      spacing: 8,
      children: [
        Flexible(
          flex: 2,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              spacing: 8,
              children: [
                _buildButton(
                  icon: HugeIcons.strokeRoundedArrowLeft01,
                  label: 'Prev',
                  onPressed: widget.hasPrevious ? widget.onPrevious : null,
                ),
                _buildButton(
                  icon: HugeIcons.strokeRoundedArrowRight01,
                  label: 'Next',
                  onPressed: widget.hasNext ? widget.onNext : null,
                ),
              ],
            ),
          ),
        ),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: _buildButton(
              icon: HugeIcons.strokeRoundedCancel01,
              label: 'Clear',
              onPressed: widget.onClear,
              backgroundColor: Colors.red.shade400,
              foregroundColor: Colors.white,
            ),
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
              widget.hint,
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
