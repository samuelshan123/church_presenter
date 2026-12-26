import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../models/background_preset.dart';
import '../../../../services/background_service.dart';
import '../../../../services/image_compression_service.dart';
import '../../../../services/server_service.dart';
import 'package:hugeicons/hugeicons.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/background_preset_picker.dart';

class BackgroundScreen extends StatelessWidget {
  final ServerService serverService;

  const BackgroundScreen({super.key, required this.serverService});

  Future<void> _pickImage(BuildContext context) async {
    // Backgrounds are re-fetched by every display on each state change, so
    // this is the most bandwidth-sensitive image in the app.
    final image = await ImageCompressionService().pickFromGallery();

    if (image != null && context.mounted) {
      final backgroundService = context.read<BackgroundService>();
      final result = await backgroundService.saveImage(image);

      if (result != null && context.mounted) {
        serverService.broadcastCurrentState();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Background image selected')),
        );
      } else if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Failed to save image')));
      }
    }
  }

  Future<void> _selectPreset(
    BackgroundService backgroundService,
    BackgroundPreset preset,
  ) async {
    await backgroundService.setPreset(preset);
    serverService.broadcastCurrentState();
  }

  Future<void> _selectSavedImage(BackgroundService backgroundService) async {
    await backgroundService.useSavedImage();
    serverService.broadcastCurrentState();
  }

  Future<void> _clear(BuildContext context) async {
    final backgroundService = context.read<BackgroundService>();
    await backgroundService.clear();
    serverService.broadcastCurrentState();

    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Background cleared')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Backgrounds'), elevation: 0),
      body: Consumer<BackgroundService>(
        builder: (context, backgroundService, child) {
          final preset = backgroundService.preset;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Preview Section
                if (preset != null || backgroundService.hasImage)
                  Card(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AspectRatio(
                          aspectRatio: 16 / 9,
                          child: preset != null
                              ? BackgroundPresetView(preset)
                              : Image.file(
                                  File(backgroundService.imagePath!),
                                  fit: BoxFit.cover,
                                ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(12.0),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  preset?.label ?? 'Current Background',
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                              ),
                              FilledButton.tonalIcon(
                                onPressed: () => _clear(context),
                                icon: AppIcon(HugeIcons.strokeRoundedCancel01),
                                label: const Text('Clear'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        children: [
                          AppIcon(
                            HugeIcons.strokeRoundedImage02,
                            size: 80,
                            color: Theme.of(
                              context,
                            ).colorScheme.primary.withOpacity(0.3),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No background selected',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                    ),
                  ),

                const SizedBox(height: 20),

                // Select Image Button
                FilledButton.icon(
                  onPressed: () => _pickImage(context),
                  icon: AppIcon(HugeIcons.strokeRoundedImageAdd01),
                  label: const Text('Select Background Image'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.all(16),
                  ),
                ),

                const SizedBox(height: 24),

                BackgroundPresetPicker(
                  selectedId: preset?.id,
                  onSelected: (preset) =>
                      _selectPreset(backgroundService, preset),
                  imagePath: backgroundService.savedImagePath,
                  isImageSelected: backgroundService.hasImage,
                  onImageSelected: () => _selectSavedImage(backgroundService),
                ),

                // Display Type Section. Only photos come in other shapes;
                // presets always fill the screen.
                if (preset == null) ...[
                  const SizedBox(height: 32),
                  Text(
                    'Display Type',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),

                  ...DisplayType.values.map((type) {
                    final isSelected = backgroundService.displayType == type;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      color: isSelected
                          ? Theme.of(context).colorScheme.primaryContainer
                          : null,
                      child: ListTile(
                        leading: AppIcon(
                          _getDisplayTypeIcon(type),
                          color: isSelected
                              ? Theme.of(context).colorScheme.primary
                              : null,
                        ),
                        title: Text(
                          type.label,
                          style: TextStyle(
                            fontWeight: isSelected ? FontWeight.bold : null,
                          ),
                        ),
                        subtitle: Text(_getDisplayTypeDescription(type)),
                        trailing: isSelected
                            ? AppIcon(
                                HugeIcons.strokeRoundedCheckmarkCircle02,
                                color: Theme.of(context).colorScheme.primary,
                              )
                            : null,
                        onTap: () {
                          backgroundService.setDisplayType(type);
                          serverService.broadcastCurrentState();
                        },
                      ),
                    );
                  }),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  HugeIconData _getDisplayTypeIcon(DisplayType type) {
    switch (type) {
      case DisplayType.fullscreen:
        return HugeIcons.strokeRoundedFullScreen;
      case DisplayType.portrait:
        return HugeIcons.strokeRoundedSmartPhone01;
      case DisplayType.landscape:
        return HugeIcons.strokeRoundedSmartPhoneLandscape;
    }
  }

  String _getDisplayTypeDescription(DisplayType type) {
    switch (type) {
      case DisplayType.fullscreen:
        return 'Fill entire screen, may crop';
      case DisplayType.portrait:
        return 'Optimize for portrait orientation';
      case DisplayType.landscape:
        return 'Optimize for landscape orientation';
    }
  }
}
