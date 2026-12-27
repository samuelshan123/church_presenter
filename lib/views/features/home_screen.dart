import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../services/presenter_config_service.dart';
import '../../services/server_service.dart';
import '../../services/theme_service.dart';
import '../widgets/cast_button.dart';
import '../widgets/grid_card_widget.dart';
import 'backgrounds/screens/background_screen.dart';
import 'bible/screens/bible_index_screen.dart';
import 'canvas/screens/canvas_screen.dart';
import 'celebrations/screens/celebrations_screen.dart';
import 'present-image/screens/present_image_screen.dart';
import 'presenter/screens/presenter_screen.dart';
import 'settings_screen.dart';
import 'songs/screens/browse_songs_screen.dart';
import 'package:hugeicons/hugeicons.dart';
import '../widgets/app_icon.dart';

class HomeScreen extends StatefulWidget {
  final ThemeService themeService;
  final ServerService serverService;
  final PresenterConfigService presenterConfig;

  const HomeScreen({
    super.key,
    required this.themeService,
    required this.serverService,
    required this.presenterConfig,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _versionLabel;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() {
      _versionLabel = 'v${info.version}(${info.buildNumber})';
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeService = widget.themeService;
    final serverService = widget.serverService;
    final presenterConfig = widget.presenterConfig;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final actions = [
      _HomeAction(
        icon: HugeIcons.strokeRoundedMusicNote01,
        title: 'Songs',
        color: Colors.purple,
        destinationBuilder: (_) => const BrowseSongsScreen(),
      ),
      _HomeAction(
        icon: HugeIcons.strokeRoundedBookOpenText,
        title: 'Bible',
        color: Colors.blue,
        destinationBuilder: (_) =>
            BibleIndexScreen(serverService: serverService),
      ),
      _HomeAction(
        icon: HugeIcons.strokeRoundedAlbum02,
        title: 'Present Images',
        color: Colors.green,
        destinationBuilder: (_) =>
            PresentImageScreen(serverService: serverService),
      ),
      _HomeAction(
        icon: HugeIcons.strokeRoundedCanvas,
        title: 'Canvas',
        color: Colors.pink,
        destinationBuilder: (_) => CanvasScreen(serverService: serverService),
      ),
      _HomeAction(
        icon: HugeIcons.strokeRoundedParty,
        title: 'Celebrations',
        color: Colors.deepOrange,
        destinationBuilder: (_) =>
            CelebrationsScreen(serverService: serverService),
      ),
      _HomeAction(
        icon: HugeIcons.strokeRoundedImage02,
        title: 'Set Background',
        color: Colors.teal,
        destinationBuilder: (_) =>
            BackgroundScreen(serverService: serverService),
      ),
      _HomeAction(
        icon: HugeIcons.strokeRoundedPresentation01,
        title: 'Presenter',
        color: Colors.orange,
        destinationBuilder: (_) =>
            PresenterScreen(serverService: serverService),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Church Presenter'),
              if (_versionLabel != null)
                Text(
                  _versionLabel!,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
            ],
          ),
        ),
        centerTitle: true,
        elevation: 0,
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                colorScheme.primary.withValues(alpha: 0.18),
                colorScheme.secondary.withValues(alpha: 0.10),
                colorScheme.surface.withValues(alpha: 0.0),
              ],
            ),
          ),
        ),
        actions: [
          const CastButton(),
          IconButton(
            icon: AppIcon(HugeIcons.strokeRoundedSettings02),
            tooltip: 'Settings',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => SettingsScreen(
                    themeService: themeService,
                    presenterConfig: presenterConfig,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colorScheme.primary.withValues(alpha: 0.10),
              colorScheme.secondary.withValues(alpha: 0.06),
              colorScheme.surface,
            ],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: -120,
              right: -40,
              child: _GlowOrb(
                color: Colors.orange.withValues(alpha: 0.14),
                size: 240,
              ),
            ),
            Positioned(
              top: 120,
              left: -70,
              child: _GlowOrb(
                color: colorScheme.primary.withValues(alpha: 0.12),
                size: 180,
              ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final isSmallScreen = width < 600;
                  final horizontalPadding = isSmallScreen ? 16.0 : 24.0;
                  final crossAxisCount = width >= 1100
                      ? 4
                      : width >= 760
                      ? 3
                      : 2; // always at least 2 columns
                  // Card height follows its content (icon box, title, footer)
                  // rather than the column width, so cards don't balloon into
                  // empty space on wide phones and still fit larger text.
                  final textScaler = MediaQuery.textScalerOf(context);
                  final cardExtent = isSmallScreen
                      ? 116 + textScaler.scale(52)
                      : 140 + textScaler.scale(58);
                  return CustomScrollView(
                    physics: const BouncingScrollPhysics(),
                    slivers: [
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          horizontalPadding,
                          16,
                          horizontalPadding,
                          24,
                        ),
                        sliver: SliverGrid(
                          delegate: SliverChildBuilderDelegate((
                            context,
                            index,
                          ) {
                            final action = actions[index];
                            return GridCardWidget(
                              icon: action.icon,
                              title: action.title,
                              iconColor: action.color,
                              compact: isSmallScreen,
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: action.destinationBuilder,
                                  ),
                                );
                              },
                            );
                          }, childCount: actions.length),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: crossAxisCount,
                                crossAxisSpacing: 16,
                                mainAxisSpacing: 16,
                                mainAxisExtent: cardExtent,
                              ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeAction {
  final HugeIconData icon;
  final String title;
  final Color color;
  final WidgetBuilder destinationBuilder;

  const _HomeAction({
    required this.icon,
    required this.title,
    required this.color,
    required this.destinationBuilder,
  });
}

class _GlowOrb extends StatelessWidget {
  final Color color;
  final double size;

  const _GlowOrb({required this.color, required this.size});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        height: size,
        width: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}
