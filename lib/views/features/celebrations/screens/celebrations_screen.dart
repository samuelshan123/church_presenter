import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';

import '../../../../models/celebration.dart';
import '../../../../services/celebration_service.dart';
import '../../../../services/server_service.dart';
import '../../../widgets/app_icon.dart';
import '../utils/present_celebration.dart';
import '../widgets/celebration_slide_view.dart';
import '../widgets/live_bar.dart';
import 'celebration_editor_screen.dart';

/// Pick an occasion or a saved slide: tap it to edit, or play to present it as
/// it is.
class CelebrationsScreen extends StatelessWidget {
  final ServerService serverService;

  const CelebrationsScreen({super.key, required this.serverService});

  void _open(BuildContext context, CelebrationOccasion occasion) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CelebrationEditorScreen(
          serverService: serverService,
          occasion: occasion,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<CelebrationService>();
    final saved = service.savedSlides;

    return Scaffold(
      appBar: AppBar(title: const Text('Celebrations')),
      body: CustomScrollView(
        slivers: [
          if (saved.isNotEmpty) ...[
            _buildTitle(context, 'My slides'),
            _buildGrid(context, service, saved),
            _buildTitle(context, 'Occasions'),
          ] else
            const SliverPadding(padding: EdgeInsets.only(top: 16)),
          _buildGrid(context, service, service.occasions),
          const SliverPadding(padding: EdgeInsets.only(top: 16)),
        ],
      ),
      bottomNavigationBar: LiveBar(
        onFire: serverService.isRunning ? service.fire : null,
        onStop: service.isLive ? service.stop : null,
      ),
    );
  }

  Widget _buildTitle(BuildContext context, String title) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
    sliver: SliverToBoxAdapter(
      child: Text(title, style: Theme.of(context).textTheme.titleSmall),
    ),
  );

  Widget _buildGrid(
    BuildContext context,
    CelebrationService service,
    List<CelebrationOccasion> occasions,
  ) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    sliver: SliverGrid.builder(
      gridDelegate: _SlideGridDelegate(
        footerHeight: 20 + MediaQuery.textScalerOf(context).scale(34),
      ),
      itemCount: occasions.length,
      itemBuilder: (context, index) =>
          _buildCard(context, service, occasions[index]),
    ),
  );

  Widget _buildCard(
    BuildContext context,
    CelebrationService service,
    CelebrationOccasion occasion,
  ) {
    final theme = Theme.of(context);
    final isOnScreen = service.isOnScreen(occasion);

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: isOnScreen ? theme.colorScheme.primaryContainer : null,
      child: InkWell(
        onTap: () => _open(context, occasion),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExcludeSemantics(
              child: CelebrationSlideView(
                slide: service.slideFor(occasion),
                language: service.language,
                animate: false,
              ),
            ),
            Expanded(
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          occasion.label,
                          maxLines: isOnScreen ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (isOnScreen)
                          Text(
                            'On screen',
                            maxLines: 1,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () =>
                        presentCelebration(context, serverService, occasion),
                    icon: AppIcon(HugeIcons.strokeRoundedPlayCircle),
                    color: theme.colorScheme.primary,
                    tooltip: 'Present ${occasion.label}',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Two or more columns of 16:9 slides, each with a fixed-height footer. The
/// stock delegates can only size a tile by ratio or by height, not both.
class _SlideGridDelegate extends SliverGridDelegate {
  final double footerHeight;

  const _SlideGridDelegate({required this.footerHeight});

  static const double _spacing = 12;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final width = constraints.crossAxisExtent;
    final columns = (width / 260).ceil().clamp(2, 6);
    final tileWidth = (width - _spacing * (columns - 1)) / columns;
    final tileHeight = tileWidth * 9 / 16 + footerHeight;
    return SliverGridRegularTileLayout(
      crossAxisCount: columns,
      mainAxisStride: tileHeight + _spacing,
      crossAxisStride: tileWidth + _spacing,
      childMainAxisExtent: tileHeight,
      childCrossAxisExtent: tileWidth,
      reverseCrossAxis: false,
    );
  }

  @override
  bool shouldRelayout(_SlideGridDelegate old) =>
      old.footerHeight != footerHeight;
}
