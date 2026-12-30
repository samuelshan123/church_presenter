import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../services/cast_service.dart';
import '../../../../services/external_display_service.dart';
import '../../../../services/local_name_service.dart';
import '../../../widgets/cast_button.dart';
import '../../../../services/server_service.dart';
import '../widgets/display_name_sheet.dart';
import 'test_page.dart';
import 'package:hugeicons/hugeicons.dart';
import '../../../widgets/app_icon.dart';

class PresenterScreen extends StatefulWidget {
  final ServerService serverService;

  const PresenterScreen({super.key, required this.serverService});

  @override
  State<PresenterScreen> createState() => _PresenterScreenState();
}

class _PresenterScreenState extends State<PresenterScreen> {
  bool _showAllUrls = false;

  @override
  void initState() {
    super.initState();
    widget.serverService.addListener(_onServerStateChanged);
  }

  void _onServerStateChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.serverService.removeListener(_onServerStateChanged);
    // Don't dispose the service, it's global
    super.dispose();
  }

  Future<void> _toggleServer() async {
    if (widget.serverService.isRunning) {
      await widget.serverService.stopServer();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('🛑 Server stopped')));
      }
    } else {
      final success = await widget.serverService.startServer();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success
                  ? '✅ Server started on ${widget.serverService.serverUrl}'
                  : '❌ Failed to start server',
            ),
          ),
        );
      }
    }
  }

  void _copyUrl(String url) {
    Clipboard.setData(ClipboardData(text: url));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('📋 Copied: $url')));
  }

  /// The name that stays the same, the primary URL for displays that can't open
  /// a name, and, behind an expander, any other addresses this device is
  /// listening on. Addresses arrive ranked best-first from ServerService.
  List<Widget> _buildUrlSection() {
    final urls = widget.serverService.serverUrlsWithLabels;
    if (urls.isEmpty) return const [];

    final primary = urls.first;
    final others = urls.skip(1).toList();
    final nameUrl = context.watch<LocalNameService>().url;

    return [
      if (nameUrl != null) ...[
        _buildUrlTile(
          'Try this first',
          nameUrl,
          onEdit: () => changeDisplayName(context),
        ),
        _buildUrlTile('If that does not open', primary.url),
      ] else
        _buildUrlTile(
          primary.isRecommended
              ? '${primary.label} · Recommended'
              : primary.label,
          primary.url,
        ),
      if (others.isNotEmpty) ...[
        const SizedBox(height: 4),
        InkWell(
          onTap: () => setState(() => _showAllUrls = !_showAllUrls),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    _showAllUrls
                        ? 'Hide other addresses'
                        : 'Other addresses (${others.length})',
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ),
                AppIcon(
                  _showAllUrls
                      ? HugeIcons.strokeRoundedArrowUp01
                      : HugeIcons.strokeRoundedArrowDown01,
                  size: 18,
                  color: Colors.white70,
                ),
              ],
            ),
          ),
        ),
        if (_showAllUrls) ...others.map((i) => _buildUrlTile(i.label, i.url)),
      ],
    ];
  }

  /// The address has the full width to itself, below the buttons: it gets
  /// typed into the display device by hand, so on a small phone or with a long
  /// name it takes another line rather than shrinking.
  Widget _buildUrlTile(String label, String url, {VoidCallback? onEdit}) {
    Widget button(String tooltip, HugeIconData icon, VoidCallback onPressed) =>
        IconButton(
          onPressed: onPressed,
          tooltip: tooltip,
          visualDensity: VisualDensity.compact,
          icon: AppIcon(icon, size: 20, color: Colors.white),
        );

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Container(
        padding: const EdgeInsets.only(left: 12, bottom: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(fontSize: 11, color: Colors.white),
                  ),
                ),
                if (onEdit != null)
                  button(
                    'Change the name',
                    HugeIcons.strokeRoundedPencilEdit02,
                    onEdit,
                  ),
                button(
                  'Copy URL',
                  HugeIcons.strokeRoundedCopy01,
                  () => _copyUrl(url),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Text(
                url,
                style: const TextStyle(
                  fontSize: 15,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _navigateToTest() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TestPage(serverService: widget.serverService),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isRunning = widget.serverService.isRunning;
    // White on the green "running" gradient; theme colours on the neutral
    // "offline" card so it stays legible in both light and dark mode.
    final statusForeground = isRunning
        ? Colors.white
        : colorScheme.onSurfaceVariant;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Presenter'),
        elevation: 0,
        actions: [
          const CastButton(),
          if (widget.serverService.isRunning)
            IconButton(
              icon: AppIcon(HugeIcons.strokeRoundedTestTube01),
              tooltip: 'Test Message',
              onPressed: _navigateToTest,
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Server Status Card
            Card(
              margin: EdgeInsets.zero,
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: widget.serverService.isRunning
                        ? [Colors.green.shade400, Colors.teal.shade600]
                        : [
                            colorScheme.surfaceContainerHighest,
                            colorScheme.surfaceContainerHigh,
                          ],
                  ),
                ),
                child: Column(
                  children: [
                    AppIcon(
                      widget.serverService.isRunning
                          ? HugeIcons.strokeRoundedWifiConnected01
                          : HugeIcons.strokeRoundedWifiDisconnected01,
                      size: 56,
                      color: statusForeground,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.serverService.isRunning
                          ? 'Presenter Running'
                          : 'Presenter Offline',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: statusForeground,
                      ),
                    ),
                    if (!isRunning) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Start the presenter to get a display URL',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: statusForeground),
                      ),
                    ],
                    if (widget.serverService.isRunning) ...[
                      const SizedBox(height: 8),
                      ..._buildUrlSection(),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Control Buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _toggleServer,
                    icon: AppIcon(
                      widget.serverService.isRunning
                          ? HugeIcons.strokeRoundedStop
                          : HugeIcons.strokeRoundedPlay,
                    ),
                    label: Text(
                      widget.serverService.isRunning
                          ? 'Stop Presenter'
                          : 'Start Presenter',
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: widget.serverService.isRunning
                          ? Colors.red
                          : Colors.green,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            if (context.watch<CastService>().isConnected) ...[
              _buildConnectedCard(
                icon: HugeIcons.strokeRoundedCast,
                title:
                    'Casting to '
                    '${context.watch<CastService>().deviceName ?? 'TV'}',
                subtitle: 'Everything you present also appears on this TV.',
                onTap: () => showCastSheet(context),
              ),
              const SizedBox(height: 16),
            ],

            if (context.watch<ExternalDisplayService>().isConnected) ...[
              _buildConnectedCard(
                icon: HugeIcons.strokeRoundedTv01,
                title: 'TV connected',
                subtitle:
                    'The HDMI / AirPlay screen is showing the live slides '
                    'full-screen.',
              ),
              const SizedBox(height: 16),
            ],

            // Information Cards
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AppIcon(
                          HugeIcons.strokeRoundedInformationCircle,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'How to Use',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildInfoItem(
                      '1.',
                      'Tap "Start Presenter" to start the server',
                    ),
                    _buildInfoItem(
                      '2.',
                      'Open the URL in a browser on the display device',
                    ),
                    _buildInfoItem(
                      '3.',
                      'Use the test button (top right) to send a message',
                    ),
                    _buildInfoItem(
                      '4.',
                      'Messages will appear on all connected devices',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Current Message Display
            if (widget.serverService.currentMessage != null) ...[
              Card(
                margin: EdgeInsets.zero,
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AppIcon(
                            HugeIcons.strokeRoundedMessage01,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'Current Message',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.serverService.currentMessage!,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Tells the user another screen (Cast, HDMI, AirPlay) is showing the slides.
  Widget _buildConnectedCard({
    required HugeIconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final foreground = colorScheme.onSecondaryContainer;
    return Card(
      margin: EdgeInsets.zero,
      color: colorScheme.secondaryContainer,
      child: ListTile(
        leading: AppIcon(icon, color: foreground),
        title: Text(
          title,
          style: TextStyle(fontWeight: FontWeight.w600, color: foreground),
        ),
        subtitle: Text(subtitle, style: TextStyle(color: foreground)),
        onTap: onTap,
      ),
    );
  }

  Widget _buildInfoItem(String number, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 24,
            child: Text(
              number,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}
