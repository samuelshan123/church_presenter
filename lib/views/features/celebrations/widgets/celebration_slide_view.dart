import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../models/background_preset.dart';
import '../../../../models/bible_language.dart';
import '../../../../models/celebration.dart';
import '../../../widgets/background_preset_picker.dart';
import '../utils/effect_system.dart';

/// Lets a screen fire a one-off effect in a [CelebrationSlideView].
class BurstController extends ChangeNotifier {
  SlideEffect _effect = SlideEffect.none;

  void fire(SlideEffect effect) {
    _effect = effect;
    notifyListeners();
  }
}

/// A 16:9 picture of [slide], drawn the way displays draw it.
class CelebrationSlideView extends StatefulWidget {
  final CelebrationSlide slide;
  final BibleLanguage language;

  /// False draws one settled frame, for a grid of small slides.
  final bool animate;
  final BurstController? burstController;

  const CelebrationSlideView({
    super.key,
    required this.slide,
    required this.language,
    this.animate = true,
    this.burstController,
  });

  @override
  State<CelebrationSlideView> createState() => _CelebrationSlideViewState();
}

class _CelebrationSlideViewState extends State<CelebrationSlideView>
    with TickerProviderStateMixin {
  static const Duration _entranceLength = Duration(milliseconds: 1950);

  /// The photo and the gap after it, in hundredths of the slide width.
  static const double _photoSize = 23;
  static const double _photoGap = 3.4;
  static const double _photoSpace = _photoSize + _photoGap;

  late final Ticker _ticker = createTicker(_onTick);
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: _entranceLength,
    value: 1,
  );

  /// Repaints the effects without rebuilding any widgets.
  final ValueNotifier<int> _frame = ValueNotifier(0);
  late EffectSystem _effects;
  Duration _lastTick = Duration.zero;
  bool _isMoving = false;

  @override
  void initState() {
    super.initState();
    widget.burstController?.addListener(_onBurst);
    PaintingBinding.instance.systemFonts.addListener(_onFontsChanged);
    _effects = _newEffects();
  }

  /// The slide font downloads on first use, and [_buildWords] measures text.
  void _onFontsChanged() => setState(() {});

  /// Still slides use a fixed seed so they don't change on every rebuild.
  EffectSystem _newEffects() => EffectSystem(seed: widget.animate ? null : 11)
    ..configure(widget.slide)
    ..warmUp();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isMoving = widget.animate && !MediaQuery.disableAnimationsOf(context);
    _startOrStop();
  }

  @override
  void didUpdateWidget(CelebrationSlideView old) {
    super.didUpdateWidget(old);
    if (old.burstController != widget.burstController) {
      old.burstController?.removeListener(_onBurst);
      widget.burstController?.addListener(_onBurst);
    }

    final slide = widget.slide;
    final looksDifferent =
        slide.effect != old.slide.effect ||
        slide.amount != old.slide.amount ||
        slide.layout != old.slide.layout;
    if (looksDifferent) {
      if (_isMoving) {
        _effects.configure(slide);
      } else {
        _effects = _newEffects();
        _frame.value++;
      }
      _startOrStop();
    }
    if (slide.entrance != old.slide.entrance && _isMoving) {
      _entrance.forward(from: 0);
    }
  }

  @override
  void dispose() {
    widget.burstController?.removeListener(_onBurst);
    PaintingBinding.instance.systemFonts.removeListener(_onFontsChanged);
    _ticker.dispose();
    _entrance.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _onBurst() {
    if (!_isMoving) return;
    _effects.fire(widget.burstController!._effect);
    _startOrStop();
  }

  void _startOrStop() {
    final shouldRun = _isMoving && _effects.isBusy;
    if (shouldRun && !_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    } else if (!shouldRun && _ticker.isActive) {
      _ticker.stop();
      _frame.value++;
    }
  }

  void _onTick(Duration elapsed) {
    final seconds = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    _effects.step(math.min(0.05, seconds));
    _frame.value++;
    if (!_effects.isBusy) _startOrStop();
  }

  @override
  Widget build(BuildContext context) {
    final slide = widget.slide;
    final image = slide.backgroundImage;
    return AspectRatio(
      aspectRatio: kSlideSize.aspectRatio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (image == null)
            BackgroundPresetView(slide.background)
          else ...[
            Image.file(File(image), fit: BoxFit.cover),
            const ColoredBox(color: Color(0x6B000000)),
          ],
          RepaintBoundary(
            child: CustomPaint(painter: _EffectsPainter(_effects, _frame)),
          ),
          MediaQuery.withNoTextScaling(child: _buildWords()),
        ],
      ),
    );
  }

  Widget _buildWords() {
    final slide = widget.slide;
    final layout = slide.layout;
    final text = slide.textIn(widget.language);
    final align = layout.leftAligned ? TextAlign.left : TextAlign.center;
    final ink = slide.resolvedTextColor;
    final photo = slide.photo;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        // Sizes are in hundredths of the slide width.
        final unit = width / 100;
        final area = layout.textArea;

        TextStyle style(double size, FontWeight weight, Color color) =>
            GoogleFonts.balooThambi2(
              fontSize: size * unit,
              fontWeight: weight,
              color: color,
              height: 1.1,
              // The theme adds some, which displays don't have.
              letterSpacing: 0,
              shadows: ink.computeLuminance() >= 0.4
                  ? [
                      Shadow(
                        color: const Color(0x4D000000),
                        offset: Offset(0, 0.25 * unit),
                        blurRadius: 0.9 * unit,
                      ),
                    ]
                  : null,
            );

        // A long Tamil heading can be a single word that is wider than its
        // area. Shrink just that line, not the verse with it.
        final textWidth =
            area.width * width - (photo == null ? 0 : _photoSpace * unit);
        Widget title(String text, double size, Color color) {
          final titleStyle = style(size, FontWeight.w800, color);
          final title = Text(
            text,
            textAlign: align,
            textWidthBasis: TextWidthBasis.longestLine,
            style: titleStyle,
          );
          final wordWidth = _widestWord(text, titleStyle);
          if (wordWidth <= textWidth) return title;
          return SizedBox(
            width: textWidth,
            child: FittedBox(
              fit: BoxFit.fitWidth,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wordWidth + 1),
                child: title,
              ),
            ),
          );
        }

        final lines = [
          if (text.heading.isNotEmpty)
            title(text.heading, slide.headingSize(widget.language), ink),
          if (text.name.isNotEmpty)
            // The gaps leave room for the tails of Tamil letters.
            Padding(
              padding: EdgeInsets.only(
                top: 0.14 * slide.nameSize(widget.language) * unit,
              ),
              child: title(
                text.name,
                slide.nameSize(widget.language),
                layout.accent,
              ),
            ),
          if (text.message.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(top: 1.25 * unit),
              child: Text(
                text.message,
                textAlign: align,
                textWidthBasis: TextWidthBasis.longestLine,
                style: style(2.5, FontWeight.w500, ink).copyWith(height: 1.32),
              ),
            ),
        ];
        final photoCount = photo == null ? 0 : 1;

        return Stack(
          children: [
            Positioned(
              left: area.left * width,
              top: area.top * height,
              width: area.width * width,
              height: area.height * height,
              // Shrinks the block until it fits, like the display does.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: layout.leftAligned
                    ? Alignment.centerLeft
                    : Alignment.center,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: area.width * width),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (photo != null) _animated(0, _buildPhoto(photo, unit)),
                      Flexible(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: layout.leftAligned
                              ? CrossAxisAlignment.start
                              : CrossAxisAlignment.center,
                          children: [
                            for (final (i, line) in lines.indexed)
                              _animated(i + photoCount, line),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  static double _widestWord(String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter.minIntrinsicWidth;
    painter.dispose();
    return width;
  }

  Widget _buildPhoto(String path, double unit) {
    final isCircle = widget.slide.photoShape == PhotoShape.circle;
    final size = _photoSize * unit;
    final border = 0.7 * unit;
    final radius = isCircle ? size / 2 : 1.6 * unit;
    return Container(
      width: size,
      height: size,
      margin: EdgeInsets.only(right: _photoGap * unit),
      padding: EdgeInsets.all(border),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: const Color(0x47000000),
            offset: Offset(0, 0.6 * unit),
            blurRadius: 1.9 * unit,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(math.max(0, radius - border)),
        child: Image.file(File(path), fit: BoxFit.cover),
      ),
    );
  }

  /// Brings the [index]th item in, each a little after the one before.
  Widget _animated(int index, Widget child) {
    final kind = widget.slide.entrance;
    final total = _entranceLength.inMilliseconds;
    final start = 120 + index * 170;
    final length = kind == TextEntrance.fade ? 1300 : 700;
    return AnimatedBuilder(
      animation: _entrance,
      child: child,
      builder: (context, child) {
        if (_entrance.isCompleted) return child!;
        final t = ((_entrance.value * total - start) / length).clamp(0.0, 1.0);
        final eased = Curves.easeOutCubic.transform(t);
        final faded = Opacity(opacity: eased, child: child);
        return switch (kind) {
          TextEntrance.fade => faded,
          TextEntrance.rise => FractionalTranslation(
            translation: Offset(0, 0.7 * (1 - eased)),
            child: faded,
          ),
          TextEntrance.pop => Transform.scale(
            scale: 0.5 + 0.5 * Curves.easeOutBack.transform(t),
            child: faded,
          ),
        };
      },
    );
  }
}

class _EffectsPainter extends CustomPainter {
  _EffectsPainter(this.effects, Listenable frame) : super(repaint: frame);

  final EffectSystem effects;

  @override
  void paint(Canvas canvas, Size size) => effects.paint(canvas, size);

  @override
  bool shouldRepaint(_EffectsPainter old) => old.effects != effects;
}
