import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../services/image_compression_service.dart';
import '../../../../services/image_service.dart';
import '../../../../services/server_service.dart';
import 'package:hugeicons/hugeicons.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/confirm_sheet.dart';
import '../../../widgets/message_view.dart';
import '../../../widgets/start_presenter.dart';

class PresentImageScreen extends StatelessWidget {
  final ServerService serverService;

  const PresentImageScreen({super.key, required this.serverService});

  Future<void> _pickImage(BuildContext context) async {
    // Downscaled before it enters the gallery — displays fetch this over LAN.
    final image = await ImageCompressionService().pickFromGallery();

    if (image != null && context.mounted) {
      final imageService = context.read<ImageService>();
      final result = await imageService.addImage(image);

      if (result != null && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Image added to gallery')));
      } else if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Failed to add image')));
      }
    }
  }

  Future<void> _presentImage(BuildContext context, String imagePath) async {
    final imageService = context.read<ImageService>();
    final messenger = ScaffoldMessenger.of(context);
    final wasRunning = serverService.isRunning;
    if (!await startPresenter(context, serverService)) return;
    imageService.setCurrentImage(imagePath);
    serverService.sendMessage('', 'image', {'imagePath': imagePath});

    // Otherwise the address is being shown, which is needed first.
    if (wasRunning) {
      messenger.showSnackBar(const SnackBar(content: Text('Presenting image')));
    }
  }

  /// Re-sends the image being presented so displays pick up a changed display
  /// mode or zoom.
  void _resendCurrentImage(ImageService imageService) {
    final imagePath = imageService.currentImagePath;
    if (imagePath == null) return;
    serverService.sendMessage('', 'image', {'imagePath': imagePath});
  }

  void _clearPresentation(BuildContext context) {
    final imageService = context.read<ImageService>();
    imageService.clearCurrentImage();
    serverService.sendMessage('', 'text', null);

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Presentation cleared')));
  }

  Future<void> _deleteImage(BuildContext context, String imagePath) async {
    final confirmed = await confirmAction(
      context,
      title: 'Remove Image',
      message: 'Are you sure you want to remove this image?',
      confirmLabel: 'Remove',
    );

    if (confirmed && context.mounted) {
      final imageService = context.read<ImageService>();
      await imageService.deleteImage(imagePath);

      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Image deleted')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Present Image'),
        elevation: 0,
        actions: [
          Consumer<ImageService>(
            builder: (context, imageService, child) {
              if (imageService.hasCurrentImage) {
                return IconButton(
                  icon: AppIcon(HugeIcons.strokeRoundedCancel01),
                  tooltip: 'Clear presentation',
                  onPressed: () => _clearPresentation(context),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
      body: Consumer<ImageService>(
        builder: (context, imageService, child) {
          if (imageService.images.isEmpty) {
            return MessageView(
              icon: HugeIcons.strokeRoundedAlbum02,
              title: 'No images yet',
              subtitle: 'Add images to present',
              action: FilledButton.icon(
                onPressed: () => _pickImage(context),
                icon: AppIcon(HugeIcons.strokeRoundedImageAdd01),
                label: const Text('Add Image'),
              ),
            );
          }

          // One scroll view for controls + grid: with a fixed control panel
          // the grid was squeezed into whatever height was left over.
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    children: [
                      FilledButton.icon(
                        onPressed: () => _pickImage(context),
                        icon: AppIcon(HugeIcons.strokeRoundedImageAdd01),
                        label: const Text('Add Image'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                      ),
                      if (imageService.hasCurrentImage) ...[
                        const SizedBox(height: 12),
                        Card(
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    AppIcon(
                                      HugeIcons.strokeRoundedSettings02,
                                      size: 20,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Display Settings',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Display Mode',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: ImageDisplayMode.values.map((mode) {
                                    final isSelected =
                                        imageService.displayMode == mode;
                                    return ChoiceChip(
                                      label: Text(mode.label),
                                      selected: isSelected,
                                      onSelected: (selected) {
                                        if (selected) {
                                          imageService.setDisplayMode(mode);
                                          _resendCurrentImage(imageService);
                                        }
                                      },
                                    );
                                  }).toList(),
                                ),
                                const SizedBox(height: 16),
                                // Reset sits beside the label, not the slider,
                                // which would leave the slider no room to drag
                                // on a narrow phone.
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Zoom Level: ${(imageService.zoomLevel * 100).toInt()}%',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                    ),
                                    IconButton.outlined(
                                      onPressed: () {
                                        imageService.resetZoom();
                                        _resendCurrentImage(imageService);
                                      },
                                      icon: AppIcon(
                                        HugeIcons.strokeRoundedRefresh,
                                      ),
                                      tooltip: 'Reset Zoom',
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    IconButton.filledTonal(
                                      onPressed: () {
                                        imageService.zoomOut();
                                        _resendCurrentImage(imageService);
                                      },
                                      icon: AppIcon(
                                        HugeIcons.strokeRoundedZoomOutArea,
                                      ),
                                      tooltip: 'Zoom Out',
                                    ),
                                    Expanded(
                                      child: Slider(
                                        value: imageService.zoomLevel,
                                        min: 0.5,
                                        max: 3.0,
                                        divisions: 25,
                                        label:
                                            '${(imageService.zoomLevel * 100).toInt()}%',
                                        onChanged: imageService.setZoomLevel,
                                        onChangeEnd: (_) =>
                                            _resendCurrentImage(imageService),
                                      ),
                                    ),
                                    IconButton.filledTonal(
                                      onPressed: () {
                                        imageService.zoomIn();
                                        _resendCurrentImage(imageService);
                                      },
                                      icon: AppIcon(
                                        HugeIcons.strokeRoundedZoomInArea,
                                      ),
                                      tooltip: 'Zoom In',
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.tonalIcon(
                          onPressed: () => _clearPresentation(context),
                          icon: AppIcon(HugeIcons.strokeRoundedCancel01),
                          label: const Text('Clear Current Presentation'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.errorContainer,
                            foregroundColor: Theme.of(
                              context,
                            ).colorScheme.onErrorContainer,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.all(16.0),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 240,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    childAspectRatio: 1,
                  ),
                  itemCount: imageService.images.length,
                  itemBuilder: (context, index) {
                    final imagePath = imageService.images[index];
                    final isCurrentlyPresenting =
                        imageService.currentImagePath == imagePath;

                    return Card(
                      clipBehavior: Clip.antiAlias,
                      elevation: isCurrentlyPresenting ? 8 : 2,
                      color: isCurrentlyPresenting
                          ? Theme.of(context).colorScheme.primaryContainer
                          : null,
                      child: Stack(
                        children: [
                          InkWell(
                            onTap: () => _presentImage(context, imagePath),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: Image.file(
                                    File(imagePath),
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                if (isCurrentlyPresenting)
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        AppIcon(
                                          HugeIcons.strokeRoundedPlay,
                                          size: 16,
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onPrimary,
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            'Presenting',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.onPrimary,
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Positioned(
                            top: 4,
                            right: 4,
                            child: IconButton.filled(
                              icon: AppIcon(
                                HugeIcons.strokeRoundedDelete02,
                                size: 18,
                              ),
                              onPressed: () => _deleteImage(context, imagePath),
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.black54,
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
