import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../services/cast_service.dart';
import '../../../../services/server_service.dart';
import '../../../widgets/start_presenter.dart';
import 'live_slide_view.dart';

/// What the congregation sees right now, in one line for the bottom of the
/// screen, with one button for what comes next: start the presenter, clear the
/// screens, or stop once they are clear.
class LiveBar extends StatefulWidget {
  final ServerService serverService;

  /// Opens the page with every address and connected TV.
  final VoidCallback onOpenPresenter;

  const LiveBar({
    super.key,
    required this.serverService,
    required this.onOpenPresenter,
  });

  @override
  State<LiveBar> createState() => _LiveBarState();
}

class _LiveBarState extends State<LiveBar> {
  static const Duration _restTime = Duration(milliseconds: 800);

  /// What the button just did, while it rests.
  String? _pressed;
  Timer? _restTimer;

  @override
  void dispose() {
    _restTimer?.cancel();
    super.dispose();
  }

  /// The button rests after each press, because it then does something else: a
  /// double tap on Clear must not turn every screen off.
  Future<void> _press(String label, Future<void> Function() action) async {
    setState(() => _pressed = label);
    try {
      await action();
    } finally {
      if (mounted) {
        _restTimer = Timer(_restTime, () => setState(() => _pressed = null));
      }
    }
  }

  Future<void> _start() =>
      startPresenter(context, widget.serverService, tellAddress: false);

  Future<void> _clear() async =>
      widget.serverService.sendMessage('', 'text', null);

  /// A name for what is showing, or null if nothing is.
  String? _showing() {
    if (!LiveSlideView.hasContent(widget.serverService)) return null;
    final slide = widget.serverService.currentSlide;
    final firstLine = slide.content.trim().split('\n').first;
    return switch (slide.type) {
      'image' => 'Image',
      'bible' => (slide.metadata?['book'] as String?) ?? firstLine,
      _ => firstLine.isEmpty ? 'Celebration' : firstLine,
    };
  }

  @override
  Widget build(BuildContext context) {
    // A Chromecast is fed separately, see CastService.
    final castScreens = context.watch<CastService>().isConnected ? 1 : 0;
    return ListenableBuilder(
      listenable: widget.serverService,
      builder: (context, _) {
        final server = widget.serverService;
        final colorScheme = Theme.of(context).colorScheme;
        final isOn = server.isRunning;
        final isClear = !LiveSlideView.hasContent(server);
        final (label, action) = switch (isOn) {
          false => ('Start', _start),
          true when isClear => ('Stop', server.stopServer),
          true => ('Clear', _clear),
        };

        return Material(
          color: isOn
              ? colorScheme.primaryContainer
              : colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: 'Addresses and screens',
                  child: InkWell(
                    onTap: widget.onOpenPresenter,
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        spacing: 12,
                        children: [
                          _buildSlide(),
                          Expanded(
                            child: _buildText(
                              server.connectedClientsCount + castScreens,
                              isOn
                                  ? colorScheme.onPrimaryContainer
                                  : colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: FilledButton(
                  onPressed: _pressed == null
                      ? () => _press(label, action)
                      : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    visualDensity: VisualDensity.standard,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    // Stop looks different, as it takes the place of Clear.
                    backgroundColor: isOn && isClear
                        ? colorScheme.surface
                        : null,
                    foregroundColor: isOn && isClear
                        ? colorScheme.onSurface
                        : null,
                  ),
                  child: Text(_pressed ?? label),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSlide() {
    // Small phones and large text need the room for the words.
    final isNarrow =
        MediaQuery.sizeOf(context).width <
        MediaQuery.textScalerOf(context).scale(360);
    return Container(
      width: isNarrow ? 64 : 96,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Opacity(
        opacity: widget.serverService.isRunning ? 1 : 0.35,
        child: LiveSlideView(serverService: widget.serverService),
      ),
    );
  }

  Widget _buildText(int screens, Color color) {
    final textTheme = Theme.of(context).textTheme;
    final server = widget.serverService;
    final showing = _showing();
    final (title, detail) = switch (screens) {
      _ when !server.isRunning => ('Not presenting', 'The screens are off'),
      // The address is what is needed next.
      0 when showing == null => (
        'No screens yet',
        server.serverUrls.isEmpty
            ? 'No network found'
            : server.serverUrls.first.replaceFirst('http://', ''),
      ),
      0 => (showing!, 'No screens yet'),
      1 => (showing ?? 'Nothing showing', 'Live on 1 screen'),
      _ => (showing ?? 'Nothing showing', 'Live on $screens screens'),
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
        // Shrinks rather than truncates: the address gets typed into the
        // display by hand, so the port must stay visible.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            detail,
            style: textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
