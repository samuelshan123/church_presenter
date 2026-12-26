import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';

import '../../models/background_preset.dart';
import '../../services/background_service.dart';
import 'app_icon.dart';
import 'color_picker_sheet.dart';
import 'confirm_sheet.dart';

/// Draws [preset] filling the space it is given.
class BackgroundPresetView extends StatelessWidget {
  final BackgroundPreset preset;

  const BackgroundPresetView(this.preset, {super.key});

  @override
  Widget build(BuildContext context) {
    final gradient = preset.isPlain
        ? RadialGradient(colors: preset.colors, radius: 1)
        : LinearGradient(
            // A scene paints its own sky. This only shows while it loads.
            begin: preset.isScene ? Alignment.topCenter : Alignment.topLeft,
            end: preset.isScene
                ? Alignment.bottomCenter
                : Alignment.bottomRight,
            colors: preset.colors,
          );
    return DecoratedBox(
      decoration: BoxDecoration(gradient: gradient),
      child: preset.isScene
          ? SvgPicture.asset(
              preset.assetPath,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              excludeFromSemantics: true,
            )
          : const SizedBox.expand(),
    );
  }
}

/// Grids of backgrounds: the user's own first ([imagePath] and the colours
/// they saved), then the ready-made scenes and colours.
class BackgroundPresetPicker extends StatelessWidget {
  final String? selectedId;
  final ValueChanged<BackgroundPreset> onSelected;

  /// Whether to offer the display's normal black background as well.
  final bool showPlain;
  final String? imagePath;
  final bool isImageSelected;
  final VoidCallback? onImageSelected;

  const BackgroundPresetPicker({
    super.key,
    required this.selectedId,
    required this.onSelected,
    this.showPlain = false,
    this.imagePath,
    this.isImageSelected = false,
    this.onImageSelected,
  });

  /// Saves a new colour and puts it to use straight away.
  Future<void> _addColor(BuildContext context) async {
    final backgroundService = context.read<BackgroundService>();
    final color = await showColorPickerSheet(
      context,
      title: 'Add a colour',
      initialColor:
          findBackgroundPreset(selectedId)?.colors.first ??
          const Color(0xFF1E3A8A),
      enableAlpha: false,
      confirmLabel: 'Save',
    );
    if (color == null) return;
    onSelected(await backgroundService.addCustomPreset(color));
  }

  Future<void> _removeColor(
    BuildContext context,
    BackgroundPreset preset,
  ) async {
    final backgroundService = context.read<BackgroundService>();
    final confirmed = await confirmAction(
      context,
      title: 'Remove colour',
      message: '${preset.label} will be removed from your saved colours.',
      confirmLabel: 'Remove',
    );
    if (confirmed) await backgroundService.removeCustomPreset(preset);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final customPresets = context.watch<BackgroundService>().customPresets;
    final image = imagePath;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSection(context, 'My backgrounds', [
          if (image != null)
            _PresetTile(
              label: 'Your photo',
              isSelected: isImageSelected,
              onTap: onImageSelected,
              child: Image.file(
                File(image),
                fit: BoxFit.cover,
                cacheWidth: 400,
              ),
            ),
          for (final preset in customPresets)
            _buildTile(preset, onRemove: () => _removeColor(context, preset)),
          _PresetTile(
            label: 'Add colour',
            isSelected: false,
            onTap: () => _addColor(context),
            child: ColoredBox(
              color: colorScheme.secondaryContainer,
              child: Center(
                child: AppIcon(
                  HugeIcons.strokeRoundedAdd01,
                  color: colorScheme.onSecondaryContainer,
                ),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        _buildSection(context, 'Scenes', [
          for (final preset in kScenePresets) _buildTile(preset),
          if (showPlain) _buildTile(kPlainPreset),
        ]),
        const SizedBox(height: 16),
        _buildSection(context, 'Colours', [
          for (final preset in kColourPresets) _buildTile(preset),
        ]),
      ],
    );
  }

  Widget _buildTile(BackgroundPreset preset, {VoidCallback? onRemove}) =>
      _PresetTile(
        label: preset.label,
        isSelected: !isImageSelected && preset.id == selectedId,
        onTap: () => onSelected(preset),
        onRemove: onRemove,
        child: BackgroundPresetView(preset),
      );

  Widget _buildSection(BuildContext context, String title, List<Widget> tiles) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            // Three across on a phone, more where there is room.
            const gap = 10.0;
            final columns = (constraints.maxWidth / 150).ceil().clamp(3, 8);
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final tile in tiles)
                  // A hair under, so rounding can't push the last one down.
                  SizedBox(width: width - 0.01, child: tile),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _PresetTile extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback? onTap;

  /// Adds a small cross in the corner.
  final VoidCallback? onRemove;
  final Widget child;

  const _PresetTile({
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.onRemove,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    const radius = BorderRadius.all(Radius.circular(12));

    final tile = Semantics(
      button: true,
      selected: isSelected,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: kSlideSize.aspectRatio,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: isSelected
                        ? colorScheme.primary
                        : colorScheme.outlineVariant,
                    width: isSelected ? 3 : 1,
                  ),
                ),
                child: ClipRRect(borderRadius: radius, child: child),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: isSelected ? FontWeight.w600 : null,
                  color: isSelected ? colorScheme.primary : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final onRemove = this.onRemove;
    if (onRemove == null) return tile;
    return Stack(
      children: [
        tile,
        Positioned(
          top: 0,
          right: 0,
          child: IconButton(
            onPressed: onRemove,
            tooltip: 'Remove $label',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            style: IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                shape: BoxShape.circle,
              ),
              child: AppIcon(
                HugeIcons.strokeRoundedCancel01,
                size: 14,
                color: colorScheme.onSurface,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
