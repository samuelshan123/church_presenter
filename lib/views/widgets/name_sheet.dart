import 'package:flutter/material.dart';

/// Shows a bottom sheet prompting for a name (of a song list or a saved slide,
/// both new and renamed) and returns the entered text, or `null` if the user
/// cancelled. [label] is the field's label.
///
/// [describe] says below the field what the name so far leads to. While
/// [isValid] is false, it can't be confirmed. [suffixText] is always there
/// behind the name, and [keyboardType] suits what is typed.
Future<String?> showNameSheet(
  BuildContext context, {
  required String title,
  required String label,
  required String confirmLabel,
  String initialValue = '',
  String Function(String value)? describe,
  bool Function(String value)? isValid,
  String? suffixText,
  TextInputType? keyboardType,
}) {
  final controller = TextEditingController(text: initialValue);
  bool canConfirm() => isValid?.call(controller.text) ?? true;
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (context) => Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SafeArea(
        top: false,
        // In landscape the keyboard leaves less height than this needs.
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                decoration: InputDecoration(
                  labelText: label,
                  suffixText: suffixText,
                ),
                autofocus: true,
                keyboardType: keyboardType,
                autocorrect: keyboardType != TextInputType.url,
                // Keeps the keyboard open if the name can't be used.
                onEditingComplete: () {
                  if (canConfirm()) Navigator.pop(context, controller.text);
                },
              ),
              if (describe != null) ...[
                const SizedBox(height: 8),
                ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) => Text(
                    describe(controller.text),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
              const SizedBox(height: 16),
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
                    child: ListenableBuilder(
                      listenable: controller,
                      builder: (context, _) => FilledButton(
                        onPressed: canConfirm()
                            ? () => Navigator.pop(context, controller.text)
                            : null,
                        child: Text(confirmLabel),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
