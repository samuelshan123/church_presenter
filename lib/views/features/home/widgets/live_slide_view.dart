import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../models/background_preset.dart';
import '../../../../services/background_service.dart';
import '../../../../services/celebration_service.dart';
import '../../../../services/image_service.dart';
import '../../../../services/server_service.dart';
import '../../../widgets/background_preset_picker.dart';
import '../../celebrations/widgets/celebration_slide_view.dart';

/// A small 16:9 copy of what the displays are showing, or just the background
/// while the presenter is off.
///
/// Follows `renderPayload()` in `assets/presenter/web/index.html`: change both
/// together. Canvas drawings are left out, as closing the canvas removes them.
class LiveSlideView extends StatelessWidget {
  final ServerService serverService;

  const LiveSlideView({super.key, required this.serverService});

  /// Whether there is anything to clear.
  static bool hasContent(ServerService serverService) {
    if (!serverService.isRunning) return false;
    final slide = serverService.currentSlide;
    return slide.content.trim().isNotEmpty ||
        slide.type == 'celebration' ||
        _imagePath(slide) != null;
  }

  static String? _imagePath(PresentedSlide slide) =>
      slide.type == 'image' ? (slide.metadata?['imagePath'] as String?) : null;

  @override
  Widget build(BuildContext context) {
    final celebration = context.watch<CelebrationService>().liveSlide;
    return AspectRatio(
      aspectRatio: kSlideSize.aspectRatio,
      child: RepaintBoundary(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            serverService,
            serverService.backgroundService,
            serverService.presenterConfig,
            serverService.imageService,
          ]),
          builder: (context, _) {
            if (celebration != null) {
              return CelebrationSlideView(
                slide: celebration.slide,
                language: celebration.language,
                animate: false,
              );
            }
            final slide = serverService.currentSlide;
            final image = _imagePath(slide);
            return Stack(
              fit: StackFit.expand,
              children: [
                _buildBackground(),
                if (serverService.isRunning)
                  image != null ? _buildImage(image) : _buildWords(slide),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildBackground() {
    final background = serverService.backgroundService;
    final preset = background.preset;
    if (preset != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          BackgroundPresetView(preset),
          // Keeps words readable where they run across the drawing.
          if (preset.isScene)
            ColoredBox(
              color: preset.isLight
                  ? const Color(0x80FFFFFF)
                  : const Color(0x73000000),
            ),
        ],
      );
    }

    final color = serverService.presenterConfig.bgColorValue;
    return Stack(
      fit: StackFit.expand,
      children: [
        color == null
            ? const BackgroundPresetView(kPlainPreset)
            : ColoredBox(color: color),
        if (background.hasImage)
          Image.file(
            File(background.imagePath!),
            fit: background.displayType == DisplayType.portrait
                ? BoxFit.contain
                : BoxFit.cover,
            cacheWidth: kSlideSize.width.toInt(),
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
      ],
    );
  }

  Widget _buildImage(String path) {
    final imageService = serverService.imageService;
    return ClipRect(
      child: Transform.scale(
        scale: imageService.zoomLevel,
        child: Image.file(
          File(path),
          fit: switch (imageService.displayMode) {
            ImageDisplayMode.cover => BoxFit.cover,
            ImageDisplayMode.contain => BoxFit.contain,
            ImageDisplayMode.fill => BoxFit.fill,
            ImageDisplayMode.original => BoxFit.none,
          },
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
    );
  }

  /// Laid out at the size of a real display and then scaled down, so lines
  /// break about where they do there.
  Widget _buildWords(PresentedSlide slide) {
    final config = serverService.presenterConfig;
    final preset = serverService.backgroundService.preset;
    final isDefaultSize = config.getConfig()['fontSize'] == 'default';
    final size = isDefaultSize ? 56.0 : config.fontSize;
    final bookSize = isDefaultSize ? 32.0 : size * 0.55;
    final book = slide.type == 'bible'
        ? (slide.metadata?['book'] as String?) ?? ''
        : '';
    final style = TextStyle(
      fontFamily: config.font == 'default' ? 'Baloo Thambi 2' : config.font,
      fontWeight: FontWeight.bold,
      color: config.fgColorValue ?? preset?.ink ?? Colors.white,
      letterSpacing: 0,
      shadows: const [
        Shadow(color: Color(0x40000000), offset: Offset(2, 2), blurRadius: 8),
      ],
    );

    const padding = 20.0;
    return MediaQuery.withNoTextScaling(
      child: FittedBox(
        child: SizedBox.fromSize(
          size: kSlideSize,
          child: Padding(
            padding: const EdgeInsets.all(padding),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: kSlideSize.width - 2 * padding,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: bookSize,
                  children: [
                    if (book.isNotEmpty)
                      Text(
                        book,
                        textAlign: TextAlign.center,
                        style: style.copyWith(fontSize: bookSize, height: 1.1),
                      ),
                    Text(
                      slide.content,
                      textAlign: TextAlign.center,
                      style: style.copyWith(fontSize: size, height: 1.4),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
