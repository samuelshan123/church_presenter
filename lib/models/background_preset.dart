import 'package:flutter/material.dart';

/// A ready-made background: a drawn scene or a colour gradient.
///
/// Presets can sit behind songs and verses (`BackgroundService`) and behind
/// celebration slides. A scene's picture is one SVG,
/// `assets/presenter/web/scenes/<id>.svg`, used by both the display page and
/// the app, so the two always match.
///
/// [textArea], [glows] and the sizes are for celebration slides only. They
/// keep the words clear of the drawing, on a [kSlideSize] slide.
class BackgroundPreset {
  final String id;
  final String label;

  /// Whether there is a drawing, or just the [colors] gradient.
  final bool isScene;
  final List<Color> colors;

  /// Text colour that reads well on this background.
  final Color ink;

  /// Colour of the name or year on a celebration slide.
  final Color accent;

  /// Where celebration text goes, as fractions of the slide.
  final Rect textArea;
  final bool leftAligned;
  final double headingScale;

  /// Size of the name or year, in hundredths of the slide width.
  final double nameSize;

  /// Colours of confetti, balloons and fireworks.
  final List<Color> palette;

  /// Candle flames and the star, which shimmer: x, y and radius.
  final List<(double, double, double)> glows;

  const BackgroundPreset({
    required this.id,
    required this.label,
    required this.colors,
    this.isScene = false,
    this.ink = Colors.white,
    this.accent = const Color(0xFFFFD84D),
    this.textArea = const Rect.fromLTWH(0.08, 0.10, 0.84, 0.80),
    this.leftAligned = false,
    this.headingScale = 1,
    this.nameSize = 6,
    this.palette = const [
      Color(0xFFFFD84D),
      Color(0xFF2EC4B6),
      Color(0xFFFF6F91),
      Colors.white,
      Color(0xFF5B8CFF),
    ],
    this.glows = const [],
  });

  /// One plain [color] the user picked. The id holds the colour, so it still
  /// works on a slide after the user removes it from their saved colours.
  factory BackgroundPreset.custom(Color color) {
    final hex = colorToCss(color).substring(1);
    final opaque = Color(0xFF000000 | int.parse(hex, radix: 16));
    final isPale =
        ThemeData.estimateBrightnessForColor(opaque) == Brightness.light;
    return BackgroundPreset(
      id: '$_customPrefix$hex',
      label: '#${hex.toUpperCase()}',
      colors: [opaque, opaque],
      ink: isPale ? const Color(0xFF111827) : Colors.white,
      accent: isPale ? const Color(0xFF7F1D1D) : const Color(0xFFFFD84D),
    );
  }

  static const String _customPrefix = 'custom-';

  String get assetPath => 'assets/presenter/web/scenes/$id.svg';

  /// True when the background is pale and needs dark text.
  bool get isLight => ink.computeLuminance() < 0.4;

  /// Sent to displays, see `showBackground()` in `index.html`.
  Map<String, dynamic> toPayload() => {
    'id': id,
    'scene': isScene ? 'scenes/$id.svg' : null,
    'css': isPlain
        ? 'radial-gradient(circle, rgb(34, 34, 34), black)'
        : 'linear-gradient(135deg, ${colorToCss(colors.first)}, '
              '${colorToCss(colors.last)})',
    'ink': colorToCss(ink),
    'light': isLight,
  };

  bool get isPlain => id == 'plain';
}

/// The size celebration slides are designed at. Displays scale it to fit.
const Size kSlideSize = Size(1280, 720);

String colorToCss(Color color) =>
    '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// The display's normal black background, for celebration slides.
const BackgroundPreset kPlainPreset = BackgroundPreset(
  id: 'plain',
  label: 'Plain',
  colors: [Color(0xFF222222), Colors.black],
);

const List<BackgroundPreset> kScenePresets = [
  BackgroundPreset(
    id: 'party',
    label: 'Party',
    isScene: true,
    colors: [Color(0xFFC81D5E), Color(0xFFC81D5E)],
    textArea: Rect.fromLTWH(0.07, 0.16, 0.86, 0.46),
    palette: [
      Color(0xFFFFD84D),
      Color(0xFF35D0C1),
      Colors.white,
      Color(0xFFFF9DB8),
      Color(0xFF6F9BFF),
    ],
    glows: [
      (560, 468, 25),
      (600, 468, 25),
      (640, 468, 25),
      (680, 468, 25),
      (720, 468, 25),
    ],
  ),
  BackgroundPreset(
    id: 'sky',
    label: 'Balloon sky',
    isScene: true,
    colors: [Color(0xFF5FC4EE), Color(0xFFD5F3FF)],
    ink: Color(0xFF12375A),
    accent: Color(0xFFB3174F),
    textArea: Rect.fromLTWH(0.22, 0.14, 0.56, 0.60),
    palette: [
      Color(0xFFE8436A),
      Color(0xFFFFC53D),
      Colors.white,
      Color(0xFF2C9A8B),
      Color(0xFF7A4BC4),
    ],
  ),
  BackgroundPreset(
    id: 'bethlehem',
    label: 'Bethlehem',
    isScene: true,
    colors: [Color(0xFF0A2342), Color(0xFF1F6284)],
    accent: Color(0xFFFFD98A),
    textArea: Rect.fromLTWH(0.06, 0.12, 0.60, 0.58),
    leftAligned: true,
    nameSize: 5,
    palette: [
      Colors.white,
      Color(0xFFFFD98A),
      Color(0xFF9FD3EA),
      Color(0xFFE2574C),
    ],
    glows: [(1010, 142, 92)],
  ),
  BackgroundPreset(
    id: 'tree',
    label: 'Christmas tree',
    isScene: true,
    colors: [Color(0xFF8F1A2C), Color(0xFF6A1020)],
    accent: Color(0xFFFFD98A),
    textArea: Rect.fromLTWH(0.06, 0.12, 0.56, 0.66),
    leftAligned: true,
    nameSize: 5,
    palette: [
      Colors.white,
      Color(0xFFFFD98A),
      Color(0xFF2F8A5F),
      Color(0xFFFF8F8F),
    ],
    glows: [(1000, 70, 54)],
  ),
  BackgroundPreset(
    id: 'candles',
    label: 'Advent candles',
    isScene: true,
    colors: [Color(0xFF34102F), Color(0xFF7A2146)],
    accent: Color(0xFFFFD98A),
    textArea: Rect.fromLTWH(0.08, 0.06, 0.84, 0.46),
    nameSize: 5,
    palette: [Color(0xFFFFD98A), Colors.white, Color(0xFFF3A6C2)],
    glows: [
      (420, 486, 38),
      (530, 466, 38),
      (640, 421, 38),
      (750, 466, 38),
      (860, 486, 38),
    ],
  ),
  BackgroundPreset(
    id: 'midnight',
    label: 'Midnight',
    isScene: true,
    colors: [Color(0xFF170F3D), Color(0xFF7A2A6B)],
    accent: Color(0xFFFFD36B),
    textArea: Rect.fromLTWH(0.07, 0.06, 0.86, 0.57),
    headingScale: 0.78,
    nameSize: 13,
    palette: [
      Color(0xFFFFD36B),
      Color(0xFFFF7AA8),
      Color(0xFF7FE0FF),
      Colors.white,
      Color(0xFFFF9F5A),
    ],
  ),
  BackgroundPreset(
    id: 'sunrise',
    label: 'Sunrise',
    isScene: true,
    colors: [Color(0xFFFFB35C), Color(0xFFFFE9B8)],
    ink: Color(0xFF4A1A33),
    accent: Color(0xFFA3203A),
    textArea: Rect.fromLTWH(0.06, 0.12, 0.54, 0.62),
    leftAligned: true,
    nameSize: 5,
    palette: [
      Colors.white,
      Color(0xFFFFF2B8),
      Color(0xFFA3203A),
      Color(0xFFFF8A5C),
    ],
  ),
  BackgroundPreset(
    id: 'garden',
    label: 'Garden',
    isScene: true,
    colors: [Color(0xFFFDECEB), Color(0xFFFDECEB)],
    ink: Color(0xFF5B1A2E),
    accent: Color(0xFFB23A55),
    textArea: Rect.fromLTWH(0.16, 0.24, 0.68, 0.60),
    palette: [
      Color(0xFFE88A9A),
      Color(0xFFF4B3BD),
      Color(0xFFC9506A),
      Color(0xFFD9A441),
    ],
  ),
  BackgroundPreset(
    id: 'river',
    label: 'River',
    isScene: true,
    colors: [Color(0xFF8FD8EA), Color(0xFFEEFAF6)],
    ink: Color(0xFF0C3A52),
    accent: Color(0xFF0A5F82),
    textArea: Rect.fromLTWH(0.06, 0.07, 0.57, 0.57),
    leftAligned: true,
    headingScale: 0.9,
    palette: [
      Colors.white,
      Color(0xFFE2FBFF),
      Color(0xFFFFD36B),
      Color(0xFF4FB3CF),
    ],
  ),
  BackgroundPreset(
    id: 'harvest',
    label: 'Harvest',
    isScene: true,
    colors: [Color(0xFFF9CC63), Color(0xFFFDEEB8)],
    ink: Color(0xFF4A2508),
    accent: Color(0xFF9C2C1C),
    textArea: Rect.fromLTWH(0.14, 0.08, 0.72, 0.50),
    headingScale: 0.92,
    palette: [
      Color(0xFFD9751F),
      Color(0xFFB8461C),
      Color(0xFFE8A52C),
      Color(0xFF8A9A3A),
    ],
  ),
  BackgroundPreset(
    id: 'glass',
    label: 'Stained glass',
    isScene: true,
    colors: [Color(0xFF1C1836), Color(0xFF1C1836)],
    accent: Color(0xFFFFD36B),
    textArea: Rect.fromLTWH(0.06, 0.12, 0.54, 0.74),
    leftAligned: true,
    nameSize: 4.6,
    palette: [
      Color(0xFFFFD36B),
      Colors.white,
      Color(0xFF7FB0FF),
      Color(0xFFFF8AA0),
      Color(0xFF6FD6C4),
    ],
  ),
];

/// Diagonal gradients, also offered by the Bible verse image editor.
const List<BackgroundPreset> kColourPresets = [
  BackgroundPreset(
    id: 'amber',
    label: 'Amber',
    colors: [Color(0xFFFFC857), Color(0xFFE9724C)],
    ink: Color(0xFF3B1408),
    accent: Color(0xFF7F1D1D),
  ),
  BackgroundPreset(
    id: 'ocean',
    label: 'Ocean',
    colors: [Color(0xFF0F4C75), Color(0xFF3282B8)],
  ),
  BackgroundPreset(
    id: 'forest',
    label: 'Forest',
    colors: [Color(0xFF1B4332), Color(0xFF2D6A4F)],
  ),
  BackgroundPreset(
    id: 'crimson',
    label: 'Crimson',
    colors: [Color(0xFF7F1D1D), Color(0xFFBE123C)],
  ),
  BackgroundPreset(
    id: 'indigo',
    label: 'Indigo',
    colors: [Color(0xFF111827), Color(0xFF312E81)],
  ),
  BackgroundPreset(
    id: 'sand',
    label: 'Sand',
    colors: [Color(0xFFE9C46A), Color(0xFFF4A261)],
    ink: Color(0xFF3B1408),
    accent: Color(0xFF7F1D1D),
  ),
];

/// The preset called [id], or null if this version of the app has none.
BackgroundPreset? findBackgroundPreset(String? id) {
  for (final preset in [kPlainPreset, ...kScenePresets, ...kColourPresets]) {
    if (preset.id == id) return preset;
  }
  const prefix = BackgroundPreset._customPrefix;
  if (id != null && id.startsWith(prefix)) {
    final value = int.tryParse(id.substring(prefix.length), radix: 16);
    if (value != null) return BackgroundPreset.custom(Color(value));
  }
  return null;
}
