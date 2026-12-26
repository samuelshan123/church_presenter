import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Shared layout for bottom sheets that hold a scrolling list: a title row,
/// a divider, the list, and an optional footer.
///
/// Open it with `isScrollControlled: true`. The sheet takes [heightFactor] of
/// the screen, but grows on short screens so the list keeps a usable height,
/// and it stays above the keyboard.
class ListSheet extends StatelessWidget {
  final String title;
  final Widget? trailing;

  /// Pinned between the title and the list, e.g. a search field.
  final Widget? header;
  final Widget body;
  final Widget? footer;
  final double heightFactor;

  const ListSheet({
    super.key,
    required this.title,
    this.trailing,
    this.header,
    required this.body,
    this.footer,
    this.heightFactor = 0.6,
  });

  static const double _minHeight = 360;

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final height = math.max(
      screenHeight * heightFactor,
      math.min(_minHeight, screenHeight * 0.8),
    );
    // In landscape with the keyboard open there is only room for the field
    // being typed in.
    final showTitle = keyboard == 0 || screenHeight >= 480;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SafeArea(
        child: SizedBox(
          height: height,
          child: Column(
            children: [
              if (showTitle)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      ?trailing,
                    ],
                  ),
                ),
              ?header,
              const Divider(height: 1),
              Expanded(child: body),
              if (footer != null) ...[const Divider(height: 1), footer!],
            ],
          ),
        ),
      ),
    );
  }
}
