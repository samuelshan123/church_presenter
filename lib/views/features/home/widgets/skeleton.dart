import 'package:flutter/material.dart';

/// Placeholder shapes for something that is still being read, pulsing together.
/// They fade in slowly, so what loads at once never flashes them.
class Skeleton extends StatefulWidget {
  final Widget child;

  const Skeleton({super.key, required this.child});

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _opacity = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void initState() {
    super.initState();
    _opacity.forward().whenComplete(
      () => _opacity.repeat(min: 0.45, max: 1, reverse: true),
    );
  }

  @override
  void dispose() {
    _opacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading',
    child: ExcludeSemantics(
      child: FadeTransition(opacity: _opacity, child: widget.child),
    ),
  );
}

/// One shape inside a [Skeleton].
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final Color? color;

  const SkeletonBox({super.key, this.width, required this.height, this.color});

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: color ?? Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(height / 2),
    ),
  );
}

/// Stands in for rows of a list. With a [trailing] shape they are as tall as a
/// `VerseTile`, so the list doesn't move when the real ones arrive.
class SkeletonRows extends StatelessWidget {
  final int count;
  final Widget? leading;
  final Widget? trailing;
  final bool hasSubtitle;

  const SkeletonRows({
    super.key,
    required this.count,
    this.leading,
    this.trailing,
    this.hasSubtitle = false,
  });

  @override
  Widget build(BuildContext context) => Skeleton(
    child: Column(
      children: [
        for (var i = 0; i < count; i++)
          ListTile(
            contentPadding: const EdgeInsets.only(left: 4),
            leading: leading,
            title: _line(i.isEven ? 0.45 : 0.6, 14),
            subtitle: hasSubtitle
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _line(i.isEven ? 0.9 : 0.75, 10),
                  )
                : null,
            trailing: trailing,
          ),
      ],
    ),
  );

  Widget _line(double width, double height) => FractionallySizedBox(
    alignment: Alignment.centerLeft,
    widthFactor: width,
    child: SkeletonBox(height: height),
  );
}
