import 'package:flutter/material.dart';

/// A verse with a button that puts it straight on the displays. Tapping the
/// rest of the row opens it in the Bible.
class VerseTile extends StatelessWidget {
  final String reference;
  final String text;
  final bool isLive;
  final VoidCallback onShow;
  final VoidCallback onOpen;

  const VerseTile({
    super.key,
    required this.reference,
    required this.text,
    required this.isLive,
    required this.onShow,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text(
        reference,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
      ),
      subtitle: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: FilledButton.tonal(
        onPressed: isLive ? null : onShow,
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 36),
          visualDensity: VisualDensity.standard,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          disabledBackgroundColor: colorScheme.primary,
          disabledForegroundColor: colorScheme.onPrimary,
        ),
        child: Text(isLive ? 'Live' : 'Show'),
      ),
      onTap: onOpen,
    );
  }
}
