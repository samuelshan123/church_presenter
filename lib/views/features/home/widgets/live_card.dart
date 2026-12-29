import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';

import '../../../../services/cast_service.dart';
import '../../../../services/server_service.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/start_presenter.dart';
import 'live_slide_view.dart';

/// What the congregation sees right now, with the buttons to clear it and to
/// switch the presenter on and off.
class LiveCard extends StatefulWidget {
  final ServerService serverService;

  /// Opens the page with every address and connected TV.
  final VoidCallback onOpenPresenter;

  const LiveCard({
    super.key,
    required this.serverService,
    required this.onOpenPresenter,
  });

  @override
  State<LiveCard> createState() => _LiveCardState();
}

class _LiveCardState extends State<LiveCard> {
  bool _isStarting = false;

  Future<void> _start() async {
    setState(() => _isStarting = true);
    await startPresenter(context, widget.serverService);
    if (mounted) setState(() => _isStarting = false);
  }

  void _clear() => widget.serverService.sendMessage('', 'text', null);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: ListenableBuilder(
        listenable: widget.serverService,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSlide(),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
              child: _buildControls(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlide() {
    final slide = LiveSlideView(serverService: widget.serverService);
    if (widget.serverService.isRunning) return slide;
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Opacity(opacity: 0.35, child: slide),
          const Text(
            'The screens are off',
            style: TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControls() {
    final server = widget.serverService;
    final buttons = server.isRunning
        ? [
            FilledButton.tonal(
              onPressed: LiveSlideView.hasContent(server) ? _clear : null,
              style: _buttonStyle,
              child: const Text('Clear'),
            ),
            TextButton(
              onPressed: server.stopServer,
              style: _buttonStyle,
              child: const Text('Stop'),
            ),
          ]
        : [
            FilledButton.icon(
              onPressed: _isStarting ? null : _start,
              style: _buttonStyle,
              icon: const AppIcon(HugeIcons.strokeRoundedPlay, size: 18),
              label: const Text('Start'),
            ),
          ];

    return LayoutBuilder(
      builder: (context, constraints) {
        // Small phones and large text have no room for it all on one line.
        final isNarrow =
            constraints.maxWidth < MediaQuery.textScalerOf(context).scale(310);
        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildStatus(),
              const SizedBox(height: 4),
              Row(
                spacing: 8,
                children: [
                  for (final button in buttons) Expanded(child: button),
                ],
              ),
            ],
          );
        }
        return Row(
          spacing: 4,
          children: [
            Expanded(child: _buildStatus()),
            ...buttons,
          ],
        );
      },
    );
  }

  static final ButtonStyle _buttonStyle = TextButton.styleFrom(
    minimumSize: const Size(0, 44),
    padding: const EdgeInsets.symmetric(horizontal: 16),
  );

  Widget _buildStatus() {
    final theme = Theme.of(context);
    final server = widget.serverService;
    final isOn = server.isRunning;
    // A Chromecast is fed separately, see CastService.
    final screens =
        server.connectedClientsCount +
        (context.watch<CastService>().isConnected ? 1 : 0);

    return Tooltip(
      message: 'Addresses and screens',
      child: InkWell(
        onTap: widget.onOpenPresenter,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      spacing: 8,
                      children: [
                        if (isOn)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: screens == 0
                                  ? theme.colorScheme.outline
                                  : theme.brightness == Brightness.dark
                                  ? Colors.deepOrange.shade200
                                  : Colors.deepOrange.shade700,
                            ),
                          ),
                        Flexible(
                          child: Text(
                            !isOn
                                ? 'Not presenting'
                                : switch (screens) {
                                    0 => 'No screens yet',
                                    1 => 'Live on 1 screen',
                                    _ => 'Live on $screens screens',
                                  },
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    // Shrinks rather than truncates: this gets typed into the
                    // display by hand, so the port must stay visible.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        !isOn
                            ? 'Start, then pick a song or verse'
                            : server.serverUrls.isEmpty
                            ? 'No network found'
                            : server.serverUrls.first.replaceFirst(
                                'http://',
                                '',
                              ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              AppIcon(
                HugeIcons.strokeRoundedArrowRight01,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
