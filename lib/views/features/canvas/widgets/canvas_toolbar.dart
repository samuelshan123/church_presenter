import 'package:flutter/material.dart';

import '../../../../models/canvas_models.dart';
import '../../../../services/canvas_overlay_service.dart';
import 'package:hugeicons/hugeicons.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/confirm_dialog.dart';

/// Tool, colour, width, and history controls for the canvas.
///
/// Calls [onChanged] after any action that alters what displays should show, so
/// the screen can rebroadcast. Tool/colour changes deliberately don't fire it —
/// they only affect the *next* stroke, not the current picture.
class CanvasToolbar extends StatelessWidget {
  final CanvasOverlayService canvas;

  /// Lays the bar out as a scrolling side panel instead of a bottom bar.
  final bool vertical;
  final bool selecting;
  final ValueChanged<bool> onSelectingChanged;
  final VoidCallback onAddImage;
  final VoidCallback onChanged;

  const CanvasToolbar({
    super.key,
    required this.canvas,
    this.vertical = false,
    required this.selecting,
    required this.onSelectingChanged,
    required this.onAddImage,
    required this.onChanged,
  });

  static const List<Color> _palette = [
    Color(0xFFFF3B30),
    Color(0xFFFFCC00),
    Color(0xFF34C759),
    Color(0xFF0A84FF),
    Color(0xFFFFFFFF),
    Color(0xFF000000),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasSelection = canvas.selectedImage != null;

    return Material(
      elevation: 8,
      color: colorScheme.surface,
      child: SafeArea(
        top: false,
        left: !vertical,
        child: SizedBox(
          width: vertical ? 168 : null,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ToolRow(
                  children: [
                    _ToolButton(
                      icon: HugeIcons.strokeRoundedPen01,
                      label: 'Pen',
                      selected: !selecting && canvas.tool == DrawTool.pen,
                      onTap: () {
                        onSelectingChanged(false);
                        canvas.setTool(DrawTool.pen);
                      },
                    ),
                    _ToolButton(
                      icon: HugeIcons.strokeRoundedHighlighter,
                      label: 'Marker',
                      selected:
                          !selecting && canvas.tool == DrawTool.highlighter,
                      onTap: () {
                        onSelectingChanged(false);
                        canvas.setTool(DrawTool.highlighter);
                      },
                    ),
                    _ToolButton(
                      icon: HugeIcons.strokeRoundedEraser,
                      label: 'Erase',
                      selected: !selecting && canvas.tool == DrawTool.eraser,
                      onTap: () {
                        onSelectingChanged(false);
                        canvas.setTool(DrawTool.eraser);
                      },
                    ),
                    _ToolButton(
                      icon: HugeIcons.strokeRoundedMove,
                      label: 'Move',
                      selected: selecting,
                      onTap: () => onSelectingChanged(true),
                    ),
                    const _ToolDivider(),
                    _ToolButton(
                      icon: HugeIcons.strokeRoundedImage02,
                      label: 'Image',
                      selected: false,
                      onTap: onAddImage,
                    ),
                    _ToolButton(
                      icon: HugeIcons.strokeRoundedUndo03,
                      label: 'Undo',
                      selected: false,
                      enabled: canvas.canUndo,
                      onTap: () {
                        canvas.undo();
                        onChanged();
                      },
                    ),
                    _ToolButton(
                      icon: HugeIcons.strokeRoundedRedo,
                      label: 'Redo',
                      selected: false,
                      enabled: canvas.canRedo,
                      onTap: () {
                        canvas.redo();
                        onChanged();
                      },
                    ),
                    _ToolButton(
                      icon: HugeIcons.strokeRoundedDelete03,
                      label: 'Clear',
                      selected: false,
                      enabled: !canvas.isEmpty,
                      onTap: () => _confirmClear(context),
                    ),
                  ],
                ),

                // Image actions only appear when something is actually selected,
                // so the bar stays uncluttered while drawing.
                if (selecting && hasSelection) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      TextButton.icon(
                        onPressed: () {
                          canvas.bringSelectedToFront();
                          onChanged();
                        },
                        icon: AppIcon(
                          HugeIcons.strokeRoundedSendToBack,
                          size: 18,
                        ),
                        label: const Text('Bring to front'),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          canvas.deleteSelectedImage();
                          onChanged();
                        },
                        icon: AppIcon(
                          HugeIcons.strokeRoundedDelete02,
                          size: 18,
                        ),
                        label: const Text('Delete'),
                        style: TextButton.styleFrom(
                          foregroundColor: colorScheme.error,
                        ),
                      ),
                    ],
                  ),
                ],

                if (!selecting && canvas.tool != DrawTool.eraser) ...[
                  const SizedBox(height: 4),
                  _buildPenOptions(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Colours and stroke width: on one line when there is room for a slider
  /// that can actually be dragged, otherwise the slider goes underneath.
  Widget _buildPenOptions() {
    final dots = [
      for (final color in _palette)
        _ColorDot(
          color: color,
          selected: canvas.color.toARGB32() == color.toARGB32(),
          onTap: () => canvas.setColor(color),
        ),
    ];
    final slider = Slider(
      value: canvas.strokeWidth,
      min: 0.002,
      max: 0.03,
      onChanged: canvas.setStrokeWidth,
    );

    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= 320
          ? Row(
              children: [
                ...dots,
                Expanded(child: slider),
              ],
            )
          : Column(
              children: [
                Wrap(
                  alignment: WrapAlignment.center,
                  runSpacing: 6,
                  children: dots,
                ),
                slider,
              ],
            ),
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await confirmAction(
      context,
      title: 'Clear canvas?',
      message: 'Removes every image and stroke. This can be undone.',
      confirmLabel: 'Clear',
    );

    if (confirmed) {
      canvas.clear();
      onChanged();
    }
  }
}

/// Lays the tool buttons out edge to edge so every tool is visible at once,
/// wrapping onto more rows when the bar is too narrow for a usable tap target
/// per button.
class _ToolRow extends StatelessWidget {
  final List<Widget> children;

  const _ToolRow({required this.children});

  static const double _minButtonWidth = 48;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final buttonCount = children.whereType<_ToolButton>().length;
        final dividerWidth =
            children.whereType<_ToolDivider>().length * _ToolDivider.width;
        final fits =
            constraints.maxWidth - dividerWidth >=
            buttonCount * _minButtonWidth;

        if (fits) {
          return Row(
            children: [
              for (final child in children)
                child is _ToolButton ? Expanded(child: child) : child,
            ],
          );
        }

        final buttons = children.whereType<_ToolButton>().toList();
        final perRow = (constraints.maxWidth ~/ _minButtonWidth).clamp(1, 4);
        return Column(
          children: [
            for (var start = 0; start < buttons.length; start += perRow)
              Row(
                children: [
                  for (var i = start; i < start + perRow; i++)
                    Expanded(
                      child: i < buttons.length
                          ? buttons[i]
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _ToolDivider extends StatelessWidget {
  const _ToolDivider();

  static const double width = 13;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: 36,
      child: VerticalDivider(
        width: width,
        color: Theme.of(context).colorScheme.outlineVariant,
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  final HugeIconData icon;
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _ToolButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final foreground = !enabled
        ? colorScheme.onSurface.withValues(alpha: 0.3)
        : selected
        ? colorScheme.onPrimaryContainer
        : colorScheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: selected ? colorScheme.primaryContainer : null,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(icon, size: 20, color: foreground),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: foreground),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _ColorDot({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? colorScheme.primary : colorScheme.outlineVariant,
            width: selected ? 3 : 1,
          ),
        ),
      ),
    );
  }
}
