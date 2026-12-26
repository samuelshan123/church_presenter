import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

/// Lets the user pick a colour. Returns null if they cancel. Pass false for
/// [enableAlpha] where a see-through colour makes no sense.
Future<Color?> showColorPickerSheet(
  BuildContext context, {
  required String title,
  required Color initialColor,
  bool enableAlpha = true,
  String confirmLabel = 'Select',
}) {
  var currentColor = initialColor;

  return showModalBottomSheet<Color>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: LayoutBuilder(
                  builder: (context, constraints) => Center(
                    child: ColorPicker(
                      pickerColor: initialColor,
                      onColorChanged: (color) => currentColor = color,
                      enableAlpha: enableAlpha,
                      pickerAreaHeightPercent: 0.8,
                      // The package's landscape layout needs ~640px of width
                      // and overflows a phone (and this sheet) without it.
                      portraitOnly: true,
                      colorPickerWidth: math.min(300, constraints.maxWidth),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, currentColor),
                    child: Text(confirmLabel),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
